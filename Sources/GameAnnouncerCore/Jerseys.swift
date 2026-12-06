import Foundation

extension NFLTeam {
    /// ESPN's team abbreviation ("GB" for MFL's "GBP"), or nil for codes that aren't one of
    /// the 32 NFL teams (free agents, "XX", and so on).
    public var espnAbbreviation: String? {
        let abbreviation = Self.mflToESPN[code] ?? code
        return Self.espnAbbreviations.contains(abbreviation) ? abbreviation : nil
    }

    private static let mflToESPN = [
        "GBP": "GB", "KCC": "KC", "LVR": "LV", "NEP": "NE", "NOS": "NO",
        "SFO": "SF", "TBB": "TB", "JAC": "JAX", "WAS": "WSH",
    ]

    private static let espnAbbreviations: Set<String> = [
        "ARI", "ATL", "BAL", "BUF", "CAR", "CHI", "CIN", "CLE", "DAL", "DEN", "DET", "GB",
        "HOU", "IND", "JAX", "KC", "LAC", "LAR", "LV", "MIA", "MIN", "NE", "NO", "NYG",
        "NYJ", "PHI", "PIT", "SEA", "SF", "TB", "TEN", "WSH",
    ]
}

/// Jersey numbers from ESPN, keyed by ESPN athlete ID. MFL's numbers are often stale or
/// missing, so these win wherever both sources know the player. "0" is a real number.
public struct JerseyOverrides: Sendable, Equatable {
    public private(set) var byESPNID: [String: String]

    public init(_ byESPNID: [String: String] = [:]) { self.byESPNID = byESPNID }

    public var isEmpty: Bool { byESPNID.isEmpty }

    /// Decodes ESPN's `teams/{team}/roster` response, where `athletes` is a list of position
    /// groups (offense, defense, ...) whose `items` are athletes.
    public init(rosterJSON data: Data) throws {
        let roster = try JSONDecoder().decode(RosterWire.self, from: data)
        self.init()
        for athlete in roster.athletes.flatMap(\.items) { set(athlete.id, athlete.jersey) }
    }

    /// Adds one number. Blank numbers are ignored; "0" is kept.
    public mutating func set(_ espnID: String, _ jersey: String?) {
        guard let jersey = jersey?.trimmingCharacters(in: .whitespaces), !jersey.isEmpty else { return }
        byESPNID[espnID] = jersey
    }

    /// Adds another source's numbers. On conflict, `other` wins.
    public mutating func merge(_ other: JerseyOverrides) {
        byESPNID.merge(other.byESPNID) { _, new in new }
    }

    /// ESPN's number if known, else MFL's.
    public func jersey(for player: FantasyPlayer) -> String? {
        player.espnID.flatMap { byESPNID[$0] } ?? player.jersey
    }

    private struct RosterWire: Decodable {
        struct Group: Decodable {
            let items: [Athlete]
            enum CodingKeys: String, CodingKey { case items }
            init(from decoder: Decoder) throws {
                items = try decoder.container(keyedBy: CodingKeys.self).decodeIfPresent([Athlete].self, forKey: .items) ?? []
            }
        }
        struct Athlete: Decodable {
            let id: String
            let jersey: String?
            enum CodingKeys: String, CodingKey { case id, jersey }
            init(from decoder: Decoder) throws {
                let c = try decoder.container(keyedBy: CodingKeys.self)
                id = try c.decode(String.self, forKey: .id)
                jersey = try? c.decodeIfPresent(String.self, forKey: .jersey)
            }
        }
        let athletes: [Group]
    }
}

extension PlayerDatabase {
    /// A copy with ESPN's jersey numbers applied.
    public func applying(_ jerseys: JerseyOverrides) -> PlayerDatabase {
        guard !jerseys.isEmpty else { return self }
        return PlayerDatabase(players: players.values.map { player in
            var player = player
            player.jersey = jerseys.jersey(for: player)
            return player
        })
    }
}
