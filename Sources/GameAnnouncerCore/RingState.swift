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

/// Which side of the ball a fantasy position plays on.
public enum FieldUnit: Sendable, Equatable {
    case offense, defense, specialTeams

    /// MFL positions: QB, RB, WR, TE, PK, PN and team offense ("Off") are offense; team defense
    /// ("Def") and defensive players (DE, DT, LB, CB, S, and team DL/LB/DB) are defense. Team
    /// special teams ("ST") and anything else are on for every snap.
    public init(position: String) {
        switch position {
        case "QB", "RB", "WR", "TE", "PK", "PN", "Off",
             "TMQB", "TMRB", "TMWR", "TMTE", "TMPK", "TMPN":
            self = .offense
        case "Def", "DE", "DT", "DL", "LB", "CB", "S", "DB", "TMDL", "TMLB", "TMDB":
            self = .defense
        default:
            self = .specialTeams
        }
    }
}

extension GameState {
    /// Whether the player's unit is the one on the field: offense while their team has the
    /// ball, defense while the other team has it. Special teams count whenever someone has
    /// the ball. False when nobody does (between quarters, ESPN without a possession).
    public func isOnField(_ player: FantasyPlayer) -> Bool {
        guard phase == .live, teams.contains(player.team), let possessionTeam else { return false }
        switch FieldUnit(position: player.position) {
        case .offense: return possessionTeam == player.team
        case .defense: return possessionTeam != player.team
        case .specialTeams: return true
        }
    }
}
