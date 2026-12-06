import Foundation
import GameAnnouncerCore
import Observation

/// Whether big plays can be called, and if not, why.
enum BigPlayAvailability: Equatable {
    case ready
    case loading
    /// Scores only: there are no starters to value plays for.
    case noLeague
    /// The league's scoring rules couldn't be loaded.
    case unavailable(String)

    /// Shown under the Big plays toggle when it can't do anything.
    var explanation: String? {
        switch self {
        case .ready: nil
        case .loading: "Loading the league's scoring rules…"
        case .noLeague: "Big plays need a league: they're valued for your matchup's starters."
        case let .unavailable(reason): reason
        }
    }
}

struct LogEntry: Identifiable {
    let id = UUID()
    let time: Date
    let event: GameEvent
    let text: String
    let involvesMine: Bool
    let involvesOpponent: Bool
    let spoken: Bool
}

/// A touchdown, safety or takeaway shown across the top of the window for a few seconds.
struct BigPlayBanner: Identifiable {
    let id = UUID()
    let kind: GameEvent.Kind
    let label: String
    let text: String
    let mine: Bool
    let opp: Bool
}

/// Owns polling, event detection and announcements for one league + franchise.
@MainActor
@Observable
final class LiveSession {
    /// `-demo YES`: show DemoData instead of a real league, with no network access and
    /// without saving any settings. Fixed for the life of the process: "Try the Demo" starts a
    /// separate demo copy of the app (`DemoLauncher`) rather than switching this one.
    static let isDemo = UserDefaults.standard.bool(forKey: "demo")

    /// Where saved settings are read from. Demo mode reads an empty store instead, so the demo
    /// and its screenshots look the same whatever the user has set. Launch flags such as
    /// `-snapshotDir` and `-theme` are still seen, because every store includes them.
    static let settings: UserDefaults = {
        guard isDemo, let empty = UserDefaults(suiteName: "GameAnnouncer.demo") else { return .standard }
        empty.removePersistentDomain(forName: "GameAnnouncer.demo")
        return empty
    }()

    // MARK: Settings (persisted, except in demo mode)

    /// A league, scores only, or not chosen yet (the setup screen). Saved as "leagueID",
    /// "franchiseID" and "scoresOnly".
    var mode: LeagueMode = isDemo
        ? .league(id: "DEMO", franchiseID: DemoData.myFranchise)
        : LeagueMode(leagueID: LiveSession.settings.string(forKey: "leagueID"),
                     franchiseID: LiveSession.settings.string(forKey: "franchiseID"),
                     scoresOnly: LiveSession.settings.bool(forKey: "scoresOnly")) {
        didSet {
            Self.save(mode.leagueID, "leagueID")
            Self.save(mode.franchiseID, "franchiseID")
            Self.save(mode.isScoresOnly, "scoresOnly")
        }
    }
    var leagueID: String? { mode.leagueID }
    var franchiseID: String? { mode.franchiseID }
    var scope = FantasyContext.Scope(rawValue: LiveSession.settings.string(forKey: "scope") ?? "") ?? .myGames {
        didSet { Self.save(scope.rawValue, "scope") }
    }
    var muted = isDemo || LiveSession.settings.bool(forKey: "muted") {
        didSet {
            Self.save(muted, "muted")
            if muted { speaker.stop() }
        }
    }
    var mutedCategories = Set((LiveSession.settings.stringArray(forKey: "mutedCategories") ?? []).compactMap(SpokenCategory.init)) {
        didSet { Self.save(mutedCategories.map(\.rawValue), "mutedCategories") }
    }

    /// A play is big when it's worth more than this many fantasy points to a starter in my
    /// matchup (strictly more: exactly 5.0 isn't big at the default).
    var bigPlayThreshold = (LiveSession.settings.object(forKey: "bigPlayThreshold") as? NSNumber)?.doubleValue ?? 5 {
        didSet {
            Self.save(bigPlayThreshold, "bigPlayThreshold")
            rebuildValuer()
        }
    }

    /// The Settings preset the current toggles and scope match.
    var announcementPreset: AnnouncementPreset {
        get { AnnouncementPreset.matching(muted: mutedCategories, scope: scope) }
        set {
            let applied = newValue.apply(muted: mutedCategories, scope: scope)
            mutedCategories = applied.muted
            scope = applied.scope
        }
    }

