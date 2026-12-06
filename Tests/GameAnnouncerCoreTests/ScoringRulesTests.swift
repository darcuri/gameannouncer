import Foundation
import Testing
@testable import GameAnnouncerCore

/// League 10479's rules as MFL's `TYPE=rules` export returned them on 2026-12-06.
func leagueRules() throws -> ScoringRules {
    let url = try #require(Bundle.module.url(forResource: "rules-10479", withExtension: "json", subdirectory: "TestData"))
    return try ScoringRules(json: Data(contentsOf: url))
}

@Test func decodesTheLeaguesRuleGroups() throws {
    let rules = try leagueRules()
    #expect(rules.groups.map(\.positions) == [["Def"], ["TE"], ["QB", "RB", "WR", "PK"]])
    #expect(rules.rules(for: "TE").contains(.init(event: "CC", range: 0...99, points: .perUnit(1.5))))
    #expect(rules.rules(for: "WR").contains(.init(event: "CC", range: 0...99, points: .perUnit(1))))
    // "*.1" without a leading zero.
    #expect(rules.rules(for: "RB").contains(.init(event: "RY", range: 0...999, points: .perUnit(0.1))))
    #expect(rules.rules(for: "Def").contains(.init(event: "TPA", range: 0...1, points: .flat(10))))
    #expect(rules.rules(for: "K").isEmpty)
}

@Test func singleGroupAndSingleRuleArriveAsObjects() throws {
    let json = """
    {"rules":{"positionRules":{"positions":"WR","rule":{"event":{"$t":"CY"},"range":{"$t":"0-999"},"points":{"$t":"*0.1"}}}}}
    """
    let rules = try ScoringRules(json: Data(json.utf8))
    #expect(rules.rules(for: "WR") == [.init(event: "CY", range: 0...999, points: .perUnit(0.1))])
}

@Test func rangesAndPointsParse() {
    #expect(ScoringRules.Rule.parseRange("0-999") == 0...999)
    #expect(ScoringRules.Rule.parseRange("-999-0") == -999...0)
    #expect(ScoringRules.Rule.parseRange("-10--1") == -10...(-1))
    #expect(ScoringRules.Rule.parseRange("50") == 50...50)
    #expect(ScoringRules.Rule.parseRange("x") == nil)
    #expect(ScoringRules.Rule.parsePoints("*0.05") == .perUnit(0.05))
    #expect(ScoringRules.Rule.parsePoints("*.1") == .perUnit(0.1))
    #expect(ScoringRules.Rule.parsePoints("-2") == .flat(-2))
}

@Test func playPointsUseTheLeaguesRates() throws {
    let rules = try leagueRules()
    // Brock Bowers' 2-yard TD catch: 1.5 per TE catch + 0.2 + 6 = 7.7.
    #expect(rules.points(for: ["CC": 1, "CY": 2, "#C": 1, "RC": 2], position: "TE") == 7.7)
    // The same catch for a WR is 7.2.
    #expect(rules.points(for: ["CC": 1, "CY": 2, "#C": 1, "RC": 2], position: "WR") == 7.2)
    // A 31-yard TD pass: 31 × 0.05 + 4 = 5.55, exactly.
    #expect(rules.points(for: ["PA": 1, "PC": 1, "PY": 31, "#P": 1, "PS": 31], position: "QB") == 5.55)
}

@Test func fieldGoalsScoreByLength() throws {
    let rules = try leagueRules()
    #expect(rules.points(for: ["FG": 37, "#F": 1], position: "PK") == 3)
    #expect(rules.points(for: ["FG": 49, "#F": 1], position: "PK") == 4)
    #expect(rules.points(for: ["FG": 61, "#F": 1], position: "PK") == 6)
    #expect(rules.points(for: ["MG": 61, "#M": 1], position: "PK") == 0)
}

@Test func gameTotalsAndTiersAreNotPerPlay() throws {
    let rules = try leagueRules()
    // Points-allowed tiers and the win bonus depend on the final score, not one play.
    #expect(rules.points(for: ["TPA": 0, "DIF": 7], position: "Def") == 0)
    // A pick six: 2 for the interception, 6 for the defensive TD.
    #expect(rules.points(for: ["IC": 1, "#T": 1, "TT": 92], position: "Def") == 8)
    #expect(rules.points(for: ["SK": 1, "SKY": 7], position: "Def") == 1)

    let bonus = ScoringRules(groups: [.init(positions: ["QB"], rules: [
        .init(event: "PY", range: 300...999, points: .flat(3)),
        .init(event: "PY", range: 300...999, points: .perUnit(0.1)),
        .init(event: "PY", range: 0...999, points: .perUnit(0.04)),
    ])])
    #expect(bonus.points(for: ["PY": 50], position: "QB") == 2)
}
