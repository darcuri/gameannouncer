import Foundation

/// The fantasy stats one play produced, read from ESPN's play-by-play text, as MFL stat codes
/// ("RY" rushing yards, "#C" receiving TDs, "CC" receptions; see `ScoringRules`).
///
/// ESPN gives no athlete IDs per play, only abbreviated names ("B.Tuten", "Bri.Thomas",
/// "A.St. Brown"), so stats are keyed by that name and the side of the ball. Sides are relative
/// to the team ESPN lists as starting the play with the ball, which is the kicking team on
/// kickoffs and punts, so a returner is on the `.defense` side.
///
/// Only the final call counts: after a review ("…the play was REVERSED.") the text after the
/// last REVERSED is the play. An accepted penalty that wipes the play out ("- No Play",
/// "NULLIFIED", offsetting penalties) means no stats.
public struct PlayStats: Sendable, Equatable {
    public enum Side: Sendable, Hashable { case offense, defense }

    /// What the player did, for describing the play: "45 yard catch from Kirk Cousins".
    public enum Role: Sendable, Equatable { case passer, rusher, receiver, kicker, returner, defender }

    public struct Line: Sendable, Equatable {
        /// As written in the play text: "B.Tuten".
        public var name: String
        public var side: Side
        public var role: Role
        public var stats: [String: Double]
        /// The yards of the player's main action: the run, the catch, the return, the kick.
        public var yards: Int?

        public init(name: String, side: Side, role: Role, stats: [String: Double], yards: Int? = nil) {
            self.name = name
            self.side = side
            self.role = role
            self.stats = stats
            self.yards = yards
        }
    }

    /// Individual players' stats, one line per player and side.
    public private(set) var players: [Line] = []
    /// Team defense and special teams stats ("SK", "IC", "#T"…) for each side.
    public private(set) var units: [Side: [String: Double]] = [:]
    /// Who threw the pass, as written ("K.Cousins"), for "catch from Kirk Cousins".
    public private(set) var passer: String?

    public var isEmpty: Bool { players.isEmpty && units.values.allSatisfy(\.isEmpty) }

    public init(players: [Line] = [], units: [Side: [String: Double]] = [:], passer: String? = nil) {
        self.players = players
        self.units = units
        self.passer = passer
    }

    /// Stats for one player, by the name in the text.
    public func line(_ name: String, side: Side) -> Line? {
        players.first { $0.name == name && $0.side == side }
    }

    /// Reads a play. `offenseCodes` and `defenseCodes` are the team codes the text may use
    /// for each side ("BUF", "BLT"), to tell who recovered a fumble; without them a recovery
    /// by a named team is taken as the defense's.
    public init(text: String, offenseCodes: Set<String> = [], defenseCodes: Set<String> = [], statYardage: Int? = nil) {
        var text = Self.finalCall(text)
        guard !Self.isWipedOut(text) else { return }
        text = Self.clean(text)
        self.offenseCodes = offenseCodes
        self.defenseCodes = defenseCodes

        var main = Substring(text)
        var attempt: Substring?
        if let range = main.range(of: "TWO-POINT CONVERSION ATTEMPT.") {
            attempt = main[range.upperBound...]
            main = main[..<range.lowerBound]
        }
        var extraPoint: (kicker: String, result: Substring)?
        if let pat = main.firstMatch(of: Self.extraPoint) {
            extraPoint = (String(pat.output.1), pat.output.2)
            main = main[..<pat.range.lowerBound]
        }

        if let kick = main.firstMatch(of: Self.kickoff) {
            readReturn(main[kick.range.upperBound...], kind: .kickoff)
        } else if let punt = main.firstMatch(of: Self.punt) {
            if main.contains("BLOCKED") { addUnit(.defense, "BLP", 1) }
            readReturn(main[punt.range.upperBound...], kind: .punt)
        } else if let fg = main.firstMatch(of: Self.fieldGoal) {
            let kicker = String(fg.output.1)
            let length = Double(fg.output.2) ?? 0
            if fg.output.3 == "GOOD" {
                add(kicker, .offense, .kicker, "FG", length, yards: Int(length))
                add(kicker, .offense, .kicker, "#F", 1)
            } else {
                add(kicker, .offense, .kicker, "MG", length, yards: Int(length))
                add(kicker, .offense, .kicker, "#M", 1)
                if fg.output.3 == "BLOCKED" { addUnit(.defense, "BLF", 1) }
            }
        } else if let sack = main.firstMatch(of: Self.sack) {
            readSack(sack.output.1, rest: main[sack.range.upperBound...], statYardage: statYardage)
        } else if let pass = main.firstMatch(of: Self.pass) {
            readPass(String(pass.output.1), rest: main[pass.range.lowerBound...], statYardage: statYardage)
        } else if let rush = main.firstMatch(of: Self.rush) {
            readRush(String(rush.output.1), rest: main[rush.range.lowerBound...], statYardage: statYardage)
        } else if let fumble = main.firstMatch(of: Self.leadingFumble) {
            // A botched snap: "J.Taylor FUMBLES (Aborted) at JAX 49, RECOVERED by JAX-Bry.Thomas at 50."
            readAfterCarry(main[fumble.range.lowerBound...], carrier: String(fumble.output.1), side: .offense)
        }

        if let attempt { readTwoPoint(attempt) }
        if let extraPoint {
            // The scoring team kicks it: the defense's after a return or a pick six.
            let side: Side = units[.defense]?["#T"] != nil ? .defense : .offense
            if extraPoint.result == "GOOD" {
                add(extraPoint.kicker, side, .kicker, "EP", 1)
            } else {
                add(extraPoint.kicker, side, .kicker, "EM", 1)
                if extraPoint.result == "BLOCKED" { addUnit(side == .offense ? .defense : .offense, "BLE", 1) }
            }
        }
    }

