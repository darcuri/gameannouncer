import Foundation
import Testing
@testable import GameAnnouncerCore

private func side(_ id: String, _ code: String) -> GameState.Side {
    .init(espnID: id, team: NFLTeam(mfl: code), location: code, nickname: code, score: 0)
}

private func game(_ id: String, _ away: String, _ home: String, _ phase: GameState.Phase) -> GameState {
    GameState(id: id, away: side("\(id)a", away), home: side("\(id)h", home), phase: phase,
              period: 1, clock: "", possessionESPNID: nil, inRedZone: false)
}

private let players = PlayerDatabase(players: [
    FantasyPlayer(id: "1", name: "Live, Al", position: "QB", team: NFLTeam(mfl: "BUF")),
    FantasyPlayer(id: "2", name: "Half, Hal", position: "RB", team: NFLTeam(mfl: "DET")),
    FantasyPlayer(id: "3", name: "Done, Dan", position: "WR", team: NFLTeam(mfl: "KCC")),
    FantasyPlayer(id: "4", name: "Later, Lou", position: "TE", team: NFLTeam(mfl: "CIN")),
    FantasyPlayer(id: "5", name: "Off, Otto", position: "PK", team: NFLTeam(mfl: "TBB")),
    FantasyPlayer(id: "6", name: "Bench, Ben", position: "WR", team: NFLTeam(mfl: "BUF")),
])

private let games = [
    game("G1", "BUF", "MIA", .live),
    game("G2", "DET", "GBP", .halftime),
    game("G3", "KCC", "DEN", .final),
    game("G4", "CIN", "BAL", .scheduled),
]

private func franchise(_ id: String = "0001", score: Double = 0, yet: Int = 3, playing: Int = 4) -> LiveScoring.Franchise {
    LiveScoring.Franchise(
        id: id, score: score, isHome: false, playersYetToPlay: yet, playersCurrentlyPlaying: playing,
        players: ["1", "2", "3", "4", "5", "99"].map {
            LiveScoring.PlayerScore(id: $0, score: 0, isStarter: true, gameSecondsRemaining: 0)
        } + [LiveScoring.PlayerScore(id: "6", score: 0, isStarter: false, gameSecondsRemaining: 1200)]
    )
}

@Test func gameProgressCountsStartersByTheirESPNGame() {
    let progress = GameProgress.of(franchise(), players: players, games: games)
    // Halftime counts as live, TBB has no game (bye), the bench and unknown player 99 don't count.
    #expect(progress == GameProgress(live: 2, yet: 1, final: 1, bye: 1))
    #expect(progress.summary == "2 live · 1 yet · 1 final · 1 bye")
}

@Test func gameProgressFallsBackToMFLWithoutESPNGames() {
    let progress = GameProgress.of(franchise(yet: 3, playing: 4), players: players, games: [])
    #expect(progress == GameProgress(live: 4, yet: 3, knowsFinal: false))
    #expect(progress.summary == "4 live · 3 yet")
    #expect(GameProgress.of(franchise(), players: nil, games: games).knowsFinal == false)
}

@Test func gameProgressSummaryKeepsZeroCountsButHidesNoByes() {
    #expect(GameProgress(live: 0, yet: 0, final: 9).summary == "0 live · 0 yet · 9 final")
}

@Test func matchupLeaderNeedsMorePoints() {
    let matchup = LiveScoring.Matchup(franchises: [franchise("A", score: 96.7), franchise("B", score: 96.6)])
    #expect(matchup.isLeading("A"))
    #expect(!matchup.isLeading("B"))
    #expect(!matchup.isLeading("C"))
    let tied = LiveScoring.Matchup(franchises: [franchise("A", score: 50), franchise("B", score: 50)])
    #expect(!tied.isLeading("A") && !tied.isLeading("B"))
}