    /// "#17" next to player names.
    var showJerseyNumbers = isDemo || LiveSession.settings.object(forKey: "showJerseyNumbers") as? Bool ?? true {
        didSet { Self.save(showJerseyNumbers, "showJerseyNumbers") }
    }

    /// ESPN headshots with a game-state ring in player rows. Off brings back the plain rows.
    var showHeadshots = isDemo || LiveSession.settings.object(forKey: "showHeadshots") as? Bool ?? true {
        didSet { Self.save(showHeadshots, "showHeadshots") }
    }

    /// The Live Calls column beside Fantasy Games and NFL Games.
    var showTicker = isDemo || LiveSession.settings.object(forKey: "showTicker") as? Bool ?? true {
        didSet { Self.save(showTicker, "showTicker") }
    }

    /// The sound played before a call, and which calls get it.
    var stingerSound = StingerSound(rawValue: LiveSession.settings.string(forKey: "stingerSound") ?? "") ?? .off {
        didSet { Self.save(stingerSound.rawValue, "stingerSound") }
    }
    var stingerPolicy = StingerPolicy(rawValue: LiveSession.settings.string(forKey: "stingerPolicy") ?? "") ?? .bigPlays {
        didSet { Self.save(stingerPolicy.rawValue, "stingerPolicy") }
    }

    /// Keeps the display from sleeping while at least one game is live or at halftime.
    var keepDisplayAwake = LiveSession.settings.bool(forKey: "keepDisplayAwake") {
        didSet {
            Self.save(keepDisplayAwake, "keepDisplayAwake")
            updateKeepAwake()
        }
    }

    /// Appearance: Automatic, Light, Dark, the high-contrast pair, or Midnight.
    var theme = AppTheme(rawValue: LiveSession.settings.string(forKey: "theme") ?? "") ?? .automatic {
        didSet {
            Self.save(theme.rawValue, "theme")
            theme.apply()
        }
    }

    private static func save(_ value: Any?, _ key: String) {
        guard !isDemo else { return }
        UserDefaults.standard.set(value, forKey: key)
    }

    /// Past the setup screen, with a league or scores only. Use `mode.hasLeague` for
    /// anything that needs MFL.
    var isConfigured: Bool { mode.isChosen }

    /// What's announced: the chosen scope with a league, every game without one.
    var effectiveScope: FantasyContext.Scope { mode.effectiveScope(scope) }

    /// Fantasy Games needs a league.
    var tabs: [RootTab] { mode.hasLeague ? RootTab.allCases : [.nfl, .plays] }

    var selectedTab = RootTab.fantasy {
        didSet { clearUnread(for: selectedTab) }
    }

    // MARK: Unread counts on tabs

    /// Plays logged, and scoring plays among them, since each tab was last viewed.
    private(set) var unread = UnreadCounts()

    private func noteUnread(_ event: GameEvent) {
        unread.noteLogged(event.kind, isBig: event.isBig, viewingPlays: selectedTab == .plays,
                          viewingScores: selectedTab == .nfl, viewingFantasy: selectedTab == .fantasy)
    }

    private func clearUnread(for tab: RootTab) {
        switch tab {
        case .plays: unread.plays = 0
        case .nfl: unread.scores = 0
        case .fantasy: unread.bigPlays = 0
        }
    }

    // MARK: MFL sign-in (Keychain, never in demo mode)

    /// The signed-in MFL account, for private leagues.
    private(set) var mflAccount: MFLAccount? = isDemo ? nil : MFLKeychain.load()

    /// Why MFL wants a sign-in, while the sign-in sheet should show. Polling stops until then.
    var signInReason: String?

    /// `MFL_APIKEY` from the environment. When set it's used instead of the sign-in.
    static let apiKey = ProcessInfo.processInfo.environment["MFL_APIKEY"].flatMap { $0.isEmpty ? nil : $0 }

    /// An MFL client with whichever credentials are in use.
    func mflClient(year: Int, leagueID: String?) -> MFLClient {
        MFLClient(year: year, leagueID: leagueID, apiKey: Self.apiKey, userCookie: mflAccount?.cookie,
                  userAgent: Self.userAgent)
    }

    /// Signs in to MFL, keeps the cookie (not the password) in the keychain, and reloads the league.
    func signIn(username: String, password: String) async throws {
        guard !Self.isDemo else { return }
        let username = username.trimmingCharacters(in: .whitespacesAndNewlines)
        let cookie = try await MFLClient.login(year: Calendar.current.component(.year, from: .now),
                                               username: username, password: password, userAgent: Self.userAgent)
        let account = MFLAccount(username: username, cookie: cookie)
        try MFLKeychain.save(account)
        mflAccount = account
        signInReason = nil
        if mode.hasLeague { restart() }
    }

