import Foundation

// Wire models for ESPN's site API. Only the fields we use are decoded; everything is
// optional where ESPN has been seen to omit it. Convert to domain types (GameState, Play)
// right away rather than passing these around.

public struct ESPNScoreboard: Decodable, Sendable {
    public struct Season: Decodable, Sendable { public let type: Int? }
    public struct Week: Decodable, Sendable { public let number: Int? }

    public let events: [ESPNEvent]
    public let season: Season?
    public let week: Week?

    public var games: [GameState] { events.compactMap(\.gameState) }

    /// The regular-season week, for when there's no MFL league to ask. Nil in the preseason
    /// and playoffs (season types 1 and 3), whose weeks restart at 1.
    public var regularSeasonWeek: Int? { season?.type == 2 ? week?.number : nil }
}

public struct ESPNEvent: Decodable, Sendable {
    public let id: String
    public let date: String?   // "2026-11-01T18:00Z" (no seconds, so not plain ISO 8601)
    public let shortName: String
    public let status: ESPNStatus
    public let competitions: [ESPNCompetition]

    public var isLive: Bool { status.type.state == "in" }
    public var isFinal: Bool { status.type.state == "post" }
}

public struct ESPNStatus: Decodable, Sendable {
    public struct Kind: Decodable, Sendable {
        public let name: String   // STATUS_SCHEDULED, STATUS_IN_PROGRESS, STATUS_HALFTIME, STATUS_FINAL, ...
        public let state: String  // pre / in / post
    }
    public let period: Int?
    public let displayClock: String?
    public let type: Kind
}

public struct ESPNCompetition: Decodable, Sendable {
    public struct Competitor: Decodable, Sendable {
        public struct Team: Decodable, Sendable {
            public let id: String
            public let abbreviation: String
            public let location: String?
            public let name: String?
            /// Hex without "#": "00338d".
            public let color: String?
            public let alternateColor: String?
        }
        public struct Record: Decodable, Sendable {
            public let type: String?     // "total", "home", "road"
            public let summary: String?  // "5-1"
        }
        public let id: String
        public let homeAway: String
        public let score: String?
        public let team: Team
        public let records: [Record]?
    }
    public struct Situation: Decodable, Sendable {
        public struct LastPlay: Decodable, Sendable {
            public struct Kind: Decodable, Sendable { public let text: String? }
            public let text: String?  // often with a leading space
            public let type: Kind?
        }
        public let possession: String?
        public let isRedZone: Bool?
        /// -1 between plays that aren't downs: extra-point tries and kickoffs.
        public let down: Int?
        public let downDistanceText: String?       // "2nd & Goal at MIA 5"
        public let shortDownDistanceText: String?  // "2nd & Goal"
        /// Yards from the home team's goal line, 0–100.
        public let yardLine: Int?
        public let distance: Int?
        public let possessionText: String?         // "MIA 5", or "50" at midfield
        public let lastPlay: LastPlay?
    }
    public struct Broadcast: Decodable, Sendable { public let names: [String]? }
    public let competitors: [Competitor]
    public let situation: Situation?
    public let broadcasts: [Broadcast]?
}

public struct ESPNSummary: Decodable, Sendable {
    public struct Header: Decodable, Sendable {
        public let id: String
        public let competitions: [ESPNCompetition]
    }
    public struct Drives: Decodable, Sendable {
        public struct Drive: Decodable, Sendable { public let plays: [ESPNPlay]? }
        public let previous: [Drive]?
        public let current: Drive?
    }
    public struct ScoringPlay: Decodable, Sendable {
        public let id: String
        public let text: String
    }

    /// One team's injury list. It updates during the game.
    public struct TeamInjuries: Decodable, Sendable {
        public struct Entry: Decodable, Sendable {
            public struct Athlete: Decodable, Sendable { public let id: String? }
            public struct Details: Decodable, Sendable { public let type: String?; public let detail: String? }
            public let status: String?
            public let date: String?
            public let athlete: Athlete?
            public let details: Details?
        }
        public let injuries: [Entry]?
    }

    public let header: Header
    public let drives: Drives?
    public let scoringPlays: [ScoringPlay]?
    public let injuries: [TeamInjuries]?

    /// Injury designations for both teams, by ESPN athlete ID.
    public var injuryReports: [String: InjuryReport] {
        var result: [String: InjuryReport] = [:]
        for entry in (injuries ?? []).flatMap({ $0.injuries ?? [] }) {
            guard let id = entry.athlete?.id, let status = entry.status, !status.isEmpty else { continue }
            let details = [entry.details?.type, entry.details?.detail]
                .compactMap { $0 }.filter { !$0.isEmpty && $0 != "Not Specified" }
            result[id] = InjuryReport(status: status, details: details.isEmpty ? nil : details.joined(separator: ", "),
                                      updated: entry.date.flatMap(ESPNEvent.parseDate))
        }
        return result
    }

