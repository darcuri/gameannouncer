import Testing
@testable import GameAnnouncerCore

private func side(_ id: String, _ code: String, _ city: String, _ name: String) -> GameState.Side {
    .init(espnID: id, team: NFLTeam(mfl: code), location: city, nickname: name, score: 10)
}

private let game = GameState(id: "g", away: side("1", "GBP", "Green Bay", "Packers"), home: side("2", "CHI", "Chicago", "Bears"),
                             phase: .live, period: 3, clock: "5:00", possessionESPNID: nil, inRedZone: false)

@Test func testCallUsesTheStartersAndTheirGame() {
    let qb = FantasyPlayer(id: "1", name: "Love, Jordan", position: "QB", team: NFLTeam(mfl: "GBP"))
    let wr = FantasyPlayer(id: "2", name: "Golden, Matthew", position: "WR", team: NFLTeam(mfl: "GBP"))
    let text = TestCall.text(starters: [wr, qb], games: [game], style: .standard)
    #expect(text.contains("Matthew Golden"))
    #expect(text.contains("pass from Jordan Love"))
    #expect(text.contains("Green Bay Packers"))
    #expect(text.contains("lead 7 to 0"))
}

@Test func testCallForAQuarterbackRuns() {
    let qb = FantasyPlayer(id: "1", name: "Love, Jordan", position: "QB", team: NFLTeam(mfl: "GBP"))
    let text = TestCall.text(starters: [qb], games: [game], style: .standard)
    #expect(text.contains("Jordan Love 4 yard run"))
}

@Test func testCallEventIsABannerTouchdown() {
    let event = TestCall.event(starters: [], games: [])
    #expect(event.kind == .touchdown)
    #expect(Announcement.bannerLabel(for: event.kind) != nil)
    #expect(!event.tryPending)
}

@Test func testCallIsNeutralWithoutALeagueOrAGame() {
    let text = TestCall.text(starters: [], games: [], style: .standard)
    #expect(text.contains("Sam Sample"))
    #expect(text.contains("Test Town Comets"))
    // A starter whose team isn't playing today doesn't leak into the sample.
    let idle = FantasyPlayer(id: "9", name: "Idle, Ian", position: "WR", team: NFLTeam(mfl: "MIA"))
    #expect(!TestCall.text(starters: [idle], games: [game], style: .standard).contains("Ian Idle"))
}

@Test func testCallFollowsTheCommentatorStyle() {
    let text = TestCall.text(starters: [], games: [], style: .hype)
    #expect(text.hasPrefix("TOUCHDOWN!"))
}