    func signOut() {
        guard !Self.isDemo else { return }
        MFLKeychain.delete()
        mflAccount = nil
        if mode.hasLeague { restart() }
    }

    /// MFL refused a league request. Stop polling, rather than retry every 30 seconds, and ask
    /// for a sign-in (unless `MFL_APIKEY` is what was refused).
    private func stopForSignIn(_ message: String) {
        loop = nil
        statusMessage = "Stopped"
        if Self.apiKey != nil {
            errorMessage = "MyFantasyLeague refused MFL_APIKEY: \(message)"
            return
        }
        let reason = mflAccount == nil
            ? "This league is private. Sign in to MyFantasyLeague to follow it."
            : "Your MyFantasyLeague sign-in has expired or doesn't cover this league. Sign in again."
        errorMessage = reason
        signInReason = reason
    }

    // MARK: Live state

    private(set) var league: FantasyLeague?
    private(set) var week: Int?
    private(set) var liveScoring: LiveScoring?
    private(set) var breakdowns = ScoringBreakdowns(byPlayer: [:])
    private(set) var games: [GameState] = []
    private(set) var log: [LogEntry] = []
    private(set) var players: PlayerDatabase?
    private(set) var context: FantasyContext?
    private(set) var lastUpdate: Date?
    private(set) var nextRefresh: Date?
    private(set) var refreshInterval: TimeInterval = 30
    private(set) var statusMessage = "Starting…"
    private(set) var errorMessage: String?
    /// How the ESPN and MFL feeds have been doing, for the status bar.
    private(set) var feedHealth = isDemo ? FeedHealth.demo : FeedHealth()
    /// The latest big play in scope. Shown even when muted, since mute only stops speech.
    private(set) var banner: BigPlayBanner?
    /// Whether plays can be valued for big-play calls, which needs the league's scoring rules.
    var bigPlayAvailability: BigPlayAvailability { mode.hasLeague ? rulesAvailability : .noLeague }
    private var rulesAvailability: BigPlayAvailability = isDemo ? .ready : .loading
    private var scoringRules: ScoringRules?

    let speaker = Speaker()

    private var differ = EventDiffer()
    private var injuries = InjuryTracker()
    private var injuriesFetched: Date?
    private var newsCache: [String: (fetched: Date, items: [PlayerNewsItem])] = [:]
    private var names: PlayerNames?
    private var jerseys = JerseyOverrides()
    private var jerseysFetched: Date?
    private var jerseyTask: Task<Void, Never>?
    private var mfl: MFLClient?
    private let espn = ESPNClient(userAgent: LiveSession.userAgent)
    private var loop: Task<Void, Never>?
    private var pause: Task<Void, Never>?
    private var bannerDismissal: Task<Void, Never>?
    private var gamesLive = false
    private var awakeActivity: NSObjectProtocol?

    static let userAgent = ProcessInfo.processInfo.environment["MFL_USER_AGENT"] ?? "GameAnnouncer/0.1"

    // MARK: Lifecycle

    func start() {
        guard loop == nil, isConfigured else { return }
        if !tabs.contains(selectedTab) { selectedTab = tabs[0] }
        if Self.isDemo {
            loadDemo()
            return
        }
        loop = Task { await run() }
    }

    private func loadDemo() {
        league = DemoData.league
        week = 8
        players = DemoData.players
        names = PlayerNames(DemoData.players)
        liveScoring = DemoData.liveScoring
        breakdowns = DemoData.breakdowns
        context = FantasyContext(franchiseID: DemoData.myFranchise, liveScoring: DemoData.liveScoring,
                                 players: DemoData.players)
        games = DemoData.games
        injuries = DemoData.injuries
        for event in DemoData.events { record(event) }
        // Demo mode is muted, so seed the strip and banner for screenshots. The banner stays put.
        if let touchdown = log.first(where: { $0.event.kind == .touchdown }) {
            showBanner(for: touchdown)
            speaker.showForDemo(current: touchdown.text, queued: 1)
        }
        // Screenshots capture fantasy, nfl, plays in order: the tab being captured shows none.
        unread = UnreadCounts(plays: 4, scores: 2)
        lastUpdate = DemoData.now
        // Start the refresh countdown partway through, like a live session between updates.
        refreshInterval = 30
        nextRefresh = Date.now.addingTimeInterval(19)
        statusMessage = "Live"
    }

