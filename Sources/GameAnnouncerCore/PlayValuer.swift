import Foundation

/// What one play was worth to one starter in my matchup.
public struct FantasyImpact: Sendable, Equatable {
    public var player: FantasyPlayer
    public var isMine: Bool
    public var points: Double
    /// What the player did, for "45 yard catch from Kirk Cousins". Nil for team defenses.
    public var role: PlayStats.Role?
    public var yards: Int?
    /// The passer as written in the play text ("K.Cousins"), for a catch.
    public var passer: String?

    public init(player: FantasyPlayer, isMine: Bool, points: Double, role: PlayStats.Role? = nil,
                yards: Int? = nil, passer: String? = nil) {
        self.player = player
        self.isMine = isMine
        self.points = points
        self.role = role
        self.yards = yards
        self.passer = passer
    }
}

/// Values single ESPN plays for the starters in my matchup with the league's own scoring rules.
///
/// MFL's live scores can't do this: they arrive in batches every few minutes, often lumping
/// several plays together. So each play is read (`PlayStats`) and scored (`ScoringRules`) here.
/// A play is big when it's worth more than `threshold` to a starter, strictly; plays that lose
/// points never count.
public struct PlayValuer: Sendable {
    public var rules: ScoringRules
    public var myStarters: [FantasyPlayer]
    public var opponentStarters: [FantasyPlayer]
    /// MFL's player database, to tell apart players the text abbreviates the same way
    /// ("J.Williams"). Without it, a unique match among the starters is enough.
    public var names: PlayerNames?
    public var threshold: Double

    public init(rules: ScoringRules, myStarters: [FantasyPlayer], opponentStarters: [FantasyPlayer],
                names: PlayerNames? = nil, threshold: Double = 5) {
        self.rules = rules
        self.myStarters = myStarters
        self.opponentStarters = opponentStarters
        self.names = names
        self.threshold = threshold
    }

    public init(rules: ScoringRules, context: FantasyContext, names: PlayerNames?, threshold: Double) {
        self.init(rules: rules, myStarters: context.myStarters, opponentStarters: context.opponentStarters,
                  names: names, threshold: threshold)
    }

    /// Starters for whom this play was worth more than the threshold, biggest first.
    public func impacts(for play: Play, in game: GameState) -> [FantasyImpact] {
        values(for: play, in: game)
            .filter { $0.points > threshold && $0.points > 0 }
            .sorted { ($0.points, $0.isMine ? 1 : 0) > ($1.points, $1.isMine ? 1 : 0) }
    }

    /// What the play was worth to every starter it touched, gains and losses alike.
    public func values(for play: Play, in game: GameState) -> [FantasyImpact] {
        guard let offense = game.side(espnID: play.offenseTeamID) else { return [] }
        let teams = Set(game.teams)
        let starters = myStarters.map { ($0, true) } + opponentStarters.map { ($0, false) }
        let relevant = starters.filter { teams.contains($0.0.team) }
        guard !relevant.isEmpty else { return [] }

        let stats = PlayStats(play: play, game: game)
        guard !stats.isEmpty else { return [] }

        var result: [FantasyImpact] = []
        for (player, isMine) in relevant {
            let side: PlayStats.Side = player.team == offense.team ? .offense : .defense
            if player.isTeamDefense {
                guard let unit = stats.units[side], !unit.isEmpty else { continue }
                let points = rules.points(for: unit, position: player.position)
                if points != 0 { result.append(FantasyImpact(player: player, isMine: isMine, points: points)) }
                continue
            }
            let lines = stats.players.filter { $0.side == side && isPlayer($0.name, player) }
            guard let first = lines.first else { continue }
            var combined: [String: Double] = [:]
            for line in lines { combined.merge(line.stats, uniquingKeysWith: +) }
            let points = rules.points(for: combined, position: player.position)
            guard points != 0 else { continue }
            result.append(FantasyImpact(player: player, isMine: isMine, points: points, role: first.role,
                                        yards: first.yards, passer: first.role == .receiver ? stats.passer : nil))
        }
        return result
    }

    /// The name in the text is this starter, and nobody else on his team: "J.Williams" on a
    /// team with Jameson and Javonte matches neither.
    private func isPlayer(_ abbreviated: String, _ player: FantasyPlayer) -> Bool {
        guard PlayerNames.matches(abbreviated, player) else { return false }
        if let names {
            let candidates = names.players(abbreviated, team: player.team)
            return candidates.count == 1 && candidates[0].id == player.id
        }
        let starters = (myStarters + opponentStarters).filter {
            $0.team == player.team && PlayerNames.matches(abbreviated, $0)
        }
        return starters.count == 1
    }
}
