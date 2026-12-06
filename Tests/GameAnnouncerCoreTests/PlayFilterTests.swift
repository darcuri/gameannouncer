import Testing
@testable import GameAnnouncerCore

private let allKinds: [GameEvent.Kind] = [.touchdown, .fieldGoal, .safety, .otherScore, .tryFailed, .twoPointGood,
                                          .sack, .interception, .fumbleLost, .redZone, .kickoff, .halftime,
                                          .final, .scoreCorrection]

private func matching(_ filter: PlayFilter, mine: Bool = false, opp: Bool = false) -> Set<String> {
    Set(allKinds.filter { filter.matches(kind: $0, involvesMine: mine, involvesOpponent: opp) }.map(\.badgeLabel))
}

@Test func allShowsEverything() {
    #expect(matching(.all).count == allKinds.count)
}

@Test func scoresKeepsTheOldScoringFilter() {
    #expect(matching(.scores) == ["TD", "FG", "SAF", "SCORE", "NO TRY", "2-PT", "FIX"])
}

@Test func turnoversAndSacks() {
    #expect(matching(.turnoversAndSacks) == ["SACK", "INT", "FUM"])
}

@Test func redZoneOnly() {
    #expect(matching(.redZone) == ["RZ"])
}

@Test func mineMeansMyOrOpponentStarters() {
    #expect(matching(.mine).isEmpty)
    #expect(matching(.mine, mine: true).count == allKinds.count)
    #expect(matching(.mine, opp: true).count == allKinds.count)
}

@Test func unreadCountsSkipTheTabYouAreOn() {
    var unread = UnreadCounts()
    unread.noteLogged(.touchdown, viewingPlays: false, viewingScores: false)
    unread.noteLogged(.sack, viewingPlays: false, viewingScores: false)
    unread.noteLogged(.tryFailed, viewingPlays: false, viewingScores: false)
    #expect(unread == UnreadCounts(plays: 3, scores: 1))
    unread.noteLogged(.fieldGoal, viewingPlays: true, viewingScores: false)
    #expect(unread == UnreadCounts(plays: 3, scores: 2))
    unread.noteLogged(.fieldGoal, viewingPlays: false, viewingScores: true)
    #expect(unread == UnreadCounts(plays: 4, scores: 2))
}

private func side(_ id: String, _ code: String, color: String, alt: String) -> GameState.Side {
    GameState.Side(espnID: id, team: NFLTeam(mfl: code), location: "", nickname: "", score: 0,
                   abbreviation: code, colorHex: color, alternateColorHex: alt)
}

@Test func monogramFallsBackToAlternateWhenColorsClash() {
    let dal = side("1", "DAL", color: "002a5c", alt: "ffffff")
    let sea = side("2", "SEA", color: "002a5c", alt: "69be28")
    let game = GameState(id: "g", away: dal, home: sea, phase: .live, period: 1, clock: "",
                         possessionESPNID: nil, inRedZone: false)
    #expect(game.monogramColorHex(for: dal) == "002a5c")
    #expect(game.monogramColorHex(for: sea) == "69be28")
}

@Test func inkContrast() {
    #expect(RGB(hex: "ffffff")!.prefersDarkInk)
    #expect(!RGB(hex: "002a5c")!.prefersDarkInk)
}
