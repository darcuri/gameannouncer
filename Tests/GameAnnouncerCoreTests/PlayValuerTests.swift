import Foundation
import Testing
@testable import GameAnnouncerCore

// MARK: Valuing

@Test func fixtureValuesMatchTheLeaguesScoring() throws {
    let v = try W08.valuer(mine: [W08.tuten, W08.higgins, W08.bowers, W08.jeanty, W08.irving], theirs: [W08.burrow, W08.lawrence])
    #expect(v.values(for: W08.tutenTD, in: W08.indAtJax).map(\.points) == [9.9])
    #expect(v.values(for: W08.higginsTD, in: W08.tenAtCin).first { $0.player == W08.higgins }?.points == 8.7)
    #expect(v.values(for: W08.higginsTD, in: W08.tenAtCin).first { $0.player == W08.burrow }?.points == 4.85)
    #expect(v.values(for: W08.bowersTD, in: W08.lvAtNyj).first?.points == 7.7, "1.5 per TE catch")
    #expect(v.values(for: W08.jeantyCatch, in: W08.lvAtNyj).first?.points == 5.5)
    #expect(v.values(for: W08.irvingRun, in: W08.tbAtAtl).first?.points == 4.6)
    #expect(v.values(for: W08.boerkircherTD, in: W08.indAtJax).first { $0.player == W08.lawrence }?.points == 5.55)
}

@Test func bigMeansStrictlyMoreThanTheThreshold() throws {
    let v = try W08.valuer(mine: [W08.jeanty, W08.irving], theirs: [W08.lawrence])
    #expect(v.impacts(for: W08.jeantyCatch, in: W08.lvAtNyj).map(\.player) == [W08.jeanty])
    #expect(v.impacts(for: W08.irvingRun, in: W08.tbAtAtl).isEmpty, "46 yards is 4.6")
    #expect(v.impacts(for: W08.boerkircherTD, in: W08.indAtJax).map(\.points) == [5.55], "the QB's 31-yard TD pass")
    let exactly = try W08.valuer(mine: [W08.jeanty], threshold: 5.5)
    #expect(exactly.impacts(for: W08.jeantyCatch, in: W08.lvAtNyj).isEmpty, "exactly the threshold isn't big")
}

@Test func impactsCarryWhatHappenedForTheCall() throws {
    let v = try W08.valuer(mine: [W08.jeanty])
    let impact = try #require(v.impacts(for: W08.jeantyCatch, in: W08.lvAtNyj).first)
    #expect(impact.isMine && impact.role == .receiver && impact.yards == 45 && impact.passer == "K.Cousins")
}

@Test func sameAbbreviationOnOneTeamIsToldApartByFirstName() throws {
    let catchTD = W08.play("401873028475", .touchdown,
                       "(Shotgun) T.Lawrence pass short middle to Bri.Thomas for 12 yards, TOUCHDOWN. C.Little extra point is GOOD, Center-R.Matiscik, Holder-L.Cooke.",
                       offense: "30", home: 7)
    let v = try W08.valuer(mine: [W08.briThomas, W08.bryThomas])
    #expect(v.impacts(for: catchTD, in: W08.indAtJax).map(\.player) == [W08.briThomas])
}

@Test func teamIsAFilterForSharedNames() throws {
    // "J.Williams" on Dallas is Javonte, never Detroit's Jameson.
    let dalAtAri = GameState(id: "g", away: W08.side("6", "DAL", "Dallas", "Cowboys"), home: W08.side("22", "ARI", "Arizona", "Cardinals"),
                             phase: .live, period: 1, clock: "", possessionESPNID: nil, inRedZone: false)
    let run = W08.play("1", .other, "J.Williams up the middle for 55 yards (Ma.Wilson).", offense: "6")
    let v = try W08.valuer(mine: [W08.jameson], theirs: [W08.javonte])
    #expect(v.impacts(for: run, in: dalAtAri).map(\.player) == [W08.javonte])
    #expect(v.impacts(for: run, in: dalAtAri).first?.isMine == false)
}

@Test func defensesScoreTheirOwnPlaysOnly() throws {
    let v = try W08.valuer(mine: [W08.jaguars], theirs: [W08.colts])
    let values = v.values(for: W08.pickSix, in: W08.indAtJax)
    #expect(values.map(\.player) == [W08.jaguars])
    #expect(values.first?.points == 8, "2 for the pick, 6 for the TD")
    // The other defense gets nothing for the offense's touchdown.
    #expect(v.values(for: W08.tutenTD, in: W08.indAtJax).isEmpty)
}

@Test func playsThatLosePointsNeverCount() throws {
    let v = try W08.valuer(mine: [W08.tuten], threshold: 1)
    let loss = W08.play("1", .other, "B.Tuten up the middle to JAX 20 for -4 yards (A.Gardner).", offense: "30")
    #expect(v.values(for: loss, in: W08.indAtJax).map(\.points) == [-0.4])
    #expect(v.impacts(for: loss, in: W08.indAtJax).isEmpty)
}

@Test func startersInOtherGamesAreIgnored() throws {
    let v = try W08.valuer(mine: [W08.higgins])
    #expect(v.values(for: W08.tutenTD, in: W08.indAtJax).isEmpty)
}
