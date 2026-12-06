import Foundation

/// NFL team identity, keyed by MFL's abbreviation, since that's what MFL's player DB uses
/// and ESPN's differ for a handful of teams.
public struct NFLTeam: Hashable, Sendable, CustomStringConvertible {
    public let code: String

    public init(mfl code: String) { self.code = code }

    public init(espn abbreviation: String) {
        code = Self.espnToMFL[abbreviation] ?? abbreviation
    }

    public var description: String { code }

    /// ESPN's abbreviation ("GB" for MFL's "GBP"), as used in its logo URLs.
    public var espnAbbreviation: String { Self.mflToESPN[code] ?? code }

    private static let espnToMFL = [
        "GB": "GBP", "KC": "KCC", "LV": "LVR", "NE": "NEP", "NO": "NOS",
        "SF": "SFO", "TB": "TBB", "JAX": "JAC", "WSH": "WAS",
    ]
    private static let mflToESPN = Dictionary(uniqueKeysWithValues: espnToMFL.map { ($1, $0) })
}

/// A snapshot of one NFL game, from the scoreboard.
public struct GameState: Sendable, Equatable {
    public enum Phase: Sendable, Equatable { case scheduled, live, halftime, final }

    public struct Side: Sendable, Equatable {
        public var espnID: String
        public var team: NFLTeam
        public var location: String  // "Buffalo"
        public var nickname: String  // "Bills"
        public var score: Int
        /// ESPN's own abbreviation ("GB"), which can differ from MFL's code in `team` ("GBP").
        /// Used where the display follows ESPN's text, such as the field strip.
        public var abbreviation: String
        /// Team colors as hex without "#" ("00338d"), from ESPN.
        public var colorHex: String?
        public var alternateColorHex: String?
        /// Season record, "5-1".
        public var record: String?

        public init(espnID: String, team: NFLTeam, location: String, nickname: String, score: Int,
                    abbreviation: String? = nil, colorHex: String? = nil, alternateColorHex: String? = nil,
                    record: String? = nil) {
            self.espnID = espnID
            self.team = team
            self.location = location
            self.nickname = nickname
            self.score = score
            self.abbreviation = abbreviation ?? team.espnAbbreviation
            self.colorHex = colorHex
            self.alternateColorHex = alternateColorHex
            self.record = record
        }
    }

    public var id: String
    public var away: Side
    public var home: Side
    public var phase: Phase
    public var period: Int
    public var clock: String
    public var possessionESPNID: String?
    public var inRedZone: Bool
    /// False during extra-point tries and kickoffs, when ESPN reports no down and its
    /// possession and red-zone fields describe the try, not a drive.
    public var isLiveDown = true
    public var kickoff: Date? = nil
    /// Ball position, down and distance, and the last play, while ESPN reports them.
    public var field: FieldSituation? = nil
    /// TV network, "CBS".
    public var broadcast: String? = nil

    public init(id: String, away: Side, home: Side, phase: Phase, period: Int, clock: String,
                possessionESPNID: String?, inRedZone: Bool, isLiveDown: Bool = true, kickoff: Date? = nil,
                field: FieldSituation? = nil, broadcast: String? = nil) {
        self.id = id
        self.away = away
        self.home = home
        self.phase = phase
        self.period = period
        self.clock = clock
        self.possessionESPNID = possessionESPNID
        self.inRedZone = inRedZone
        self.isLiveDown = isLiveDown
        self.kickoff = kickoff
        self.field = field
        self.broadcast = broadcast
    }

    public var teams: [NFLTeam] { [away.team, home.team] }

    /// "Q3 4:12", "Halftime", "Final", "OT 2:00", or the kickoff time before the game.
    public var statusText: String {
        switch phase {
        case .scheduled:
            return kickoff?.formatted(.dateTime.weekday(.abbreviated).hour().minute()) ?? "Scheduled"
        case .halftime:
            return "Halftime"
        case .final:
            return period > 4 ? "Final/OT" : "Final"
        case .live:
            return "\(period > 4 ? "OT" : "Q\(period)") \(clock)"
        }
    }

    public func side(for team: NFLTeam) -> Side? {
        away.team == team ? away : home.team == team ? home : nil
    }

    public var possessionTeam: NFLTeam? { side(espnID: possessionESPNID)?.team }

    public func side(espnID: String?) -> Side? {
        if away.espnID == espnID { return away }
        if home.espnID == espnID { return home }
        return nil
    }
}