    public var eventID: String { header.id }

    /// Every play in game order, with scoring plays carrying ESPN's clean summary text
    /// ("Ja'Marr Chase 30 Yd pass from Joe Burrow (Evan McPherson Kick)") instead of the raw
    /// play-by-play text.
    public var plays: [Play] {
        let clean = Dictionary((scoringPlays ?? []).map { ($0.id, $0.text) }, uniquingKeysWith: { a, _ in a })
        let raw = (drives?.previous ?? []).flatMap { $0.plays ?? [] } + (drives?.current?.plays ?? [])
        var seen = Set<String>()
        return raw
            .filter { seen.insert($0.id).inserted } // the current drive can repeat the last previous one
            .sorted { $0.sequence < $1.sequence }
            .map { $0.play(summaryText: clean[$0.id]) }
    }
}

public struct ESPNPlay: Decodable, Sendable {
    public struct Kind: Decodable, Sendable { public let id: String?; public let text: String }
    public struct Period: Decodable, Sendable { public let number: Int }
    public struct Clock: Decodable, Sendable { public let displayValue: String? }
    public struct Spot: Decodable, Sendable {
        public struct Team: Decodable, Sendable { public let id: String? }
        public let team: Team?
    }

    public let id: String
    public let sequenceNumber: String?
    public let type: Kind?
    public let text: String?
    public let awayScore: Int?
    public let homeScore: Int?
    public let period: Period?
    public let clock: Clock?
    public let scoringPlay: Bool?
    public let isTurnover: Bool?
    public let wallclock: String?
    public let start: Spot?
    public let statYardage: Int?

    var sequence: Int { Int(sequenceNumber ?? "") ?? Int(id.suffix(6)) ?? 0 }

    func play(summaryText: String?) -> Play {
        Play(
            id: id,
            sequence: sequence,
            kind: PlayKind(espnType: type?.text ?? "", isScoring: scoringPlay ?? false),
            text: summaryText ?? text ?? "",
            awayScore: awayScore ?? 0,
            homeScore: homeScore ?? 0,
            period: period?.number ?? 0,
            clock: clock?.displayValue ?? "",
            offenseTeamID: start?.team?.id,
            isTurnover: isTurnover ?? false,
            wallclock: wallclock.flatMap { try? Date($0, strategy: .iso8601) },
            rawText: summaryText == nil ? nil : text,
            statYardage: statYardage
        )
    }
}

extension ESPNEvent {
    var gameState: GameState? {
        guard let competition = competitions.first,
              let away = competition.competitors.first(where: { $0.homeAway == "away" }),
              let home = competition.competitors.first(where: { $0.homeAway == "home" })
        else { return nil }

        func side(_ c: ESPNCompetition.Competitor) -> GameState.Side {
            GameState.Side(
                espnID: c.team.id,
                team: NFLTeam(espn: c.team.abbreviation),
                location: c.team.location ?? c.team.abbreviation,
                nickname: c.team.name ?? c.team.abbreviation,
                score: Int(c.score ?? "") ?? 0,
                abbreviation: c.team.abbreviation,
                colorHex: c.team.color,
                alternateColorHex: c.team.alternateColor,
                record: c.records?.first { $0.type == "total" }?.summary
            )
        }

        let phase: GameState.Phase = switch status.type.state {
        case "in": status.type.name == "STATUS_HALFTIME" ? .halftime : .live
        case "post": .final
        default: .scheduled
        }

        let situation = competition.situation
        return GameState(
            id: id,
            away: side(away),
            home: side(home),
            phase: phase,
            period: status.period ?? 0,
            clock: status.displayClock ?? "",
            possessionESPNID: situation?.possession,
            inRedZone: situation?.isRedZone ?? false,
            isLiveDown: (situation?.down ?? 0) >= 1,
            kickoff: date.flatMap(Self.parseDate),
            field: situation.flatMap { s in
                s.yardLine.map { yardLine in
                    FieldSituation(
                        yardLine: yardLine, down: s.down, distance: s.distance,
                        downDistanceText: s.downDistanceText, possessionText: s.possessionText,
                        lastPlayText: s.lastPlay?.text?.trimmingCharacters(in: .whitespacesAndNewlines)
                    )
                }
            },
            broadcast: competition.broadcasts?.flatMap { $0.names ?? [] }.first
        )
    }

    static func parseDate(_ s: String) -> Date? {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        for format in ["yyyy-MM-dd'T'HH:mmX", "yyyy-MM-dd'T'HH:mm:ssX"] {
            f.dateFormat = format
            if let d = f.date(from: s) { return d }
        }
        return nil
    }
}
