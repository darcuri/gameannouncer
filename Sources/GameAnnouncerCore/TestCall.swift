import Foundation

/// A realistic sample touchdown for "Test Live Call": it goes through the same banner, strip,
/// stinger and speech path as a real one, but never reaches the play log.
public enum TestCall {
    /// A pass or run for the first of the user's starters who has a skill position and a game
    /// on today's board, thrown by their quarterback when he is a starter on the same team too.
    /// With no league loaded (or no match) it's a neutral made-up game.
    public static func event(starters: [FantasyPlayer], games: [GameState], now: Date = .now) -> GameEvent {
        let skill: Set<String> = ["QB", "RB", "WR", "TE"]
        for scorer in starters where skill.contains(scorer.position) {
            guard let game = games.first(where: { $0.teams.contains(scorer.team) }),
                  let side = game.side(for: scorer.team) else { continue }
            let passer = scorer.position == "QB" ? nil
                : starters.first { $0.position == "QB" && $0.team == scorer.team }
            let text: String
            if scorer.position == "QB" || (scorer.position == "RB" && passer == nil) {
                text = "\(scorer.displayName) 4 Yd Rush (Extra Point Kick)"
            } else if let passer {
                text = "\(scorer.displayName) 18 Yd pass from \(passer.displayName) (Extra Point Kick)"
            } else {
                text = "\(scorer.displayName) 18 Yd pass (Extra Point Kick)"
            }
            return make(game: game, scoring: side, text: text, now: now)
        }
        let away = GameState.Side(espnID: "sample-away", team: NFLTeam(mfl: "SMP"), location: "Sample City",
                                  nickname: "Stars", score: 0, abbreviation: "SMP")
        let home = GameState.Side(espnID: "sample-home", team: NFLTeam(mfl: "TST"), location: "Test Town",
                                  nickname: "Comets", score: 0, abbreviation: "TST")
        let game = GameState(id: "sample", away: away, home: home, phase: .live, period: 2, clock: "6:12",
                             possessionESPNID: nil, inRedZone: false)
        return make(game: game, scoring: home,
                    text: "Sam Sample 18 Yd pass from Pat Placeholder (Extra Point Kick)", now: now)
    }

    private static func make(game: GameState, scoring: GameState.Side, text: String, now: Date) -> GameEvent {
        var game = game
        let awayScoring = scoring.espnID == game.away.espnID
        let (away, home) = awayScoring ? (7, 0) : (0, 7)
        game.away.score = away
        game.home.score = home
        let play = Play(id: "test-call", sequence: 0, kind: .touchdown, text: text, awayScore: away, homeScore: home,
                        offenseTeamID: scoring.espnID)
        return GameEvent(kind: .touchdown, game: game, team: scoring, play: play,
                         awayScore: away, homeScore: home, observedAt: now)
    }

    /// What the call says, in the commentator's style.
    public static func text(starters: [FantasyPlayer], games: [GameState], style: AnnouncementStyle) -> String {
        Announcement.text(for: event(starters: starters, games: games), style: style)
    }
}