    func restart() {
        loop?.cancel()
        pause?.cancel()
        jerseyTask?.cancel()
        jerseyTask = nil
        jerseysFetched = nil
        loop = nil
        endKeepAwake()
        differ = EventDiffer()
        scoringRules = nil
        rulesAvailability = Self.isDemo ? .ready : .loading
        injuries = InjuryTracker()
        injuriesFetched = nil
        feedHealth = Self.isDemo ? FeedHealth.demo : FeedHealth()
        log = []
        dismissBanner()
        mfl = nil
        league = nil
        week = nil
        players = nil
        names = nil
        context = nil
        liveScoring = nil
        breakdowns = ScoringBreakdowns(byPlayer: [:])
        games = []
        lastUpdate = nil
        nextRefresh = nil
        errorMessage = nil
        statusMessage = "Starting…"
        start()
    }

    /// Skip the rest of the current wait and refresh now, or try again if loading stopped.
    func refreshNow() {
        if loop == nil, !Self.isDemo { start() } else { pause?.cancel() }
    }

    private func run() async {
        if let leagueID = mode.leagueID {
            guard await loadLeague(leagueID) else { return }
        }

        while !Task.isCancelled {
            guard await refresh() else { return }
            let live = games.contains { $0.phase == .live || $0.phase == .halftime }
            gamesLive = live
            updateKeepAwake()
            refreshInterval = live ? 30 : nextQuietInterval()
            nextRefresh = Date.now.addingTimeInterval(refreshInterval)
            await sleep(refreshInterval)
        }
    }

    /// Holds a "display stays on" activity while the setting is on and a game is live or at
    /// halftime, and releases it otherwise.
    private func updateKeepAwake() {
        let wanted = keepDisplayAwake && gamesLive && !Self.isDemo
        if wanted, awakeActivity == nil {
            awakeActivity = ProcessInfo.processInfo.beginActivity(
                options: [.idleDisplaySleepDisabled, .userInitiated], reason: "NFL games are live")
        } else if !wanted, let activity = awakeActivity {
            ProcessInfo.processInfo.endActivity(activity)
            awakeActivity = nil
        }
    }

    /// Releases the display hold when the app quits.
    func endKeepAwake() {
        gamesLive = false
        updateKeepAwake()
    }

    /// Sets up the MFL client, league and player database. False (and stopped) on failure.
    private func loadLeague(_ leagueID: String) async -> Bool {
        do {
            statusMessage = "Loading league…"
            let probe = mflClient(year: Calendar.current.component(.year, from: .now), leagueID: leagueID)
            let status = try await probe.status()
            let year = Int(status.year) ?? Calendar.current.component(.year, from: .now)
            let client = mflClient(year: year, leagueID: leagueID)
            let league = try JSONDecoder().decode(FantasyLeague.self, from: try await client.league())
            guard !Task.isCancelled else { return false }
            self.league = league
            statusMessage = "Loading players…"
            let db = try await loadPlayers(client: client, year: year)
            // A restart (say, to scores only) may have happened meanwhile: don't bring this league back.
            guard !Task.isCancelled else { return false }
            week = status.liveScoringWeek
            mfl = client
            players = db.applying(jerseys)
            names = PlayerNames(db)
            errorMessage = nil
            await loadRules(client: client, leagueID: leagueID, year: year)
            guard !Task.isCancelled else { return false }
        } catch MFLAuthError.signInRequired(let message) {
            guard !Task.isCancelled else { return false }
            stopForSignIn(message)
            return false
        } catch {
            guard !Task.isCancelled else { return false }
            errorMessage = "Couldn't load league: \(error)"
            statusMessage = "Stopped"
            loop = nil
            return false
        }
        return true
    }

    /// Between game windows, wake shortly before the next kickoff (at most every 5 minutes).
    private func nextQuietInterval() -> TimeInterval {
        let upcoming = games.filter { $0.phase == .scheduled }.compactMap(\.kickoff).filter { $0 > .now }.min()
        guard let upcoming else { return 300 }
        return min(max(upcoming.timeIntervalSinceNow - 30, 30), 300)
    }

    private func sleep(_ seconds: TimeInterval) async {
        let pause = Task<Void, Never> { try? await Task.sleep(for: .seconds(seconds)) }
        self.pause = pause
        await pause.value
    }

