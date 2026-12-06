import Foundation

/// How a commentator calls the big plays. Only touchdowns, safeties, takeaways and sacks
/// change; everything else reads the same in every style.
public enum AnnouncementStyle: String, Sendable, CaseIterable {
    /// The plain call.
    case standard
    /// "TOUCHDOWN! Buffalo Bills! Josh Allen 5 yard run! Buffalo Bills lead 7 to 0."
    case hype
    /// No exclamation marks: "Touchdown, Buffalo Bills. Josh Allen 5 yard run. …"
    case measured
}

/// Turns events into the sentences GameAnnouncer speaks.
public enum Announcement {
    /// Just the play and the score. Fantasy involvement decides whether an event is spoken
    /// (see `FantasyContext.isRelevant`), but isn't read out. `names` expands ESPN's
    /// abbreviated play-by-play names ("T.Parker") for sack calls.
    public static func text(for event: GameEvent, names: PlayerNames? = nil, style: AnnouncementStyle = .standard) -> String {
        // Names like "Michael Penix Jr." already end the sentence.
        let text = withWorth(sentence(for: event, names: names), event: event, names: names)
            .replacingOccurrences(of: "..", with: ".")
        return styled(text, for: event, style: style)
    }

    // MARK: Styles

    private static let styledKinds: Set<GameEvent.Kind> = [.touchdown, .safety, .interception, .fumbleLost, .sack, .bigPlay]

    /// A small pass over the finished sentence. `.standard` returns it untouched.
    static func styled(_ text: String, for event: GameEvent, style: AnnouncementStyle) -> String {
        guard style != .standard, styledKinds.contains(event.kind) else { return text }
        let result: String
        switch style {
        case .standard:
            return text
        case .hype:
            // Split off the score line so the play itself can end with a bang.
            let score = event.tryPending ? "" : scoreLine(event)
            let hasScore = !score.isEmpty && text.hasSuffix(score)
            var body = hasScore ? String(text.dropLast(score.count)) : text
            if let lead = ["Touchdown", "Safety", "Interception", "Fumble", "Sack", "Big play"].first(where: {
                body.hasPrefix($0 + ",") || body.hasPrefix($0 + "!")
            }) {
                let rest = body.dropFirst(lead.count + 1).drop { $0 == " " }
                let shout = ["Touchdown", "Big play"].contains(lead) ? lead.uppercased() : lead
                body = "\(shout)! " + rest.prefix(1).uppercased() + rest.dropFirst()
            }
            if body.hasSuffix(".") { body.removeLast() }
            result = body + "!" + (hasScore ? score : "")
        case .measured:
            result = text.replacingOccurrences(of: "!", with: ".")
        }
        return cleanPunctuation(result)
    }

    /// Collapses what the style passes can leave behind: "!!", "!.", ".!", "..".
    private static func cleanPunctuation(_ text: String) -> String {
        var text = text
        for (doubled, single) in [("!!", "!"), ("!.", "!"), (".!", "!"), ("..", "."), (",!", "!"), (",.", ".")] {
            while text.contains(doubled) { text = text.replacingOccurrences(of: doubled, with: single) }
        }
        return text
    }

