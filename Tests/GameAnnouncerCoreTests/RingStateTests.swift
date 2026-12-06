import Foundation
import Testing
@testable import GameAnnouncerCore

private let buf = NFLTeam(mfl: "BUF"), mia = NFLTeam(mfl: "MIA")

private func game(_ phase: GameState.Phase, possession: String? = nil, redZone: Bool = false,
                  liveDown: Bool = true) -> GameState {
    GameState(
        id: "G1",
        away: .init(espnID: "2", team: buf, location: "Buffalo", nickname: "Bills", score: 17),
        home: .init(espnID: "15", team: mia, location: "Miami", nickname: "Dolphins", score: 10),
        phase: phase, period: 3, clock: "4:12", possessionESPNID: possession, inRedZone: redZone, isLiveDown: liveDown)
}

@Test func ringFollowsTheGame() {
    #expect(RingState.of(game: nil, team: buf) == .none)  // bye
    #expect(RingState.of(game: game(.final), team: buf) == .none)
    #expect(RingState.of(game: game(.scheduled), team: buf) == .preGame)
    #expect(RingState.of(game: game(.halftime), team: buf) == .live)
    #expect(RingState.of(game: game(.live), team: buf) == .live)
    #expect(RingState.of(game: game(.live, possession: "2"), team: buf) == .hasBall)
    #expect(RingState.of(game: game(.live, possession: "2"), team: mia) == .live)
    #expect(RingState.of(game: game(.live, possession: "2", redZone: true), team: buf) == .redZone)
    #expect(RingState.of(game: game(.live, possession: "2", redZone: true), team: mia) == .live)
    // A game the team isn't in.
    #expect(RingState.of(game: game(.live, possession: "2"), team: NFLTeam(mfl: "DAL")) == .none)
}

@Test func ringIgnoresStaleRedZoneAndPossession() {
    // Extra point: ESPN keeps isRedZone on, but there's no live down.
    #expect(RingState.of(game: game(.live, possession: "2", redZone: true, liveDown: false), team: buf) == .hasBall)
    // Possession only counts in live play, as with the old football icon.
    #expect(RingState.of(game: game(.halftime, possession: "2", redZone: true), team: buf) == .live)
    #expect(RingState.of(game: game(.final, possession: "2"), team: buf) == .none)
}

@Test func ringDescriptions() {
    #expect(RingState.redZone.description == "in the red zone")
    #expect(RingState.hasBall.description == "has the ball")
    #expect(RingState.none.description == nil)
}

@Test func playerInitials() {
    #expect(FantasyPlayer(id: "1", name: "Brooks, Tyler", position: "QB", team: buf).initials == "TB")
    #expect(FantasyPlayer(id: "2", name: "Penix Jr., Michael", position: "QB", team: buf).initials == "MP")
    #expect(FantasyPlayer(id: "3", name: "St. Brown, Amon-Ra", position: "WR", team: buf).initials == "AS")
    #expect(FantasyPlayer(id: "4", name: "Bills, Buffalo", position: "Def", team: buf).initials == "BUF")
    #expect(FantasyPlayer(id: "5", name: "Packers, Green Bay", position: "Def", team: NFLTeam(mfl: "GBP")).initials == "GB")
    #expect(FantasyPlayer(id: "6", name: "Cher", position: "WR", team: buf).initials == "C")
}

@Test func fieldStripFollowsTheUnitOnTheField() {
    let rb = FantasyPlayer(id: "1", name: "Brooks, Tyler", position: "RB", team: buf)
    let kicker = FantasyPlayer(id: "2", name: "Kick, Pat", position: "PK", team: buf)
    let defense = FantasyPlayer(id: "3", name: "Bills, Buffalo", position: "Def", team: buf)
    let linebacker = FantasyPlayer(id: "4", name: "Backer, Lee", position: "LB", team: buf)
    let specialTeams = FantasyPlayer(id: "5", name: "Bills, Buffalo", position: "ST", team: buf)

    let bufBall = game(.live, possession: "2")
    #expect(bufBall.isOnField(rb))
    #expect(bufBall.isOnField(kicker))
    #expect(!bufBall.isOnField(defense))
    #expect(!bufBall.isOnField(linebacker))
    #expect(bufBall.isOnField(specialTeams))

    let miaBall = game(.live, possession: "15")
    #expect(!miaBall.isOnField(rb))
    #expect(!miaBall.isOnField(kicker))
    #expect(miaBall.isOnField(defense))
    #expect(miaBall.isOnField(linebacker))

    // No possession, not live, or not their game: nobody is on.
    #expect(!game(.live).isOnField(rb))
    #expect(!game(.live).isOnField(defense))
    #expect(!game(.halftime, possession: "2").isOnField(rb))
    #expect(!bufBall.isOnField(FantasyPlayer(id: "6", name: "Other, Guy", position: "RB", team: NFLTeam(mfl: "DAL"))))
}