    /// From a `Play` in a game: uses the play-by-play text and works out each side's codes.
    public init(play: Play, game: GameState) {
        let offense = game.side(espnID: play.offenseTeamID)
        let defense = offense.map { $0.espnID == game.away.espnID ? game.home : game.away }
        self.init(text: play.callText, offenseCodes: offense?.playTextCodes ?? [],
                  defenseCodes: defense?.playTextCodes ?? [], statYardage: play.statYardage)
    }

    // Only used while parsing.
    private var offenseCodes: Set<String> = []
    private var defenseCodes: Set<String> = []

    public static func == (a: PlayStats, b: PlayStats) -> Bool {
        a.players == b.players && a.units == b.units && a.passer == b.passer
    }

    // MARK: Plays

    private mutating func readPass(_ passer: String, rest: Substring, statYardage: Int?) {
        self.passer = passer
        add(passer, .offense, .passer, "PA", 1)
        if let pick = rest.firstMatch(of: Self.intercepted) {
            let defender = String(pick.output.1)
            add(passer, .offense, .passer, "IN", 1)
            add(defender, .defense, .defender, "IC", 1)
            addUnit(.defense, "IC", 1)
            let after = rest[pick.range.upperBound...]
            let returned = Self.yards(in: Self.firstPhase(after)) ?? 0
            add(defender, .defense, .defender, "ICY", Double(returned), yards: returned)
            if Self.firstPhase(after).contains("TOUCHDOWN") {
                add(passer, .offense, .passer, "#IT", 1)
                add(passer, .offense, .passer, "IT", Double(returned))
                add(defender, .defense, .defender, "#IR", 1)
                add(defender, .defense, .defender, "IR", Double(returned))
                defensiveTouchdown(.defense, length: returned, kinds: ["#D", "#IR"], lengths: ["IR", "DD"])
            }
            return
        }
        let first = Self.firstPhase(rest)
        guard !first.contains("incomplete"), let target = rest.firstMatch(of: Self.passTarget) else { return }
        let receiver = String(target.output.1)
        let after = rest[target.range.upperBound...]
        let yards = Self.yards(in: Self.firstPhase(after)) ?? statYardage ?? 0
        let touchdown = Self.firstPhase(after).contains("TOUCHDOWN")
        add(passer, .offense, .passer, "PC", 1)
        add(passer, .offense, .passer, "PY", Double(yards), yards: yards)
        add(receiver, .offense, .receiver, "CC", 1)
        add(receiver, .offense, .receiver, "CY", Double(yards), yards: yards)
        if touchdown {
            add(passer, .offense, .passer, "#P", 1)
            add(passer, .offense, .passer, "PS", Double(yards))
            add(receiver, .offense, .receiver, "#C", 1)
            add(receiver, .offense, .receiver, "RC", Double(yards))
        }
        readAfterCarry(after, carrier: receiver, side: .offense)
    }