    private static func sentence(for event: GameEvent, names: PlayerNames?) -> String {
        let game = event.game
        let team = event.team
        let opponent = team.map { $0.espnID == game.away.espnID ? game.home : game.away }
        let name = team.map(fullName) ?? fullName(game.home)
        let score = scoreLine(event)

        switch event.kind {
        case .touchdown:
            let scoreAfter = event.tryPending ? "" : score
            if let team, let returnTD = returnTouchdown(event, scoringTeam: team) {
                return "Touchdown, \(returnTD).\(scoreAfter)"
            }
            return "Touchdown, \(name)! \(playText(event))\(scoreAfter)"
        case .fieldGoal:
            return "Field goal, \(name). \(playText(event))\(score)"
        case .safety:
            return "Safety! Two points for \(name).\(score)"
        case .otherScore:
            return "Score for \(name). \(playText(event))\(score)"
        case .tryFailed:
            return "\(name) misses the try after the touchdown.\(score)"
        case .twoPointGood:
            return "Two-point conversion is good for \(name).\(score)"
        case .sack:
            return sack(event, defense: team, offense: opponent, names: names)
        case .interception:
            return interception(event, defense: team, offense: opponent, names: names)
        case .fumbleLost:
            return fumble(event, defense: team, offense: opponent, names: names)
        case .redZone:
            return "\(name) in the red zone against the \(opponent.map(fullName) ?? "defense")."
        case .kickoff:
            return "Kickoff: \(fullName(game.away)) at \(fullName(game.home))."
        case .halftime:
            return "Halftime, \(fullName(game.away)) at \(fullName(game.home)).\(score)"
        case .final:
            return "Final, \(fullName(game.away)) at \(fullName(game.home)).\(score)"
        case .scoreCorrection:
            return "Score correction, \(fullName(game.away)) at \(fullName(game.home)).\(score)"
        case .bigPlay:
            return bigPlay(event, names: names)
        }
    }

    /// The headline for the big-play banner, or nil for plays that don't get one. Field goals
    /// are too routine to interrupt for.
    public static func bannerLabel(for kind: GameEvent.Kind) -> String? {
        switch kind {
        case .touchdown: "TOUCHDOWN!"
        case .safety: "SAFETY!"
        case .interception: "INTERCEPTION"
        case .fumbleLost: "FUMBLE"
        case .bigPlay: "BIG PLAY"
        case .fieldGoal, .otherScore, .tryFailed, .twoPointGood, .sack, .redZone,
             .kickoff, .halftime, .final, .scoreCorrection: nil
        }
    }

    /// The banner headline with the points when the play was big for someone in my matchup:
    /// "BIG PLAY · 5.5 PTS", "TOUCHDOWN · 8.7 PTS". A big field goal or sack, which gets no
    /// banner of its own, reads "BIG PLAY · 6 PTS".
    public static func bannerLabel(for event: GameEvent) -> String? {
        let label = bannerLabel(for: event.kind)
        guard let top = event.impacts.first else { return label }
        let headline = label.map { $0.replacingOccurrences(of: "!", with: "") } ?? "BIG PLAY"
        return "\(headline) · \(points(top.points)) PTS"
    }

    // MARK: Big plays

    /// "8.7", "5.55", "6": fantasy points as spoken and shown, without trailing zeros.
    public static func points(_ value: Double) -> String {
        var text = String(format: "%.2f", value)
        while text.hasSuffix("0") { text.removeLast() }
        if text.hasSuffix(".") { text.removeLast() }
        return text
    }

    /// "Tee Higgins", or "Jaguars defense" for a team defense.
    static func impactName(_ player: FantasyPlayer) -> String {
        guard player.isTeamDefense else { return player.displayName }
        let nickname = player.name.split(separator: ",").first.map { $0.trimmingCharacters(in: .whitespaces) }
        return "\(nickname ?? player.displayName) defense"
    }

    /// "worth 8.7 points for your Tee Higgins, 5.6 for their Joe Burrow", or nil with no impacts.
    static func worthPhrase(_ impacts: [FantasyImpact]) -> String? {
        guard let first = impacts.first else { return nil }
        func whose(_ impact: FantasyImpact) -> String {
            "\(impact.isMine ? "your" : "their") \(impactName(impact.player))"
        }
        let unit = points(first.points) == "1" ? "point" : "points"
        let rest = impacts.dropFirst().map { "\(points($0.points)) for \(whose($0))" }
        return (["worth \(points(first.points)) \(unit) for \(whose(first))"] + rest).joined(separator: ", ")
    }

