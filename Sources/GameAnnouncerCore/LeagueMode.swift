import Foundation

/// What the app follows: an MFL league, or NFL scores on their own.
public enum LeagueMode: Equatable, Sendable {
    /// Nothing chosen yet, so the setup screen shows.
    case notSet
    /// An MFL league and the user's franchise in it.
    case league(id: String, franchiseID: String)
    /// No league: ESPN's NFL games and plays only, with no MFL calls and every game announced.
    case scoresOnly

    /// From the saved settings. A saved league wins over a stale "scores only" flag.
    public init(leagueID: String?, franchiseID: String?, scoresOnly: Bool) {
        if let leagueID, let franchiseID, !leagueID.isEmpty, !franchiseID.isEmpty {
            self = .league(id: leagueID, franchiseID: franchiseID)
        } else if scoresOnly {
            self = .scoresOnly
        } else {
            self = .notSet
        }
    }

    public var leagueID: String? {
        if case let .league(id, _) = self { id } else { nil }
    }

    public var franchiseID: String? {
        if case let .league(_, franchiseID) = self { franchiseID } else { nil }
    }

    /// Past the setup screen, with or without a league.
    public var isChosen: Bool { self != .notSet }

    /// Fantasy matchups, MFL polling, scope and MINE/OPP tagging all need a league.
    public var hasLeague: Bool { leagueID != nil }

    public var isScoresOnly: Bool { self == .scoresOnly }

    /// The scope announcements actually use. Without a league there are no "my" games or
    /// players, so every game counts.
    public func effectiveScope(_ chosen: FantasyContext.Scope) -> FantasyContext.Scope {
        hasLeague ? chosen : .all
    }
}
