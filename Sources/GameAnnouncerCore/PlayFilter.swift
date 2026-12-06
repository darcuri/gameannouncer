import Foundation

/// The play log's filter chips. `matches` is the whole predicate, so it can be tested without
/// the UI.
public enum PlayFilter: String, CaseIterable, Identifiable, Sendable {
    case all, scores, turnoversAndSacks, redZone, mine

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .all: "All"
        case .scores: "Scores"
        case .turnoversAndSacks: "Turnovers & Sacks"
        case .redZone: "Red Zone"
        case .mine: "Mine"
        }
    }

    /// `mine` also includes plays by my opponents' starters, since both matter to the matchup.
    /// `scores` includes big plays: they move the fantasy score, and the "Scores only"
    /// announcement preset keeps them too.
    public func matches(kind: GameEvent.Kind, involvesMine: Bool, involvesOpponent: Bool) -> Bool {
        switch self {
        case .all: true
        case .scores: kind.isScoreEntry || kind == .bigPlay
        case .turnoversAndSacks: kind == .interception || kind == .fumbleLost || kind == .sack
        case .redZone: kind == .redZone
        case .mine: involvesMine || involvesOpponent
        }
    }
}

extension GameEvent.Kind {
    /// Everything the "Scores" filter shows: scores, plus the follow-ups that change one.
    public var isScoreEntry: Bool {
        switch self {
        case .touchdown, .fieldGoal, .safety, .otherScore, .tryFailed, .twoPointGood, .scoreCorrection: true
        default: false
        }
    }

    /// Points actually going on the board, for the NFL Games tab's unread count.
    public var isScoringPlay: Bool {
        switch self {
        case .touchdown, .fieldGoal, .safety, .otherScore, .twoPointGood: true
        default: false
        }
    }

    /// The short tag on a play log card: "TD", "INT", "RZ".
    public var badgeLabel: String {
        switch self {
        case .touchdown: "TD"
        case .fieldGoal: "FG"
        case .safety: "SAF"
        case .otherScore: "SCORE"
        case .tryFailed: "NO TRY"
        case .twoPointGood: "2-PT"
        case .sack: "SACK"
        case .interception: "INT"
        case .fumbleLost: "FUM"
        case .redZone: "RZ"
        case .kickoff: "KICK"
        case .halftime: "HALF"
        case .final: "FINAL"
        case .scoreCorrection: "FIX"
        case .bigPlay: "BIG"
        }
    }
}

/// Plays since each tab was last viewed. Selecting a tab clears its count.
public struct UnreadCounts: Sendable, Equatable {
    public var plays = 0
    public var scores = 0
    /// Big plays (and scores worth more than the threshold) for the Fantasy Games tab: they
    /// move a fantasy score before MFL's next batch does.
    public var bigPlays = 0

    public init(plays: Int = 0, scores: Int = 0, bigPlays: Int = 0) {
        self.plays = plays
        self.scores = scores
        self.bigPlays = bigPlays
    }

    /// `viewingPlays` / `viewingScores` / `viewingFantasy`: that tab is on screen, so there's
    /// nothing to catch up on.
    public mutating func noteLogged(_ kind: GameEvent.Kind, isBig: Bool = false, viewingPlays: Bool,
                                    viewingScores: Bool, viewingFantasy: Bool = false) {
        if !viewingPlays { plays += 1 }
        if kind.isScoringPlay, !viewingScores { scores += 1 }
        if isBig, !viewingFantasy { bigPlays += 1 }
    }
}

extension GameState {
    /// The fill for a team's monogram. Same rule as the field strip's end zones, so teams
    /// that share a primary color (DAL, NE, SEA) are told apart by the home team's alternate.
    public func monogramColorHex(for side: Side) -> String? {
        let hexes = endZoneColorHexes
        return side.espnID == home.espnID ? hexes.home : hexes.away
    }
}

extension RGB {
    /// Whether black ink contrasts more than white on this color (they're equal at 0.179).
    public var prefersDarkInk: Bool { luminance > 0.179 }
}