    /// Adds "Worth 8.7 points for your Tee Higgins." to a score, sack or takeaway that was big,
    /// before the score line so styles still find it at the end.
    private static func withWorth(_ text: String, event: GameEvent, names: PlayerNames?) -> String {
        guard event.kind != .bigPlay, let worth = worthPhrase(event.impacts) else { return text }
        let sentence = "W" + worth.dropFirst() + "."
        let score = scoreLine(event)
        if !event.tryPending, text.hasSuffix(score) {
            return String(text.dropLast(score.count)) + " " + sentence + score
        }
        return text + " " + sentence
    }

    /// "Big play! Ashton Jeanty, 45 yard catch from Kirk Cousins, worth 5.5 points for your
    /// Ashton Jeanty." Without a description of what the player did: "Big play, Las Vegas
    /// Raiders! Worth …".
    static func bigPlay(_ event: GameEvent, names: PlayerNames?) -> String {
        guard let top = event.impacts.first, let worth = worthPhrase(event.impacts) else {
            return "Big play, \(event.team.map(fullName) ?? fullName(event.game.home))!"
        }
        guard let what = describe(top, names: names) else {
            let team = event.team.map(fullName) ?? fullName(event.game.home)
            return "Big play, \(team)! W\(worth.dropFirst())."
        }
        return "Big play! \(what), \(worth)."
    }

    /// "Ashton Jeanty, 45 yard catch from Kirk Cousins", "Bhayshul Tuten, 39 yard run".
    private static func describe(_ impact: FantasyImpact, names: PlayerNames?) -> String? {
        guard let role = impact.role, let yards = impact.yards else { return nil }
        let name = impact.player.displayName
        switch role {
        case .receiver:
            let from = impact.passer.map { " from \(names?.fullName($0, team: impact.player.team) ?? $0)" } ?? ""
            return "\(name), \(yards) yard catch\(from)"
        case .rusher: return "\(name), \(yards) yard run"
        case .returner: return "\(name), \(yards) yard return"
        case .passer: return "\(name), \(yards) yard pass"
        case .kicker: return "\(name), \(yards) yard field goal"
        case .defender: return nil
        }
    }

    /// "Dallas Cowboys": always the full name, so two-team cities are never ambiguous.
    static func fullName(_ side: GameState.Side) -> String { "\(side.location) \(side.nickname)" }

    // MARK: Sacks

    /// "Sack, Buffalo Bills, Joe Fagnano sacked by T.J. Parker for 2 yards."
    static func sack(_ event: GameEvent, defense: GameState.Side?, offense: GameState.Side?, names: PlayerNames?) -> String {
        let teamName = defense.map(fullName) ?? "the defense"
        guard let text = event.play.map(finalCall),
              let match = text.firstMatch(of: sackPattern),
              let qb = match.output[1].substring,
              let tacklers = match.output[3].substring
        else { return "Sack, \(teamName)." }

        let defenders = tacklers
            .replacingOccurrences(of: "sack split by ", with: "")
            .replacingOccurrences(of: " and ", with: ",")
            .split(separator: ",")
            .map { expand($0, defense, names) }
            .filter { !$0.isEmpty }

        let yards = match.output[2].substring.flatMap { Int($0) }.map(abs) ?? 0
        let loss = switch yards {
        case 0: "for no gain"
        case 1: "for 1 yard"
        default: "for \(yards) yards"
        }
        let by = defenders.isEmpty ? "" : " by \(defenders.joined(separator: " and "))"
        return "Sack, \(teamName), \(expand(qb, offense, names)) sacked\(by) \(loss)."
    }