    /// One update: ESPN always, MFL only with a league. False if MFL wants a sign-in, which
    /// stops polling.
    private func refresh() async -> Bool {
        guard isConfigured else { return false }
        statusMessage = "Updating…"
        var problems: [String] = []
        var events: [GameEvent] = []
        let now = Date.now

        do {
            let board = try JSONDecoder().decode(ESPNScoreboard.self, from: try await espn.scoreboard())
            games = board.games.sorted { ($0.kickoff ?? .distantFuture, $0.id) < ($1.kickoff ?? .distantFuture, $1.id) }
            if !mode.hasLeague { week = board.regularSeasonWeek }
            events += differ.ingest(scoreboard: board.games, at: now)
            feedHealth.record(.espnScoreboard, success: true, at: now)

            let liveIDs = board.events.filter(\.isLive).map(\.id)
            let espn = self.espn
            let summaries = await withTaskGroup(of: ESPNSummary?.self) { group in
                for id in liveIDs {
                    group.addTask { try? JSONDecoder().decode(ESPNSummary.self, from: await espn.summary(eventID: id)) }
                }
                var results: [ESPNSummary] = []
                for await summary in group {
                    if let summary { results.append(summary) }
                }
                return results
            }
            if !liveIDs.isEmpty { feedHealth.record(.espnPlays, success: summaries.count == liveIDs.count, at: now) }
            for summary in summaries {
                let plays = summary.plays
                events += differ.ingest(plays: plays, gameID: summary.eventID, at: now)
                injuries.ingest(plays: plays, gameID: summary.eventID)
                injuries.ingest(espn: summary.injuryReports, gameID: summary.eventID)
            }
        } catch {
            feedHealth.record(.espnScoreboard, success: false, at: now)
            problems.append("ESPN: \(error)")
        }

        var signInMessage: String?
        if let mfl, let week {
            signInMessage = await refreshMFL(mfl, week: week, now: now, problems: &problems)
        }

        guard !Task.isCancelled else { return false }
        for event in events { record(event) }
        lastUpdate = .now
        if let signInMessage {
            stopForSignIn(signInMessage)
            return false
        }
        errorMessage = problems.isEmpty ? nil : problems.joined(separator: " · ")
        statusMessage = problems.isEmpty ? "Live" : "Partial update"
        return true
    }

    /// Fantasy scores, scoring breakdowns and injury designations. Returns MFL's message if
    /// it wants a sign-in.
    private func refreshMFL(_ mfl: MFLClient, week: Int, now: Date, problems: inout [String]) async -> String? {
        do {
            let live = try JSONDecoder().decode(LiveScoring.self, from: try await mfl.liveScoring(week: week))
            liveScoring = live
            feedHealth.record(.mflLiveScoring, success: true, at: now)
            var hasher = Hasher()
            for player in live.matchups.flatMap(\.franchises).flatMap(\.players) {
                hasher.combine(player.id)
                hasher.combine(player.score)
            }
            feedHealth.recordMFLScores(signature: hasher.finalize(), at: now)
            refreshJerseysIfNeeded(live: live, now: now)
            if let franchiseID, let players {
                context = FantasyContext(franchiseID: franchiseID, liveScoring: live, players: players)
                rebuildValuer()
            }
            // Best effort: the page is HTML, and private leagues may not serve it to the app.
            // Keep the last breakdowns rather than flagging every refresh as partial.
            if let page = try? await mfl.liveScoringPage(week: week) {
                let parsed = ScoringBreakdowns(liveScoringPage: page)
                if !parsed.byPlayer.isEmpty { breakdowns = parsed }
            }
        } catch MFLAuthError.signInRequired(let message) {
            return message
        } catch {
            feedHealth.record(.mflLiveScoring, success: false, at: now)
            problems.append("MFL: \(error)")
        }

        // Best effort, and only every 10 minutes: MFL's injury list moves slowly, and its
        // rate limits are tighter during games.
        if injuriesFetched.map({ now.timeIntervalSince($0) >= 600 }) ?? true,
           let data = try? await mfl.injuries(week: week),
           let reports = try? JSONDecoder().decode(MFLInjuries.self, from: data).reports {
            injuriesFetched = now
            let started = Set(games.filter { $0.phase != .scheduled }.flatMap(\.teams))
            let players = self.players
            injuries.ingest(mfl: reports) { id in players?.players[id].map { started.contains($0.team) } ?? false }
        }
        return nil
    }