    private mutating func readRush(_ rusher: String, rest: Substring, statYardage: Int?) {
        let first = Self.firstPhase(rest)
        let yards = Self.yards(in: first) ?? statYardage ?? 0
        add(rusher, .offense, .rusher, "RA", 1)
        add(rusher, .offense, .rusher, "RY", Double(yards), yards: yards)
        if first.contains("TOUCHDOWN") {
            add(rusher, .offense, .rusher, "#R", 1)
            add(rusher, .offense, .rusher, "RS", Double(yards))
        }
        if first.contains("SAFETY") { addUnit(.defense, "SF", 1) }
        readAfterCarry(rest, carrier: rusher, side: .offense)
    }

    private mutating func readSack(_ qb: Substring, rest: Substring, statYardage: Int?) {
        let first = Self.firstPhase(rest)
        let lost = abs(Self.yards(in: first) ?? statYardage ?? 0)
        add(String(qb), .offense, .passer, "TSK", 1)
        add(String(qb), .offense, .passer, "TSY", Double(lost))
        addUnit(.defense, "SK", 1)
        addUnit(.defense, "SKY", Double(lost))
        if let tacklers = first.firstMatch(of: Self.sackers)?.output.1 {
            let names = tacklers.matches(of: Self.name).map { String(tacklers[$0.range]) }
            for name in names {
                add(name, .defense, .defender, "SK", names.count > 1 ? 0.5 : 1)
            }
        }
        if first.contains("SAFETY") { addUnit(.defense, "SF", 1) }
        readAfterCarry(rest, carrier: String(qb), side: .offense)
    }

    private enum ReturnKind { case kickoff, punt }

    /// The return after "kicks 60 yards from NYJ 35 to LV 5." or "punts 45 yards to DAL 17".
    private mutating func readReturn(_ rest: Substring, kind: ReturnKind) {
        guard let match = rest.firstMatch(of: Self.returner) else { return }
        let returner = String(match.output.1)
        let after = rest[match.range.lowerBound...]
        let first = Self.firstPhase(after)
        let yards = Self.yards(in: first) ?? 0
        let (count, yardage, td, length) = kind == .kickoff ? ("#K", "KY", "#KT", "KO") : ("#U", "UY", "#UT", "PR")
        add(returner, .defense, .returner, count, 1)
        add(returner, .defense, .returner, yardage, Double(yards), yards: yards)
        if first.contains("TOUCHDOWN") {
            add(returner, .defense, .returner, td, 1)
            add(returner, .defense, .returner, length, Double(yards))
            defensiveTouchdown(.defense, length: yards, kinds: [], lengths: [])
        }
        readAfterCarry(after, carrier: returner, side: .defense)
    }

    private mutating func readTwoPoint(_ attempt: Substring) {
        guard attempt.contains("ATTEMPT SUCCEEDS"),
              let lead = attempt.firstMatch(of: Self.leadingName) else { return }
        let first = String(lead.output.1)
        if attempt.contains(" pass "), let target = attempt.firstMatch(of: Self.passTarget) {
            add(first, .offense, .passer, "P2", 1)
            add(String(target.output.1), .offense, .receiver, "C2", 1)
        } else {
            add(first, .offense, .rusher, "R2", 1)
        }
    }

