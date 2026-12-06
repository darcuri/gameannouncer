import Foundation
import GameAnnouncerCore

// Replays fixtures written by gameannouncer-record through EventDiffer and prints (or speaks)
// what GameAnnouncer would have announced.
//
// Usage: gameannouncer-replay <week dir> [--franchise ID] [--scope all|myGames|myPlayers]
//                       [--max-age SECS] [--speak] [--voice NAME] [--from HH:MM] [--to HH:MM]
//                       [--rules FILE] [--threshold POINTS] [--all-starters] [--big-only]
//
// With the league's rules (--rules, or rules-<league>.json in the week dir) and --franchise or
// --all-starters, big plays are valued too. Each estimate is followed by the next change in that
// player's MFL live score, so the two can be compared.

struct Options {
    var dir: URL?
    var franchise: String?
    var scope = FantasyContext.Scope.all
    var maxAge: TimeInterval = 300
    var speak = false
    var voice: String?
    var from: String?
    var to: String?
    var rules: URL?
    var threshold = 5.0
    /// Value plays for every starter in the league, not just one matchup.
    var allStarters = false
    var bigOnly = false

    static func parse(_ args: [String]) -> Options {
        var o = Options()
        var it = args.dropFirst().makeIterator()
        while let arg = it.next() {
            func value() -> String {
                guard let v = it.next() else { fail("missing value for \(arg)") }
                return v
            }
            switch arg {
            case "--franchise": o.franchise = value()
            case "--scope":
                let v = value()
                guard let s = FantasyContext.Scope(rawValue: v) else { fail("unknown scope \(v)") }
                o.scope = s
            case "--max-age": o.maxAge = TimeInterval(value()) ?? 300
            case "--speak": o.speak = true
            case "--voice": o.voice = value()
            case "--from": o.from = value()
            case "--to": o.to = value()
            case "--rules": o.rules = URL(filePath: value())
            case "--threshold":
                let v = value()
                guard let t = Double(v) else { fail("bad threshold \(v)") }
                o.threshold = t
            case "--all-starters": o.allStarters = true
            case "--big-only": o.bigOnly = true
            default:
                guard !arg.hasPrefix("--"), o.dir == nil else { fail("unknown argument \(arg)") }
                o.dir = URL(filePath: arg)
            }
        }
        return o
    }
}

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("error: \(message)\n".utf8))
    exit(2)
}

/// One recorded file. Sources sort scoreboard → summary → liveScoring at the same second,
/// so plays are matched against the freshest game state.
struct Snapshot {
    enum Source: Int { case scoreboard, summary, liveScoring }
    let time: Date
    let source: Source
    let url: URL
}

let stampFormat: DateFormatter = {
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US_POSIX")
    f.timeZone = TimeZone(identifier: "UTC")
    f.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
    return f
}()

func snapshots(in dir: URL, source: Snapshot.Source) -> [Snapshot] {
    let files = FileManager.default.enumerator(at: dir, includingPropertiesForKeys: nil)?
        .compactMap { $0 as? URL }
        .filter { $0.pathExtension == "json" } ?? []
    return files.compactMap { url in
        stampFormat.date(from: url.deletingPathExtension().lastPathComponent)
            .map { Snapshot(time: $0, source: source, url: url) }
    }
}

/// "13:05" → that wall-clock time (local) on the day of `reference`.
func clockTime(_ hhmm: String?, on reference: Date) -> Date? {
    guard let hhmm else { return nil }
    let parts = hhmm.split(separator: ":").compactMap { Int($0) }
    guard parts.count == 2 else { fail("expected HH:MM, got \(hhmm)") }
    return Calendar.current.date(bySettingHour: parts[0], minute: parts[1], second: 0, of: reference)
}

func speak(_ text: String, voice: String?) {
    let say = Process()
    say.executableURL = URL(filePath: "/usr/bin/say")
    say.arguments = (voice.map { ["-v", $0] } ?? []) + [text]
    try? say.run()
    say.waitUntilExit()
}

let options = Options.parse(CommandLine.arguments)
guard let dir = options.dir else { fail("usage: gameannouncer-replay <week dir> [options]") }

let fm = FileManager.default
let leagueDirs = (try? fm.contentsOfDirectory(atPath: dir.path(percentEncoded: false)))?
    .filter { $0.hasPrefix("liveScoring-") } ?? []

var all = snapshots(in: dir.appending(path: "espn_scoreboard"), source: .scoreboard)
    + snapshots(in: dir.appending(path: "espn_summary"), source: .summary)
    + leagueDirs.flatMap { snapshots(in: dir.appending(path: $0), source: .liveScoring) }
all.sort { ($0.time, $0.source.rawValue) < ($1.time, $1.source.rawValue) }
guard let first = all.first else { fail("no fixtures under \(dir.path(percentEncoded: false))") }

let from = clockTime(options.from, on: first.time)
let to = clockTime(options.to, on: first.time)

let players: PlayerDatabase? = {
    guard let data = fm.contents(atPath: dir.appending(path: "players.json").path(percentEncoded: false)) else {
        if options.franchise != nil { fail("players.json missing; needed for --franchise") }
        return nil
    }
    return try? JSONDecoder().decode(PlayerDatabase.self, from: data)
}()
let names = players.map(PlayerNames.init)