    private func record(_ event: GameEvent) {
        let involvement = context?.involvement(in: event) ?? []
        let relevant = context?.isRelevant(event, scope: effectiveScope) ?? true
        let speak = relevant && !muted && SpokenCategory.isSpoken(event, muted: mutedCategories)
        let text = Announcement.text(for: event, names: names, style: speaker.style)
        log.insert(LogEntry(time: event.observedAt, event: event, text: text,
                            involvesMine: involvement.contains(where: \.isMine),
                            involvesOpponent: involvement.contains { !$0.isMine },
                            spoken: speak), at: 0)
        noteUnread(event)
        if speak { speaker.say(text, stinger: stinger(for: event)) }
        if relevant, let entry = log.first { showBanner(for: entry) }
    }

    private func showBanner(for entry: LogEntry) {
        let event = entry.event
        guard let label = Announcement.bannerLabel(for: event) else { return }
        // A big field goal or sack has no banner style of its own: it shows as a big play.
        let kind = Announcement.bannerLabel(for: event.kind) == nil ? .bigPlay : event.kind
        let banner = BigPlayBanner(kind: kind, label: label, text: entry.text,
                                   mine: entry.involvesMine, opp: entry.involvesOpponent)
        self.banner = banner
        bannerDismissal?.cancel()
        guard !Self.isDemo else { return }
        bannerDismissal = Task { [weak self] in
            try? await Task.sleep(for: .seconds(8))
            guard !Task.isCancelled, self?.banner?.id == banner.id else { return }
            self?.banner = nil
        }
    }

    /// The stinger for a call, per the settings: big plays count as big plays. Never in demo mode.
    private func stinger(for event: GameEvent) -> StingerSound? {
        guard !Self.isDemo, StingerPolicy.shouldPlay(sound: stingerSound, policy: stingerPolicy, event: event) else { return nil }
        return stingerSound
    }

    /// A sample touchdown through the live path (banner, now-speaking strip, stinger, speech),
    /// muted or not since the user asked for it. It isn't logged and isn't tagged MINE/OPP.
    func testCall() {
        let event = TestCall.event(starters: context?.myStarters ?? [], games: games)
        let text = Announcement.text(for: event, names: names, style: speaker.style)
        speaker.stop()
        showBanner(for: LogEntry(time: .now, event: event, text: text, involvesMine: false,
                                 involvesOpponent: false, spoken: true))
        speaker.say(text, stinger: stinger(for: event))
    }

    /// Says a logged play again, muted or not, since the user asked for it.
    func replay(_ entry: LogEntry) {
        speaker.stop()
        speaker.say(entry.text)
    }

    func dismissBanner() {
        bannerDismissal?.cancel()
        banner = nil
    }

    // MARK: Scoring rules (big plays)

    /// The league's scoring rules, cached on disk per league and year for a day. On failure
    /// big plays quietly stay off and Settings says why; nothing else depends on them.
    private func loadRules(client: MFLClient, leagueID: String, year: Int) async {
        let dir = URL.applicationSupportDirectory.appending(path: "GameAnnouncer")
        let file = dir.appending(path: "rules-\(leagueID)-\(year).json")
        let attributes = try? FileManager.default.attributesOfItem(atPath: file.path(percentEncoded: false))
        if let modified = attributes?[.modificationDate] as? Date, modified.timeIntervalSinceNow > -86_400,
           let data = try? Data(contentsOf: file), let rules = try? ScoringRules(json: data) {
            useRules(rules)
            return
        }
        do {
            let data = try await client.rules()
            let rules = try ScoringRules(json: data)
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try? data.write(to: file)
            useRules(rules)
        } catch {
            // A stale copy beats nothing.
            if let data = try? Data(contentsOf: file), let rules = try? ScoringRules(json: data) {
                useRules(rules)
            } else {
                rulesAvailability = .unavailable("Couldn't load the league's scoring rules, so big plays are off.")
            }
        }
    }

    private func useRules(_ rules: ScoringRules) {
        scoringRules = rules
        rulesAvailability = .ready
        rebuildValuer()
    }

    /// Big plays are valued for the current starters at the current threshold.
    private func rebuildValuer() {
        guard let scoringRules, let context else {
            differ.valuer = nil
            return
        }
        differ.valuer = PlayValuer(rules: scoringRules, context: context, names: names, threshold: bigPlayThreshold)
    }

