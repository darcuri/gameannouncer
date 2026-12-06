import Foundation
import Testing
@testable import GameAnnouncerCore

/// Trimmed from Fixtures/2026-W08/espn_scoreboard: one game per situation the field strip
/// has to handle. yardLine counts from the home team's goal line.
private let scoreboardJSON = """
{"events":[
 {"id":"1","date":"2026-11-01T17:00Z","shortName":"BUF @ MIA",
  "status":{"period":3,"displayClock":"4:12","type":{"name":"STATUS_IN_PROGRESS","state":"in"}},
  "competitions":[{
   "competitors":[
    {"id":"15","homeAway":"home","score":"10","records":[{"type":"total","summary":"1-5"},{"type":"home","summary":"1-2"}],
     "team":{"id":"15","abbreviation":"MIA","location":"Miami","name":"Dolphins","color":"008e97","alternateColor":"fc4c02"}},
    {"id":"2","homeAway":"away","score":"17","records":[{"type":"home","summary":"2-1"},{"type":"total","summary":"5-1"}],
     "team":{"id":"2","abbreviation":"BUF","location":"Buffalo","name":"Bills","color":"00338d","alternateColor":"d50a0a"}}],
   "situation":{"down":2,"yardLine":5,"distance":5,"downDistanceText":"2nd & Goal at MIA 5",
    "shortDownDistanceText":"2nd & Goal","possessionText":"MIA 5","isRedZone":true,"possession":"2",
    "lastPlay":{"text":" (Shotgun) J.Allen pass short right to K.Coleman pushed ob at MIA 5 for 14 yards.","type":{"text":"Pass Reception"}}},
   "broadcasts":[{"market":"national","names":["CBS"]}]}]},
 {"id":"2","date":"2026-11-01T17:00Z","shortName":"SEA @ DAL",
  "status":{"period":2,"displayClock":"1:48","type":{"name":"STATUS_IN_PROGRESS","state":"in"}},
  "competitions":[{
   "competitors":[
    {"id":"6","homeAway":"home","score":"17","team":{"id":"6","abbreviation":"DAL","color":"002a5c","alternateColor":"b0b7bc"}},
    {"id":"26","homeAway":"away","score":"14","team":{"id":"26","abbreviation":"SEA","color":"002a5c","alternateColor":"69be28"}}],
   "situation":{"down":1,"yardLine":38,"distance":10,"downDistanceText":"1st & 10 at DAL 38",
    "possessionText":"DAL 38","isRedZone":false,"possession":"6","lastPlay":{"text":"J.Williams up the middle to DAL 38 for 6 yards."}}}]},
 {"id":"3","date":"2026-11-01T17:00Z","shortName":"DET @ GB",
  "status":{"period":2,"displayClock":"0:00","type":{"name":"STATUS_HALFTIME","state":"in"}},
  "competitions":[{
   "competitors":[
    {"id":"9","homeAway":"home","score":"10","team":{"id":"9","abbreviation":"GB","color":"204e32","alternateColor":"ffb612"}},
    {"id":"8","homeAway":"away","score":"13","team":{"id":"8","abbreviation":"DET","color":"0076b6","alternateColor":"bbbbbb"}}],
   "situation":{"down":1,"yardLine":65,"distance":10,"downDistanceText":"1st & 10 at DET 35","possessionText":"DET 35","isRedZone":false}}]},
 {"id":"4","date":"2026-11-01T17:00Z","shortName":"LV @ PIT",
  "status":{"period":4,"displayClock":"2:00","type":{"name":"STATUS_IN_PROGRESS","state":"in"}},
  "competitions":[{
   "competitors":[
    {"id":"23","homeAway":"home","score":"20","team":{"id":"23","abbreviation":"PIT","color":"000000","alternateColor":"ffb612"}},
    {"id":"13","homeAway":"away","score":"17","team":{"id":"13","abbreviation":"LV","color":"000000","alternateColor":"a5acaf"}}],
   "situation":{"down":-1,"yardLine":88,"distance":0,"possessionText":"LV 12","isRedZone":true,"possession":"23",
    "lastPlay":{"text":"Timeout #2 by LV at 02:00.","type":{"text":"Timeout"}}}}]},
 {"id":"5","date":"2026-11-01T20:25Z","shortName":"CIN @ BAL",
  "status":{"period":0,"displayClock":"0:00","type":{"name":"STATUS_SCHEDULED","state":"pre"}},
  "competitions":[{
   "competitors":[
    {"id":"33","homeAway":"home","team":{"id":"33","abbreviation":"BAL"}},
    {"id":"4","homeAway":"away","team":{"id":"4","abbreviation":"CIN"}}]}]}
]}
"""