    /// Laterals and fumbles after the ball carrier's run, catch, sack or return.
    private mutating func readAfterCarry(_ rest: Substring, carrier: String, side: Side) {
        var carrier = carrier
        var rest = rest
        while true {
            let fumble = rest.range(of: "FUMBLES")
            let lateral = rest.firstMatch(of: Self.lateral)
            if let lateral, fumble.map({ lateral.range.lowerBound < $0.lowerBound }) ?? true {
                let player = String(lateral.output.1)
                let after = rest[lateral.range.upperBound...]
                let first = Self.firstPhase(after)
                let yards = Self.yards(in: first) ?? 0
                add(player, side, .rusher, "RY", Double(yards), yards: yards)
                if first.contains("TOUCHDOWN"), side == .offense {
                    add(player, side, .rusher, "#R", 1)
                    add(player, side, .rusher, "RS", Double(yards))
                }
                carrier = player
                rest = after
                continue
            }
            guard let fumble else { return }
            let after = rest[fumble.upperBound...]
            add(carrier, side, role(of: carrier, side), "FU", 1)
            let recoveredBy = after.firstMatch(of: Self.recovered)
            let recovering: Side
            if after.prefix(40).contains("and recovers") {
                recovering = side
            } else if let recoveredBy {
                let code = recoveredBy.output.1.map(String.init)
                if let code, offenseCodes.contains(code) {
                    recovering = .offense
                } else if let code, defenseCodes.contains(code) {
                    recovering = .defense
                } else {
                    recovering = side == .offense ? .defense : .offense
                }
            } else {
                return // out of bounds or no recovery named: the carrier's team keeps it
            }
            let lost = recovering != side
            let afterRecovery = recoveredBy.map { after[$0.range.upperBound...] } ?? after
            let touchdown = Self.firstPhase(afterRecovery).contains("TOUCHDOWN")
            if lost {
                add(carrier, side, role(of: carrier, side), "FL", 1)
                addUnit(recovering, "FC", 1)
                if let name = recoveredBy?.output.2 {
                    add(String(name), recovering, .defender, "FC", 1)
                }
                if touchdown {
                    let length = Self.yards(in: Self.firstPhase(afterRecovery)) ?? 0
                    defensiveTouchdown(recovering, length: length, kinds: ["#D", "#DR"], lengths: ["DR", "DD"])
                    if let name = recoveredBy?.output.2 {
                        add(String(name), recovering, .defender, "#DR", 1)
                        add(String(name), recovering, .defender, "DR", Double(length))
                    }
                }
            } else if touchdown, let name = recoveredBy?.output.2, String(name) != carrier {
                // A teammate falling on it in the end zone: an offensive fumble recovery TD.
                add(String(name), side, .rusher, "#FR", 1)
                add(String(name), side, .rusher, "FR", 0)
            }
            if let recoveredBy {
                carrier = String(recoveredBy.output.2)
                rest = after[recoveredBy.range.upperBound...]
                if lost { return } // returns after a lost fumble aren't anyone's offense
            } else {
                rest = after
            }
        }
    }

    private func role(of name: String, _ side: Side) -> Role {
        line(name, side: side)?.role ?? .rusher
    }

    /// A touchdown scored by the side without the ball (or a return team): every unit TD
    /// counts toward "#T", defensive ones toward "#D" too.
    private mutating func defensiveTouchdown(_ side: Side, length: Int, kinds: [String], lengths: [String]) {
        addUnit(side, "#T", 1)
        addUnit(side, "TT", Double(length))
        for kind in kinds { addUnit(side, kind, 1) }
        for code in lengths { addUnit(side, code, Double(length)) }
    }

    // MARK: Accumulating

    private mutating func add(_ name: String, _ side: Side, _ role: Role, _ stat: String, _ value: Double, yards: Int? = nil) {
        let name = name.trimmingCharacters(in: CharacterSet(charactersIn: " .[]"))
        if let index = players.firstIndex(where: { $0.name == name && $0.side == side }) {
            players[index].stats[stat, default: 0] += value
            if players[index].yards == nil { players[index].yards = yards }
        } else {
            players.append(Line(name: name, side: side, role: role, stats: [stat: value], yards: yards))
        }
    }

    private mutating func addUnit(_ side: Side, _ stat: String, _ value: Double) {
        units[side, default: [:]][stat, default: 0] += value
    }

    // MARK: Text

    /// After a review ESPN keeps the original call and appends the corrected one.
    static func finalCall(_ text: String) -> String {
        guard let reversed = text.range(of: "REVERSED.", options: .backwards) else { return text }
        return String(text[reversed.upperBound...])
    }

    /// An accepted penalty that cancels the play.
    static func isWipedOut(_ text: String) -> Bool {
        text.contains("- No Play") || text.contains("NULLIFIED") || text.localizedCaseInsensitiveContains("penalties offset")
            || text.localizedCaseInsensitiveContains("offsetting penalties")
    }

    /// Drops "(Shotgun)", "(12:17)", "X.Name reported in as eligible." and "Direct snap to X."
    static func clean(_ text: String) -> String {
        var text = text.replacing(Self.eligible, with: "").replacing(Self.directSnap, with: "")
        while true {
            text = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard text.hasPrefix("("), let close = text.firstIndex(of: ")") else { break }
            text = String(text[text.index(after: close)...])
        }
        return text
    }

    /// The text up to the first fumble or lateral, where a touchdown belongs to the carrier.
    static func firstPhase(_ text: Substring) -> Substring {
        let ends = ["FUMBLES", "Lateral to", "LATERAL"].compactMap { text.range(of: $0)?.lowerBound }
        return text[..<(ends.min() ?? text.endIndex)]
    }