/// Where the ball is, from the scoreboard's `situation`.
///
/// ESPN keeps sending a situation when it no longer describes a drive: at halftime there's no
/// possession and the yard line is stale, right after a score the ball sits on a goal line
/// (0 or 100), and on kickoffs, extra points and timeouts the down is -1 while `isRedZone`
/// stays on. Only a down of 1 or more with a team in possession is a live drive.
public struct FieldSituation: Sendable, Equatable {
    /// Yards from the home team's goal line, 0–100.
    public var yardLine: Int
    /// 1–4 during a drive; -1 (or 0) between plays that aren't downs.
    public var down: Int?
    /// Yards to go for a first down (to the goal line on goal to go).
    public var distance: Int?
    /// "2nd & Goal at MIA 5"
    public var downDistanceText: String?
    /// "MIA 5", or "50" at midfield.
    public var possessionText: String?
    /// The previous play, as ESPN describes it.
    public var lastPlayText: String?

    public init(yardLine: Int, down: Int? = nil, distance: Int? = nil, downDistanceText: String? = nil,
                possessionText: String? = nil, lastPlayText: String? = nil) {
        self.yardLine = min(max(yardLine, 0), 100)
        self.down = down
        self.distance = distance
        self.downDistanceText = downDistanceText.flatMap { $0.isEmpty ? nil : $0 }
        self.possessionText = possessionText.flatMap { $0.isEmpty ? nil : $0 }
        self.lastPlayText = lastPlayText.flatMap { $0.isEmpty ? nil : $0 }
    }

    public var isLiveDown: Bool { (down ?? 0) >= 1 }

    /// Position across the field, 0 at the away team's goal line (drawn on the left, since
    /// the away team is listed first) and 1 at the home team's.
    public var fraction: Double { Double(100 - yardLine) / 100 }

    /// The team with the ball drives toward the other team's goal line: the away team toward
    /// the home goal line on the right, the home team toward the left.
    public static func drivesRight(homeHasBall: Bool) -> Bool { !homeHasBall }

    /// Yards to the goal line the offense is driving toward.
    public func yardsToGoal(homeHasBall: Bool) -> Int { homeHasBall ? 100 - yardLine : yardLine }

    /// The line to gain as a yard line (from the home goal line), stopping at the goal line.
    public func lineToGain(homeHasBall: Bool) -> Int? {
        guard let distance, distance > 0 else { return nil }
        return homeHasBall ? min(yardLine + distance, 100) : max(yardLine - distance, 0)
    }

    /// First down can't be gained short of the goal line: "1st & Goal".
    public func isGoalToGo(homeHasBall: Bool) -> Bool {
        guard let distance else { return false }
        return distance >= yardsToGoal(homeHasBall: homeHasBall)
    }
}

/// What a field strip draws for a game, worked out from its `FieldSituation` and the stale
/// data rules there. Positions are fractions of the field from the away goal line.
public struct FieldMarkers: Sendable, Equatable {
    /// The ball's spot.
    public var ball: Double
    /// The line to gain, during a live down.
    public var lineToGain: Double?
    /// The offense's direction, during a live down: true toward the home end zone (right).
    public var drivesRight: Bool?
    /// Inside the opponent's 20 on a live down. Red zone shading goes on the end being attacked.
    public var inRedZone: Bool
    /// "2nd & Goal at MIA 5", during a live down.
    public var downText: String?
    /// "Ball on MIA 5 · BUF →", "Ball on DAL 38 · ← DAL", or just "Ball on MIA 5" between downs.
    public var spotText: String?
    public var lastPlayText: String?

    public init(ball: Double, lineToGain: Double? = nil, drivesRight: Bool? = nil, inRedZone: Bool = false,
                downText: String? = nil, spotText: String? = nil, lastPlayText: String? = nil) {
        self.ball = ball
        self.lineToGain = lineToGain
        self.drivesRight = drivesRight
        self.inRedZone = inRedZone
        self.downText = downText
        self.spotText = spotText
        self.lastPlayText = lastPlayText
    }
}

extension GameState {
    /// True when the home team has the ball, false for the away team, nil for neither.
    public var homeHasBall: Bool? {
        guard let possessionESPNID else { return nil }
        if possessionESPNID == home.espnID { return true }
        if possessionESPNID == away.espnID { return false }
        return nil
    }

    /// What to draw on a field strip, or nil when there's nothing current to show: before
    /// and after the game, at halftime, or without a situation from ESPN.
    public var fieldMarkers: FieldMarkers? {
        guard phase == .live, let field else { return nil }
        let spot = field.possessionText.map { "Ball on \($0)" }
        guard field.isLiveDown, let homeHasBall else {
            // Between downs (kickoffs, tries, timeouts, right after a score): the spot is
            // still right, but arrows, the line to gain and the red zone flag aren't.
            return FieldMarkers(ball: field.fraction, spotText: spot, lastPlayText: field.lastPlayText)
        }
        let offense = homeHasBall ? home : away
        let right = FieldSituation.drivesRight(homeHasBall: homeHasBall)
        let arrow = right ? "\(offense.abbreviation) →" : "← \(offense.abbreviation)"
        return FieldMarkers(
            ball: field.fraction,
            lineToGain: field.lineToGain(homeHasBall: homeHasBall).map { Double(100 - $0) / 100 },
            drivesRight: right,
            // Matches ESPN's isRedZone on every live down in the recordings, without its
            // habit of staying on through the extra point.
            inRedZone: field.yardsToGoal(homeHasBall: homeHasBall) <= 20,
            downText: field.downDistanceText,
            spotText: [spot, arrow].compactMap { $0 }.joined(separator: " · "),
            lastPlayText: field.lastPlayText
        )
    }