private func games() throws -> [String: GameState] {
    let board = try JSONDecoder().decode(ESPNScoreboard.self, from: Data(scoreboardJSON.utf8))
    return Dictionary(uniqueKeysWithValues: board.games.map { ($0.id, $0) })
}

@Test func scoreboardDecodesSituationColorsRecordsAndTV() throws {
    let game = try #require(try games()["1"])
    let field = try #require(game.field)
    #expect(field == FieldSituation(
        yardLine: 5, down: 2, distance: 5, downDistanceText: "2nd & Goal at MIA 5", possessionText: "MIA 5",
        lastPlayText: "(Shotgun) J.Allen pass short right to K.Coleman pushed ob at MIA 5 for 14 yards."))
    #expect(game.away.colorHex == "00338d" && game.away.alternateColorHex == "d50a0a")
    #expect(game.home.colorHex == "008e97")
    #expect(game.away.record == "5-1")  // the "total" record, wherever it is in the list
    #expect(game.home.record == "1-5")
    #expect(game.broadcast == "CBS")
    #expect(try games()["5"]?.field == nil)
}

@Test func awayPossessionDrivesRightToGoal() throws {
    let game = try #require(try games()["1"])
    #expect(game.homeHasBall == false)
    let field = try #require(game.field)
    #expect(field.isGoalToGo(homeHasBall: false))
    #expect(field.yardsToGoal(homeHasBall: false) == 5)
    #expect(field.lineToGain(homeHasBall: false) == 0)
    let markers = try #require(game.fieldMarkers)
    #expect(markers.ball == 0.95)
    #expect(markers.lineToGain == 1.0)  // the home goal line, at the right
    #expect(markers.drivesRight == true)
    #expect(markers.inRedZone)
    #expect(markers.downText == "2nd & Goal at MIA 5")
    #expect(markers.spotText == "Ball on MIA 5 · BUF →")
}

@Test func homePossessionDrivesLeft() throws {
    let game = try #require(try games()["2"])
    #expect(game.homeHasBall == true)
    let field = try #require(game.field)
    #expect(!field.isGoalToGo(homeHasBall: true))
    #expect(field.lineToGain(homeHasBall: true) == 48)
    let markers = try #require(game.fieldMarkers)
    #expect(abs(markers.ball - 0.62) < 1e-9)
    #expect(abs((markers.lineToGain ?? 0) - 0.52) < 1e-9)
    #expect(markers.drivesRight == false)
    #expect(!markers.inRedZone)
    #expect(markers.spotText == "Ball on DAL 38 · ← DAL")
    #expect(markers.lastPlayText == "J.Williams up the middle to DAL 38 for 6 yards.")
}

@Test func halftimeDrawsNothing() throws {
    let game = try #require(try games()["3"])
    #expect(game.phase == .halftime)
    #expect(game.homeHasBall == nil)
    #expect(game.field != nil)  // stale, so ignored
    #expect(game.fieldMarkers == nil)
    // ESPN's abbreviation is kept for display; the team itself uses MFL's code.
    #expect(game.home.abbreviation == "GB")
    #expect(game.home.team == NFLTeam(mfl: "GBP"))
}

