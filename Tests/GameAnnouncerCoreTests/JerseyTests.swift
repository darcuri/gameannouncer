import Foundation
import Testing
@testable import GameAnnouncerCore

private let rosterSample = """
{"team":{"id":"9","abbreviation":"GB"},"athletes":[
 {"position":"offense","items":[
  {"id":"4701936","fullName":"Matthew Golden","jersey":"0"},
  {"id":"1","fullName":"No Number"},
  {"id":"2","fullName":"Blank","jersey":""}]},
 {"position":"defense","items":[{"id":"3","fullName":"Def Guy","jersey":"54"}]},
 {"position":"suspended","items":[]}]}
"""

@Test func jerseyOverridesDecodeRoster() throws {
    let jerseys = try JerseyOverrides(rosterJSON: Data(rosterSample.utf8))
    #expect(jerseys.byESPNID == ["4701936": "0", "3": "54"])
}

@Test func espnJerseyOverridesMFLAndKeepsZero() {
    let golden = FantasyPlayer(id: "1", name: "Golden, Matthew", position: "WR", team: NFLTeam(mfl: "GBP"),
                               jersey: "22", espnID: "4701936")
    let missing = FantasyPlayer(id: "2", name: "Coleman, Keon", position: "WR", team: NFLTeam(mfl: "BUF"),
                                jersey: nil, espnID: "5")
    let unknown = FantasyPlayer(id: "3", name: "Else, Some", position: "RB", team: NFLTeam(mfl: "BUF"),
                                jersey: "31", espnID: "99")
    let noESPN = FantasyPlayer(id: "4", name: "Bills, Buffalo", position: "Def", team: NFLTeam(mfl: "BUF"), jersey: "7")
    let db = PlayerDatabase(players: [golden, missing, unknown, noESPN])
        .applying(JerseyOverrides(["4701936": "0", "5": "0"]))
    #expect(db.players["1"]?.jersey == "0")
    #expect(db.players["2"]?.jersey == "0")
    #expect(db.players["3"]?.jersey == "31")  // missing from ESPN: MFL's number stays
    #expect(db.players["4"]?.jersey == "7")
}

@Test func jerseyOverridesIgnoreBlankAndMergeNewerWins() {
    var jerseys = JerseyOverrides()
    jerseys.set("1", "")
    jerseys.set("2", nil)
    #expect(jerseys.isEmpty)
    jerseys.set("1", "8")
    jerseys.merge(JerseyOverrides(["1": "9", "2": "0"]))
    #expect(jerseys.byESPNID == ["1": "9", "2": "0"])
}

@Test func nflTeamMapsToESPNAbbreviation() {
    #expect(NFLTeam(mfl: "GBP").espnRosterAbbreviation == "GB")
    #expect(NFLTeam(mfl: "KCC").espnRosterAbbreviation == "KC")
    #expect(NFLTeam(mfl: "JAC").espnRosterAbbreviation == "JAX")
    #expect(NFLTeam(mfl: "WAS").espnRosterAbbreviation == "WSH")
    #expect(NFLTeam(mfl: "BUF").espnRosterAbbreviation == "BUF")
    #expect(NFLTeam(mfl: "FA").espnRosterAbbreviation == nil)
}