    /// End zone colors (hex), away then home. When the two primary colors are too close to
    /// tell apart (DAL, NE and SEA all use 002a5c; LV and PIT 000000), the home team uses its
    /// alternate color.
    public var endZoneColorHexes: (away: String?, home: String?) {
        let awayHex = away.colorHex, homeHex = home.colorHex
        if let a = awayHex.flatMap(RGB.init(hex:)), let h = homeHex.flatMap(RGB.init(hex:)),
           a.distance(to: h) < RGB.similarityThreshold,
           let alternate = home.alternateColorHex, RGB(hex: alternate) != nil {
            return (awayHex, alternate)
        }
        return (awayHex, homeHex)
    }
}

/// An sRGB color parsed from ESPN's hex strings, for comparing team colors.
public struct RGB: Sendable, Equatable {
    public var red: Double, green: Double, blue: Double  // 0–1

    /// Colors closer than this (Euclidean, in 0–255 units) read as the same on a small strip.
    static let similarityThreshold = 60.0

    /// "00338d", "#00338D" or "fff".
    public init?(hex: String) {
        var s = hex.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("#") { s.removeFirst() }
        if s.count == 3 { s = s.map { "\($0)\($0)" }.joined() }
        guard s.count == 6, let value = UInt32(s, radix: 16) else { return nil }
        red = Double((value >> 16) & 0xff) / 255
        green = Double((value >> 8) & 0xff) / 255
        blue = Double(value & 0xff) / 255
    }

    public func distance(to other: RGB) -> Double {
        let (r, g, b) = ((red - other.red) * 255, (green - other.green) * 255, (blue - other.blue) * 255)
        return (r * r + g * g + b * b).squareRoot()
    }

    /// Relative luminance, for picking light or dark text on top.
    public var luminance: Double {
        func linear(_ c: Double) -> Double { c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }
}

public enum PlayKind: Sendable, Equatable {
    case touchdown, fieldGoal, safety, otherScore
    case sack, interception, fumbleLost
    case other

    init(espnType: String, isScoring: Bool) {
        let t = espnType.lowercased()
        if t.contains("touchdown") {
            self = .touchdown
        } else if t.contains("field goal good") {
            self = .fieldGoal
        } else if t.contains("safety") {
            self = .safety
        } else if isScoring {
            self = .otherScore
        } else if t == "sack" {
            self = .sack
        } else if t.contains("interception") {
            self = .interception
        } else if t.contains("fumble recovery (opponent)") || t == "sack opp fumble recovery" {
            self = .fumbleLost
        } else {
            self = .other
        }
    }

    public var isScoring: Bool { [.touchdown, .fieldGoal, .safety, .otherScore].contains(self) }
}

/// One play from a game's play-by-play.
public struct Play: Sendable, Equatable {
    public var id: String
    public var sequence: Int
    public var kind: PlayKind
    public var text: String
    public var awayScore: Int
    public var homeScore: Int
    public var period: Int
    public var clock: String
    public var offenseTeamID: String?
    public var isTurnover: Bool
    public var wallclock: Date?
    /// ESPN's play-by-play text. Scoring plays show ESPN's summary in `text` ("Tee Higgins 17 Yd
    /// pass from Joe Burrow (Evan McPherson Kick)"), which loses tacklers, laterals and reviews,
    /// so valuing a play reads this instead. Nil when it's the same as `text`.
    public var rawText: String?
    /// ESPN's yardage for the play's main stat: rush or reception yards, sack loss, kick distance.
    public var statYardage: Int?

    /// The play-by-play text, as called: `rawText` when there is one, else `text`.
    public var callText: String { rawText ?? text }

    public init(
        id: String, sequence: Int, kind: PlayKind, text: String = "",
        awayScore: Int = 0, homeScore: Int = 0, period: Int = 1, clock: String = "",
        offenseTeamID: String? = nil, isTurnover: Bool = false, wallclock: Date? = nil,
        rawText: String? = nil, statYardage: Int? = nil
    ) {
        self.id = id
        self.sequence = sequence
        self.kind = kind
        self.text = text
        self.awayScore = awayScore
        self.homeScore = homeScore
        self.period = period
        self.clock = clock
        self.offenseTeamID = offenseTeamID
        self.isTurnover = isTurnover
        self.wallclock = wallclock
        self.rawText = rawText
        self.statYardage = statYardage
    }
}
