import Foundation

/// The ring around a player's headshot, from their team's game.
public enum RingState: Sendable, Equatable {
    /// No game (a bye) or the game is over.
    case none
    /// The game hasn't started: a faint hairline.
    case preGame
    /// The game is on (halftime included): the team's color.
    case live
    /// The player's team has the ball: gold.
    case hasBall
    /// The player's team has the ball inside the opponent's 20: pulsing red.
    case redZone

    /// Possession only counts during live play, as the football icon it replaces did. The red
    /// zone also needs a live down, since ESPN leaves `isRedZone` on through extra points.
    public static func of(game: GameState?, team: NFLTeam) -> RingState {
        guard let game, game.teams.contains(team) else { return .none }
        switch game.phase {
        case .final: return .none
        case .scheduled: return .preGame
        case .halftime: return .live
        case .live:
            guard game.possessionTeam == team else { return .live }
            return game.inRedZone && game.isLiveDown ? .redZone : .hasBall
        }
    }

    /// For help tags and VoiceOver: "in the red zone", "has the ball".
    public var description: String? {
        switch self {
        case .none: nil
        case .preGame: "yet to play"
        case .live: "playing"
        case .hasBall: "has the ball"
        case .redZone: "in the red zone"
        }
    }
}
