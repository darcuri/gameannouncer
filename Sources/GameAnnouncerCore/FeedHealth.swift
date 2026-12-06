import Foundation

/// The feeds the app polls.
public enum FeedSource: String, Sendable, CaseIterable, Identifiable {
    case espnScoreboard, espnPlays, mflLiveScoring

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .espnScoreboard: "ESPN scoreboard"
        case .espnPlays: "ESPN play-by-play"
        case .mflLiveScoring: "MFL live scoring"
        }
    }
}

public enum FeedStatus: Int, Sendable, Comparable {
    case healthy, degraded, down

    public var label: String {
        switch self {
        case .healthy: "Healthy"
        case .degraded: "Degraded"
        case .down: "Down"
        }
    }

    public static func < (a: FeedStatus, b: FeedStatus) -> Bool { a.rawValue < b.rawValue }
}

/// Bookkeeping for how the feeds are doing: the last success, the outcome of the last 20
/// refreshes, and for MFL when the player scores last changed. Pure; `LiveSession.refresh()`
/// feeds it and the status bar reads it.
public struct FeedHealth: Sendable, Equatable {
    public static let window = 20
    /// Consecutive failures that make a feed "down" rather than "degraded".
    public static let downAfter = 3

    public struct Source: Sendable, Equatable {
        public var lastSuccess: Date?
        /// Newest last, at most `window` long.
        public var outcomes: [Bool] = []

        public var attempts: Int { outcomes.count }
        public var successes: Int { outcomes.filter { $0 }.count }
        /// 0...1 over the recorded refreshes, or nil before the first.
        public var successRate: Double? { outcomes.isEmpty ? nil : Double(successes) / Double(outcomes.count) }
        public var consecutiveFailures: Int { outcomes.reversed().prefix { !$0 }.count }

        public var status: FeedStatus {
            if consecutiveFailures >= FeedHealth.downAfter { return .down }
            if consecutiveFailures > 0 || (successRate ?? 1) < 0.9 { return .degraded }
            return .healthy
        }
    }

    public private(set) var sources: [FeedSource: Source] = [:]
    /// When MFL's player scores last differed from the previous fetch.
    public private(set) var mflScoresChanged: Date?
    private var scoreSignature: Int?

    public init() {}

    /// A feed that always reads healthy, for demo mode.
    public static var demo: FeedHealth {
        var health = FeedHealth()
        let now = Date.now
        for source in FeedSource.allCases {
            for _ in 0..<window { health.record(source, success: true, at: now) }
        }
        health.mflScoresChanged = now.addingTimeInterval(-95)
        return health
    }

    public func source(_ source: FeedSource) -> Source { sources[source] ?? Source() }

    public mutating func record(_ source: FeedSource, success: Bool, at time: Date) {
        var entry = sources[source] ?? Source()
        entry.outcomes.append(success)
        if entry.outcomes.count > Self.window { entry.outcomes.removeFirst(entry.outcomes.count - Self.window) }
        if success { entry.lastSuccess = time }
        sources[source] = entry
    }

    /// Notes a successful MFL fetch's scores. The first fetch is only a baseline.
    public mutating func recordMFLScores(signature: Int, at time: Date) {
        if let scoreSignature, scoreSignature != signature { mflScoresChanged = time }
        scoreSignature = signature
    }

    /// The worst status among feeds that have been tried; healthy before anything has.
    public var overall: FeedStatus {
        sources.values.map(\.status).max() ?? .healthy
    }
}