    /// "for 39 yards" → 39, "for -3 yards" → -3, "for no gain" → 0.
    static func yards(in text: Substring) -> Int? {
        guard let match = text.firstMatch(of: Self.forYards) else { return nil }
        return match.output.1.flatMap { Int($0) } ?? 0
    }

    // ESPN's abbreviated names: "J.Williams", "Bri.Thomas", "A.St. Brown", "C.Van Lanen",
    // "R.Spears-Jennings", "D.O'Connell".
    private static let namePattern = #"[A-Z][A-Za-z']*\.(?:(?:St\.|Van|Von|Vander|Der|Den|De|Del|Da|Di|Du|La|Le|El) )?[A-Z][A-Za-z'-]*"#

    private static func typed<Output>(_ type: Output.Type, _ pattern: String) -> Regex<Output> {
        try! Regex(pattern, as: type)
    }

    nonisolated(unsafe) private static let name = try! Regex(namePattern)
    nonisolated(unsafe) private static let leadingName = typed((Substring, Substring).self, #"^\s*("# + namePattern + ")")
    nonisolated(unsafe) private static let eligible = try! Regex(namePattern + #" reported in as eligible\.\s*"#)
    nonisolated(unsafe) private static let directSnap = try! Regex(#"Direct snap to "# + namePattern + #"\.\s*"#)
    nonisolated(unsafe) private static let extraPoint =
        typed((Substring, Substring, Substring).self, "(" + namePattern + #") extra point is (GOOD|No Good|BLOCKED)"#)
    nonisolated(unsafe) private static let kickoff = try! Regex("^" + namePattern + #" kicks (?:onside )?-?\d+ yards? from [^.]*\.\s*"#)
    nonisolated(unsafe) private static let punt = try! Regex("^" + namePattern + #" punts -?\d+ yards? to [^.,]*[.,]?\s*"#)
    nonisolated(unsafe) private static let fieldGoal =
        typed((Substring, Substring, Substring, Substring).self, "^(" + namePattern + #") (\d+) yard field goal is (GOOD|No Good|BLOCKED)"#)
    nonisolated(unsafe) private static let sack = typed((Substring, Substring).self, "^(" + namePattern + ") sacked ")
    nonisolated(unsafe) private static let sackers = typed((Substring, Substring).self, #"\(([^)]*)\)"#)
    nonisolated(unsafe) private static let pass = typed((Substring, Substring).self, "^(" + namePattern + ") pass ")
    nonisolated(unsafe) private static let passTarget =
        typed((Substring, Substring).self, #"pass(?: (?:short|deep|left|right|middle))* to ("# + namePattern + ")")
    nonisolated(unsafe) private static let intercepted = typed((Substring, Substring).self, "INTERCEPTED by (" + namePattern + ")")
    nonisolated(unsafe) private static let rush = typed((Substring, Substring).self,
        "^(" + namePattern + #") (?:scrambles |kneels |rushes |left |right |up the middle|to |for |pushed |ran |tackled )"#)
    nonisolated(unsafe) private static let leadingFumble = typed((Substring, Substring).self, "^(" + namePattern + ") FUMBLES")
    nonisolated(unsafe) private static let returner = typed((Substring, Substring).self,
        "(" + namePattern + #") (?:to |for |pushed |ran |MUFFS )"#)
    nonisolated(unsafe) private static let lateral = typed((Substring, Substring).self, #"(?i:lateral) to ("# + namePattern + ")")
    nonisolated(unsafe) private static let recovered = typed((Substring, Substring?, Substring).self,
        #"(?i:recovered) by (?:([A-Z]{2,4})-)?("# + namePattern + ")")
    nonisolated(unsafe) private static let forYards = typed((Substring, Substring?).self, #"for (?:(-?\d+) yards?|no gain)"#)
}

extension GameState.Side {
    /// Codes play-by-play text may use for this team: ESPN's ("BAL"), MFL's ("GBP") and the
    /// play text's own for a few teams ("BLT", "CLV", "ARZ", "HST").
    public var playTextCodes: Set<String> {
        var codes: Set<String> = [abbreviation, team.code, team.espnAbbreviation]
        for (text, espn) in Self.playTextAliases where codes.contains(espn) { codes.insert(text) }
        return codes
    }

    private static let playTextAliases = ["BLT": "BAL", "CLV": "CLE", "ARZ": "ARI", "HST": "HOU"]
}
