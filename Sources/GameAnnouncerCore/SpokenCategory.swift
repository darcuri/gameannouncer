import Foundation

/// Event types the user can mute separately.
public enum SpokenCategory: String, CaseIterable, Identifiable, Sendable {
    case scoring, fieldGoals, bigPlays, turnovers, sacks, redZone, gameStatus

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .scoring: "Touchdowns & other scores"
        case .fieldGoals: "Field goals"
        case .bigPlays: "Big plays"
        case .turnovers: "Turnovers"
        case .sacks: "Sacks"
        case .redZone: "Red zone"
        case .gameStatus: "Kickoff, half & final"
        }
    }

    public init(_ kind: GameEvent.Kind) {
        switch kind {
        case .fieldGoal: self = .fieldGoals
        case .touchdown, .safety, .otherScore, .tryFailed, .twoPointGood, .scoreCorrection: self = .scoring
        case .interception, .fumbleLost: self = .turnovers
        case .sack: self = .sacks
        case .redZone: self = .redZone
        case .kickoff, .halftime, .final: self = .gameStatus
        case .bigPlay: self = .bigPlays
        }
    }

    /// Whether an event is spoken with these categories muted: its own category is on, or it
    /// was big for someone in my matchup and big plays are on. (Scope and the mute button are
    /// checked separately.)
    public static func isSpoken(_ event: GameEvent, muted: Set<SpokenCategory>) -> Bool {
        !muted.contains(SpokenCategory(event.kind)) || (event.isBig && !muted.contains(.bigPlays))
    }
}

/// Shortcuts for the announcement toggles in Settings. Not saved: the picker shows whichever
/// preset the current toggles and scope match, or Custom.
public enum AnnouncementPreset: String, CaseIterable, Identifiable, Sendable {
    /// Every category, in any scope but "my players".
    case everything
    /// Touchdowns and other scores, field goals and big plays.
    case scoresOnly
    /// Every category, but only plays by my or my opponents' starters.
    case myPlayers
    case custom

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .everything: "Everything"
        case .scoresOnly: "Scores only"
        case .myPlayers: "My players only"
        case .custom: "Custom"
        }
    }

    static let scoresOnlyKept: Set<SpokenCategory> = [.scoring, .fieldGoals, .bigPlays]

    /// The preset these settings amount to.
    public static func matching(muted: Set<SpokenCategory>, scope: FantasyContext.Scope) -> AnnouncementPreset {
        if scope == .myPlayers { return muted.isEmpty ? .myPlayers : .custom }
        if muted.isEmpty { return .everything }
        if muted == Set(SpokenCategory.allCases).subtracting(scoresOnlyKept) { return .scoresOnly }
        return .custom
    }

    /// The toggles and scope for this preset. Leaving "my players" puts the scope back to
    /// games with my or my opponents' starters, the default. Custom changes nothing.
    public func apply(muted: Set<SpokenCategory>, scope: FantasyContext.Scope)
        -> (muted: Set<SpokenCategory>, scope: FantasyContext.Scope) {
        let broad = scope == .myPlayers ? FantasyContext.Scope.myGames : scope
        switch self {
        case .everything: return ([], broad)
        case .scoresOnly: return (Set(SpokenCategory.allCases).subtracting(Self.scoresOnlyKept), broad)
        case .myPlayers: return ([], .myPlayers)
        case .custom: return (muted, scope)
        }
    }
}
