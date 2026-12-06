import Foundation
import Testing
@testable import GameAnnouncerCore

@Test func leagueModeFromSavedSettings() {
    #expect(LeagueMode(leagueID: nil, franchiseID: nil, scoresOnly: false) == .notSet)
    #expect(LeagueMode(leagueID: nil, franchiseID: nil, scoresOnly: true) == .scoresOnly)
    #expect(LeagueMode(leagueID: "12345", franchiseID: "0003", scoresOnly: false)
        == .league(id: "12345", franchiseID: "0003"))
    // A league needs both halves; half a league falls back to the flag.
    #expect(LeagueMode(leagueID: "12345", franchiseID: nil, scoresOnly: false) == .notSet)
    #expect(LeagueMode(leagueID: "", franchiseID: "0003", scoresOnly: true) == .scoresOnly)
    // A saved league wins over a stale scores-only flag.
    #expect(LeagueMode(leagueID: "12345", franchiseID: "0003", scoresOnly: true)
        == .league(id: "12345", franchiseID: "0003"))
}

@Test func leagueModeRoundTripsThroughItsStoredValues() {
    for mode in [LeagueMode.notSet, .scoresOnly, .league(id: "12345", franchiseID: "0003")] {
        #expect(LeagueMode(leagueID: mode.leagueID, franchiseID: mode.franchiseID, scoresOnly: mode.isScoresOnly) == mode)
    }
}

@Test func scoresOnlyAnnouncesEveryGame() {
    let league = LeagueMode.league(id: "12345", franchiseID: "0003")
    #expect(league.hasLeague && league.isChosen)
    #expect(league.effectiveScope(.myPlayers) == .myPlayers)

    #expect(!LeagueMode.scoresOnly.hasLeague && LeagueMode.scoresOnly.isChosen)
    for scope in FantasyContext.Scope.allCases {
        #expect(LeagueMode.scoresOnly.effectiveScope(scope) == .all)
    }
    #expect(!LeagueMode.notSet.isChosen)
}

@Test func scoreboardWeekOnlyInRegularSeason() throws {
    func board(_ json: String) throws -> ESPNScoreboard {
        try JSONDecoder().decode(ESPNScoreboard.self, from: Data(json.utf8))
    }
    #expect(try board(#"{"events":[],"season":{"type":2,"year":2026},"week":{"number":14}}"#).regularSeasonWeek == 14)
    #expect(try board(#"{"events":[],"season":{"type":3,"year":2026},"week":{"number":1}}"#).regularSeasonWeek == nil)
    #expect(try board(#"{"events":[]}"#).regularSeasonWeek == nil)
}