    // "(Shotgun) J.Fagnano sacked at BLT 28 for -2 yards (T.Parker)." / "... for no gain (A.B, C.D)."
    nonisolated(unsafe) private static let sackPattern =
        try! Regex(#"(\S+) sacked .*?for (?:(-?\d+) yards?|no gain)\s*\(([^)]*)\)"#)

    // MARK: Turnovers

    /// "Interception, Arizona Cardinals, S.James picks off Jacoby Brissett."
    static func interception(_ event: GameEvent, defense: GameState.Side?, offense: GameState.Side?, names: PlayerNames?) -> String {
        let teamName = defense.map(fullName) ?? "the defense"
        guard let text = event.play.map(finalCall),
              let match = text.firstMatch(of: interceptionPattern),
              let passer = match.output[1].substring,
              let defender = match.output[2].substring
        else { return "Interception, \(teamName)." }
        if let fumbled = interceptionFumbled(text, defense: defense, offense: offense, names: names) {
            return "Interception, \(teamName), \(expand(defender, defense, names)) picks off \(expand(passer, offense, names)), \(fumbled)"
        }
        return "Interception, \(teamName), \(expand(defender, defense, names)) picks off \(expand(passer, offense, names))."
    }

    // "J.Brissett pass short middle intended for E.Higgins INTERCEPTED by S.James [R.Gary] at ARZ 38."
    nonisolated(unsafe) private static let interceptionPattern =
        try! Regex(#"(\S+) pass .*?INTERCEPTED by (\S+)"#)

    /// "Fumble, Javonte Williams fumbles and is recovered by Arizona Cardinals Baron Browning."
    static func fumble(_ event: GameEvent, defense: GameState.Side?, offense: GameState.Side?, names: PlayerNames?) -> String {
        guard let text = event.play.map(finalCall), let fumbles = text.range(of: "FUMBLES") else {
            return "Fumble, recovered by \(defense.map(fullName) ?? "the defense")."
        }
        // An interception the defender then fumbles is filed as the offense's play, but the
        // defender is the one who fumbled: "Interception, …, then fumbles. Recovered by …"
        if let interception = text[..<fumbles.lowerBound].firstMatch(of: interceptionPattern),
           let passer = interception.output[1].substring, let defender = interception.output[2].substring,
           let fumbled = interceptionFumbled(text, defense: defense, offense: offense, names: names) {
            let teamName = defense.map(fullName) ?? "the defense"
            return "Interception, \(teamName), \(expand(defender, defense, names)) picks off \(expand(passer, offense, names)), \(fumbled)"
        }
        // The team after "RECOVERED by" wins; without one, assume the defense recovered.
        let recovering = recoveringSide(text[fumbles.upperBound...], defense: defense, offense: offense) ?? defense
        let fumbling = recovering == offense ? defense : offense
        let teamName = recovering.map(fullName) ?? "the defense"
        let fumbler = fumblerName(text[..<fumbles.lowerBound], fumbling, names)
        let by = recovererName(text[fumbles.upperBound...], recovering, names).map { "\(teamName) \($0)" } ?? teamName
        return fumbler == nil ? "Fumble, recovered by \(by)." : "Fumble, \(fumbler!) fumbles and is recovered by \(by)."
    }

    /// For an interception whose returner fumbles: "then fumbles. Recovered by New York Giants
    /// Chris Manhertz." Nil when nobody fumbled after the pick.
    private static func interceptionFumbled(_ text: String, defense: GameState.Side?, offense: GameState.Side?,
                                            names: PlayerNames?) -> String? {
        guard let picked = text.range(of: "INTERCEPTED"),
              let fumbles = text.range(of: "FUMBLES", range: picked.upperBound..<text.endIndex)
        else { return nil }
        let after = text[fumbles.upperBound...]
        // The intercepting team holds the ball, so the other side recovering is the usual case.
        let recovering = recoveringSide(after, defense: defense, offense: offense) ?? offense
        let teamName = recovering.map(fullName) ?? "the offense"
        let by = recovererName(after, recovering, names).map { "\(teamName) \($0)" } ?? teamName
        return recovering == defense ? "fumbles, and \(by) recovers." : "then fumbles. Recovered by \(by)."
    }

    /// The fumbler is the last ball carrier named before FUMBLES; tacklers are in
    /// parentheses or brackets, so drop those first.
    private static func fumblerName(_ lead: Substring, _ side: GameState.Side?, _ names: PlayerNames?) -> String? {
        let lead = lead.replacing(bracketedPattern, with: "")
        return lead.matches(of: playerPattern).last.map { expand(lead[$0.range], side, names) }
    }

    private static func recovererName(_ after: Substring, _ side: GameState.Side?, _ names: PlayerNames?) -> String? {
        guard let name = after.firstMatch(of: recoveredPattern)?.output[2].substring else { return nil }
        return expand(name, side, names)
    }

    /// Which side the "RECOVERED by NYG-…" prefix names. Play text has its own codes for a few
    /// teams ("BLT", "CLV", "ARZ", "HST"), so those are mapped too.
    private static func recoveringSide(_ after: Substring, defense: GameState.Side?, offense: GameState.Side?) -> GameState.Side? {
        guard let code = after.firstMatch(of: recoveredPattern)?.output[1].substring.map(String.init) else { return nil }
        let team = playTextCodes[code] ?? code
        return [defense, offense].compactMap { $0 }.first {
            [$0.abbreviation, $0.team.code, $0.team.espnAbbreviation].contains(team)
        }
    }

    private static let playTextCodes = ["BLT": "BAL", "CLV": "CLE", "ARZ": "ARI", "HST": "HOU"]

    nonisolated(unsafe) private static let bracketedPattern = try! Regex(#"\([^)]*\)|\[[^\]]*\]"#)
    // ESPN's abbreviated names: "J.Williams", "Ja.Smith", "A.St. Brown"
    nonisolated(unsafe) private static let playerPattern = try! Regex(#"\b[A-Z][a-zA-Z]*\.[A-Z][\w'-]+"#)
    // "RECOVERED by DAL-J.Mitchell at ARZ -2." (case varies; team prefix optional)
    nonisolated(unsafe) private static let recoveredPattern =
        try! Regex(#"(?i:recovered) by (?:([A-Z]{2,4})-)?([A-Z][a-zA-Z]*\.[A-Z][\w'-]+)"#)

    /// After a replay review ESPN keeps the original call and appends the corrected one
    /// ("…the play was REVERSED.(Shotgun) J.Allen pass…"); only the last call counts.
    private static func finalCall(_ play: Play) -> String {
        guard let reversed = play.text.range(of: "REVERSED.", options: .backwards) else { return play.text }
        return String(play.text[reversed.upperBound...])
    }

    private static func expand(_ abbreviated: Substring, _ side: GameState.Side?, _ names: PlayerNames?) -> String {
        let raw = abbreviated.trimmingCharacters(in: CharacterSet(charactersIn: " []."))
        return names?.fullName(raw, team: side?.team) ?? raw
    }

    // MARK: Defensive and return touchdowns

    private enum ReturnKind {
        case defense(String)       // spoken phrase: "interception", "fumble recovery"
        case specialTeams(String)  // "kickoff return", "punt return", ...
    }

    // Longest first, so "Blocked Punt Return" wins over "Punt Return".
    private static let returnPhrases: [(espn: String, kind: ReturnKind)] = [
        ("Blocked Field Goal Return", .specialTeams("blocked field goal return")),
        ("Missed Field Goal Return", .specialTeams("missed field goal return")),
        ("Blocked Punt Return", .specialTeams("blocked punt return")),
        ("Blocked Punt Recovery", .specialTeams("blocked punt recovery")),
        ("Interception Return", .defense("interception")),
        ("Fumble Return", .defense("fumble recovery")),
        ("Fumble Recovery", .defense("fumble recovery")),
        ("Kickoff Return", .specialTeams("kickoff return")),
        ("Punt Return", .specialTeams("punt return")),
    ]

    /// Words in ESPN summary text that end a previous clause, so the scorer's name is what
    /// follows the last of them: "Javonte Williams 2 Yd Rush Javonte Williams Fumble James Mitchell".
    private static let clauseEnds = ["Fumble", "Rush", "Return", "Recovery", "Interception", "Lateral"]

    /// "Carolina Panthers Defense, Joe Player, 46 yard interception"
    /// "Carolina Panthers, Joe Returner, 80 yard kickoff return"
    /// Nil for ordinary offensive touchdowns.
    private static func returnTouchdown(_ event: GameEvent, scoringTeam: GameState.Side) -> String? {
        guard let play = event.play else { return nil }
        let text = stripTry(play.text.trimmingCharacters(in: .whitespaces)).text
        for (espn, kind) in returnPhrases {
            guard let range = text.range(of: " Yd \(espn)", options: .backwards) else { continue }
            let before = text[..<range.lowerBound].split(separator: " ")
            guard let yardsWord = before.last, let yards = Int(yardsWord) else { continue }
            let nameWords = before.dropLast().reversed().prefix { !clauseEnds.contains(String($0)) }.reversed()
            let scorer = nameWords.joined(separator: " ")

            let phrase: String
            var teamName = fullName(scoringTeam)
            switch kind {
            case let .defense(spoken):
                phrase = spoken
                // A fumble the offense recovers in the end zone is still an offensive score.
                if play.offenseTeamID != scoringTeam.espnID { teamName += " Defense" }
            case let .specialTeams(spoken):
                phrase = spoken
            }
            let distance = yards == 0 ? "\(phrase) in the end zone" : "\(yards) yard \(phrase)"
            return scorer.isEmpty ? "\(teamName), \(distance)" : "\(teamName), \(scorer), \(distance)"
        }
        return nil
    }

    // MARK: Shared

    /// " Bengals lead 13 to 7." / " Tied at 7." / " Bills win 27 to 19."
    static func scoreLine(_ event: GameEvent) -> String {
        let (away, home) = (event.awayScore, event.homeScore)
        if away == home { return " Tied at \(away)." }
        let (leader, high, low) = away > home
            ? (fullName(event.game.away), away, home)
            : (fullName(event.game.home), home, away)
        let verb = event.kind == .final ? "win" : "lead"
        return " \(leader) \(verb) \(high) to \(low)."
    }

    /// Splits "… (Evan McPherson Kick)" off the end. `failed`/`twoPoint` describe the try.
    private static func stripTry(_ text: String) -> (text: String, paren: String?) {
        guard let open = text.lastIndex(of: "("), text.hasSuffix(")") else { return (text, nil) }
        return (text[..<open].trimmingCharacters(in: .whitespaces), text[open...].lowercased())
    }

    /// ESPN summary text tidied for speech: "Ja'Marr Chase 30 yard pass from Joe Burrow."
    /// The kicker parenthetical is dropped unless the try failed.
    static func playText(_ event: GameEvent) -> String {
        guard let raw = event.play?.text.trimmingCharacters(in: .whitespaces), !raw.isEmpty else { return "" }
        var (text, paren) = stripTry(raw)
        var suffix = ""
        if let paren {
            let failed = paren.contains("fail") || paren.contains("no good") || paren.contains("blocked")
            if paren.contains("two-point") || paren.contains("2pt") {
                suffix = failed ? " Two-point try failed." : " Two-point conversion good."
            } else if failed {
                suffix = " Extra point no good."
            }
        }
        for (abbrev, spoken) in spokenTerms {
            text = text.replacingOccurrences(of: abbrev, with: spoken)
        }
        if !text.hasSuffix(".") { text += "." }
        return text + suffix
    }

    private static let spokenTerms = [
        (" Yd Rush", " yard run"),
        (" Yd Field Goal", " yard field goal"),
        (" Yd Interception Return", " yard interception return"),
        (" Yd Fumble Return", " yard fumble return"),
        (" Yd Fumble Recovery", " yard fumble recovery"),
        (" Yd Kickoff Return", " yard kickoff return"),
        (" Yd Punt Return", " yard punt return"),
        (" Yd ", " yard "),
    ]
}