@Test func timeoutShowsOnlyTheSpot() throws {
    // down -1 with possession and a stuck isRedZone: no arrow, line to gain or red zone.
    let game = try #require(try games()["4"])
    #expect(game.inRedZone)
    let markers = try #require(game.fieldMarkers)
    #expect(markers == FieldMarkers(ball: 0.12, spotText: "Ball on LV 12", lastPlayText: "Timeout #2 by LV at 02:00."))
}

@Test func liveGameWithoutPossessionShowsOnlyTheSpot() throws {
    var game = try #require(try games()["2"])
    game.possessionESPNID = nil
    let markers = try #require(game.fieldMarkers)
    #expect(markers.drivesRight == nil && markers.lineToGain == nil && !markers.inRedZone)
    #expect(markers.spotText == "Ball on DAL 38")
}

@Test func endZoneColorsAvoidLookalikes() throws {
    let all = try games()
    // Distinct colors: both primaries.
    let bufMia = try #require(all["1"]).endZoneColorHexes
    #expect(bufMia.away == "00338d" && bufMia.home == "008e97")
    // SEA at DAL share 002a5c; LV at PIT share 000000: the home team switches to its alternate.
    let seaDal = try #require(all["2"]).endZoneColorHexes
    #expect(seaDal.away == "002a5c" && seaDal.home == "b0b7bc")
    let lvPit = try #require(all["4"]).endZoneColorHexes
    #expect(lvPit.away == "000000" && lvPit.home == "ffb612")
    // No colors at all: nothing to compare.
    let cinBal = try #require(all["5"]).endZoneColorHexes
    #expect(cinBal.away == nil && cinBal.home == nil)
}

@Test func hexColorsParse() throws {
    let blue = try #require(RGB(hex: "00338d"))
    #expect(blue.red == 0 && abs(blue.green - 0x33 / 255.0) < 1e-9 && abs(blue.blue - 0x8d / 255.0) < 1e-9)
    #expect(RGB(hex: "#FFFFFF") == RGB(hex: "fff"))
    #expect(RGB(hex: "nope") == nil && RGB(hex: "") == nil)
    #expect(try #require(RGB(hex: "ffffff")).luminance > 0.99)
    #expect(try #require(RGB(hex: "000000")).luminance == 0)
}

@Test func fieldMath() {
    let field = FieldSituation(yardLine: 96, down: 1, distance: 10)
    // Home team at the away 4: the line to gain stops at the goal line, and it's goal to go.
    #expect(field.lineToGain(homeHasBall: true) == 100)
    #expect(field.isGoalToGo(homeHasBall: true))
    #expect(field.yardsToGoal(homeHasBall: true) == 4)
    // The away team at its own 4 has 96 to go.
    #expect(field.yardsToGoal(homeHasBall: false) == 96)
    #expect(!field.isGoalToGo(homeHasBall: false))
    #expect(field.lineToGain(homeHasBall: false) == 86)
    #expect(abs(field.fraction - 0.04) < 1e-9)
    #expect(FieldSituation.drivesRight(homeHasBall: false))
    #expect(!FieldSituation.drivesRight(homeHasBall: true))
    // Out-of-range yard lines are clamped; no distance means no line to gain.
    #expect(FieldSituation(yardLine: 104).yardLine == 100)
    #expect(FieldSituation(yardLine: 50).lineToGain(homeHasBall: true) == nil)
    #expect(!FieldSituation(yardLine: 50, down: -1).isLiveDown)
    #expect(FieldSituation(yardLine: 50, lastPlayText: "").lastPlayText == nil)
}

@Test func espnAbbreviationsRoundTrip() {
    #expect(NFLTeam(mfl: "GBP").espnAbbreviation == "GB")
    #expect(NFLTeam(mfl: "WAS").espnAbbreviation == "WSH")
    #expect(NFLTeam(mfl: "BUF").espnAbbreviation == "BUF")
    #expect(NFLTeam(espn: "JAX").espnAbbreviation == "JAX")
}
