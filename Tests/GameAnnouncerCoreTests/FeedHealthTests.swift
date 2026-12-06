import Foundation
import Testing
@testable import GameAnnouncerCore

private let t0 = Date(timeIntervalSince1970: 1_000_000)

@Test func feedStartsHealthyWithNoData() {
    let health = FeedHealth()
    #expect(health.overall == .healthy)
    #expect(health.source(.espnScoreboard).successRate == nil)
    #expect(health.source(.espnScoreboard).lastSuccess == nil)
}

@Test func feedKeepsOnlyTheLast20Refreshes() {
    var health = FeedHealth()
    for i in 0..<30 { health.record(.espnScoreboard, success: i >= 10, at: t0) }
    let source = health.source(.espnScoreboard)
    #expect(source.attempts == 20)
    #expect(source.successRate == 1)
}

@Test func feedSuccessRateAndLastSuccess() {
    var health = FeedHealth()
    for i in 0..<10 { health.record(.mflLiveScoring, success: i % 2 == 0, at: t0.addingTimeInterval(Double(i))) }
    let source = health.source(.mflLiveScoring)
    #expect(source.successRate == 0.5)
    #expect(source.lastSuccess == t0.addingTimeInterval(8))
}

@Test func oneFailureDegradesThreeInARowIsDown() {
    var health = FeedHealth()
    for _ in 0..<5 { health.record(.espnScoreboard, success: true, at: t0) }
    health.record(.espnScoreboard, success: false, at: t0)
    #expect(health.source(.espnScoreboard).status == .degraded)
    health.record(.espnScoreboard, success: false, at: t0)
    #expect(health.source(.espnScoreboard).status == .degraded)
    health.record(.espnScoreboard, success: false, at: t0)
    #expect(health.source(.espnScoreboard).status == .down)
    health.record(.espnScoreboard, success: true, at: t0)
    #expect(health.source(.espnScoreboard).status == .degraded) // 6 of 9 recent refreshes succeeded
}

@Test func recoveredFeedBecomesHealthyOnceFailuresAgeOut() {
    var health = FeedHealth()
    health.record(.espnPlays, success: false, at: t0)
    for _ in 0..<20 { health.record(.espnPlays, success: true, at: t0) }
    #expect(health.source(.espnPlays).status == .healthy)
}

@Test func overallIsTheWorstFeed() {
    var health = FeedHealth()
    health.record(.espnScoreboard, success: true, at: t0)
    for _ in 0..<3 { health.record(.mflLiveScoring, success: false, at: t0) }
    #expect(health.overall == .down)
}

@Test func mflScoreChangeIgnoresBaselineAndRepeats() {
    var health = FeedHealth()
    health.recordMFLScores(signature: 1, at: t0)
    #expect(health.mflScoresChanged == nil)
    health.recordMFLScores(signature: 1, at: t0.addingTimeInterval(30))
    #expect(health.mflScoresChanged == nil)
    health.recordMFLScores(signature: 2, at: t0.addingTimeInterval(60))
    #expect(health.mflScoresChanged == t0.addingTimeInterval(60))
    health.recordMFLScores(signature: 2, at: t0.addingTimeInterval(90))
    #expect(health.mflScoresChanged == t0.addingTimeInterval(60))
}

@Test func demoFeedIsHealthy() {
    #expect(FeedHealth.demo.overall == .healthy)
}