let rules: ScoringRules? = {
    let url = options.rules ?? leagueDirs.first.map {
        dir.appending(path: "rules-\($0.dropFirst("liveScoring-".count)).json")
    }
    guard let url, let data = fm.contents(atPath: url.path(percentEncoded: false)) else {
        if options.rules != nil { fail("can't read \(options.rules!.path(percentEncoded: false))") }
        return nil
    }
    do { return try ScoringRules(json: data) } catch { fail("bad rules: \(error)") }
}()
if rules != nil, options.franchise == nil, !options.allStarters {
    print("(rules loaded; pass --franchise or --all-starters to value big plays)")
}
if options.allStarters, players == nil { fail("players.json missing; needed for --all-starters") }

/// A big-play estimate waiting for MFL's score for that player to move.
struct Check {
    let player: FantasyPlayer
    let estimate: Double
    /// When the play happened (ESPN's wallclock), else when it was first seen.
    let time: Date
}

/// Every MFL live score recorded so far, oldest first.
var history: [(time: Date, scores: [String: Double])] = []

/// MFL has never had a play sooner than this; a change in the first seconds after one is
/// still the batch before it.
let minimumLag: TimeInterval = 45

/// Prints the first change in the player's MFL score after the play, measured from the last
/// MFL snapshot before it. MFL is sometimes ahead of ESPN's play-by-play, so the change can
/// already be in the history when the play is first seen. False while MFL hasn't moved.
@MainActor func settle(_ check: Check) -> Bool {
    let id = check.player.id
    // The last score MFL had before the play could have reached it.
    guard let start = history.lastIndex(where: { $0.time <= check.time + minimumLag && $0.scores[id] != nil }),
          let before = history[start].scores[id] else { return false }
    guard let change = history[(start + 1)...].first(where: { ($0.scores[id] ?? before) != before }),
          let after = change.scores[id] else { return false }
    let delta = after - before
    let delay = Int(change.time.timeIntervalSince(check.time))
    let verdict = abs(delta - check.estimate) < 0.05 ? "match" : "differs by \(sign(delta - check.estimate))"
    print("    ↳ MFL \(check.player.displayName): \(fmt(before)) → \(fmt(after)) (\(sign(delta))), "
          + "\(delay / 60)m\(delay % 60)s after the play; estimate \(fmt(check.estimate)) — \(verdict)")
    compared.append((check.estimate, delta))
    return true
}

var differ = EventDiffer(maxPlayAge: options.maxAge)
var context: FantasyContext?
var checks: [Check] = []
var compared: [(estimate: Double, delta: Double)] = []
let decoder = JSONDecoder()
let clock = Date.FormatStyle(date: .omitted, time: .standard)
var spoken = 0

for snapshot in all {
    if let to, snapshot.time > to { break }
    guard let data = fm.contents(atPath: snapshot.url.path(percentEncoded: false)) else { continue }

    let events: [GameEvent]
    do {
        switch snapshot.source {
        case .scoreboard:
            events = differ.ingest(scoreboard: try decoder.decode(ESPNScoreboard.self, from: data).games, at: snapshot.time)
        case .summary:
            let summary = try decoder.decode(ESPNSummary.self, from: data)
            events = differ.ingest(plays: summary.plays, gameID: summary.eventID, at: snapshot.time)
        case .liveScoring:
            let live = try decoder.decode(LiveScoring.self, from: data)
            var valued: FantasyContext?
            if let franchise = options.franchise, let players {
                context = FantasyContext(franchiseID: franchise, liveScoring: live, players: players)
                valued = context
            }
            if options.allStarters, let players {
                let starters = Set(live.matchups.flatMap(\.franchises).flatMap(\.starters).compactMap { players.players[$0.id] })
                valued = FantasyContext(myStarters: starters.sorted { $0.id < $1.id }, opponentStarters: [])
            }
            if let rules, let valued {
                differ.valuer = PlayValuer(rules: rules, context: valued, names: names, threshold: options.threshold)
            }
            var scores: [String: Double] = [:]
            for player in live.matchups.flatMap(\.franchises).flatMap(\.players) { scores[player.id] = player.score }
            history.append((snapshot.time, scores))
            checks.removeAll { settle($0) }
            events = []
        }
    } catch {
        print("! \(snapshot.url.lastPathComponent): \(error)")
        continue
    }

    // Before --from, keep feeding state but stay quiet.
    if let from, snapshot.time < from { continue }

    for event in events {
        if options.bigOnly, !event.isBig { continue }
        if !event.isBig, let context, !context.isRelevant(event, scope: options.scope) { continue }
        let involvement = context?.involvement(in: event) ?? []
        let text = Announcement.text(for: event, names: names)
        let marker = involvement.contains(where: \.isMine) ? "★" : involvement.isEmpty ? " " : "☆"
        print("[\(snapshot.time.formatted(clock))] \(marker) \(text)")
        if options.speak { speak(text, voice: options.voice) }
        spoken += 1
        for impact in event.impacts {
            print("    · estimate \(impact.player.displayName) (\(impact.player.position) \(impact.player.team)) "
                  + fmt(impact.points))
            let check = Check(player: impact.player, estimate: impact.points,
                              time: event.play?.wallclock ?? snapshot.time)
            if !settle(check) { checks.append(check) }
        }
    }
}

print("— \(spoken) announcements")
if !compared.isEmpty {
    let matches = compared.filter { abs($0.delta - $0.estimate) < 0.05 }.count
    print("— \(compared.count) big-play estimates compared with MFL: \(matches) matched exactly")
}
for check in checks {
    print("— no MFL change seen for \(check.player.displayName) after the \(fmt(check.estimate))-point estimate")
}

func fmt(_ value: Double) -> String { String(format: "%.2f", value) }
func sign(_ value: Double) -> String { (value >= 0 ? "+" : "") + fmt(value) }