    // MARK: Player database cache

    private func loadPlayers(client: MFLClient, year: Int) async throws -> PlayerDatabase {
        let dir = URL.applicationSupportDirectory.appending(path: "GameAnnouncer")
        let file = dir.appending(path: "players-\(year).json")
        let attributes = try? FileManager.default.attributesOfItem(atPath: file.path(percentEncoded: false))
        if let modified = attributes?[.modificationDate] as? Date, modified.timeIntervalSinceNow > -86_400,
           let data = try? Data(contentsOf: file),
           let db = try? JSONDecoder().decode(PlayerDatabase.self, from: data) {
            return db
        }
        let data = try await client.players()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? data.write(to: file)
        return try JSONDecoder().decode(PlayerDatabase.self, from: data)
    }

    // MARK: Jersey numbers

    /// MFL's jersey numbers are often stale or missing, so prefer ESPN's team rosters. One
    /// low-priority fetch per NFL team with a rostered player, at most daily, never in demo mode.
    private func refreshJerseysIfNeeded(live: LiveScoring, now: Date) {
        guard !Self.isDemo, jerseyTask == nil, let players else { return }
        if let jerseysFetched, now.timeIntervalSince(jerseysFetched) < 86_400 { return }
        let rostered = Set(live.matchups.flatMap(\.franchises).flatMap(\.players).map(\.id))
        let teams = Set(rostered.compactMap { players.players[$0]?.team.espnRosterAbbreviation }).sorted()
        guard !teams.isEmpty else { return }
        let espn = self.espn
        jerseyTask = Task(priority: .background) { [weak self] in
            var fetched = JerseyOverrides()
            var complete = true
            for team in teams {
                if Task.isCancelled { return }
                if let data = try? await espn.roster(teamAbbreviation: team),
                   let overrides = try? JerseyOverrides(rosterJSON: data) {
                    fetched.merge(overrides)
                } else {
                    complete = false
                }
            }
            self?.applyJerseys(fetched, complete: complete)
        }
    }

    private func applyJerseys(_ fetched: JerseyOverrides, complete: Bool) {
        jerseyTask = nil
        // After a partial failure keep what we got and try again on a later refresh.
        if complete { jerseysFetched = .now }
        guard !fetched.isEmpty else { return }
        jerseys.merge(fetched)
        guard let current = players else { return }
        let updated = current.applying(jerseys)
        players = updated
        if let franchiseID, let liveScoring {
            context = FantasyContext(franchiseID: franchiseID, liveScoring: liveScoring, players: updated)
            rebuildValuer()
        }
    }

    // MARK: Lookups for views

    func player(_ id: String) -> FantasyPlayer? { players?.players[id] }

    func game(for team: NFLTeam) -> GameState? { games.first { $0.teams.contains(team) } }

    /// Injury designation, and whether it changed during the player's game.
    func status(for player: FantasyPlayer) -> PlayerStatus {
        injuries.status(for: player, gameID: game(for: player.team)?.id)
    }

    /// Latest news about a player, newest first. Cached for a minute so reopening a popover
    /// doesn't refetch.
    func news(for player: FantasyPlayer) async throws -> [PlayerNewsItem] {
        if Self.isDemo { return DemoData.news(for: player) }
        guard let espnID = player.espnID else { return [] }
        if let cached = newsCache[espnID], cached.fetched.timeIntervalSinceNow > -60 { return cached.items }
        let items = try JSONDecoder().decode(PlayerNews.self, from: try await espn.playerNews(athleteID: espnID)).items
        newsCache[espnID] = (.now, items)
        return items
    }

    func franchiseName(_ id: String) -> String { league?.franchiseName(id) ?? "Team \(id)" }

    /// My matchups first, then the rest in MFL's order.
    var matchups: [LiveScoring.Matchup] {
        let all = liveScoring?.matchups ?? []
        guard let franchiseID else { return all }
        return all.filter { $0.franchises.contains { $0.id == franchiseID } }
            + all.filter { !$0.franchises.contains { $0.id == franchiseID } }
    }

    func starters(in game: GameState) -> (mine: [FantasyPlayer], opponents: [FantasyPlayer]) {
        let teams = Set(game.teams)
        return ((context?.myStarters ?? []).filter { teams.contains($0.team) },
                (context?.opponentStarters ?? []).filter { teams.contains($0.team) })
    }
}
