import Foundation

/// A league's scoring rules, from MFL's `TYPE=rules` export.
///
/// The export groups rules by position: `{"rules":{"positionRules":[{"positions":"QB|RB|WR|PK",
/// "rule":[{"event":{"$t":"PY"},"range":{"$t":"0-999"},"points":{"$t":"*0.05"}}, …]}, …]}}`.
/// `positionRules` and `rule` are OneOrMany. `event` is a stat code ("PY" passing yards,
/// "#C" receiving TDs, "CC" receptions, "FG" field goal length; `TYPE=allRules` names them all),
/// `range` is the values the rule applies to ("0-999", or "-999-0"), and `points` is either
/// flat ("6") or per unit ("*0.1").
public struct ScoringRules: Sendable, Equatable {
    public struct Rule: Sendable, Equatable {
        public enum Points: Sendable, Equatable {
            case flat(Double)
            case perUnit(Double)
        }
        public var event: String
        public var range: ClosedRange<Double>
        public var points: Points

        public init(event: String, range: ClosedRange<Double>, points: Points) {
            self.event = event
            self.range = range
            self.points = points
        }

        /// "0-999", "-999-0", "-10--1", "50". Nil when it doesn't parse.
        static func parseRange(_ text: String) -> ClosedRange<Double>? {
            let text = text.trimmingCharacters(in: .whitespaces)
            guard let match = text.wholeMatch(of: rangePattern) else {
                return Double(text).map { $0...$0 }
            }
            guard let low = Double(match.output.1), let high = Double(match.output.2), low <= high else { return nil }
            return low...high
        }

        // A number, a dash, a number; either may be negative.
        nonisolated(unsafe) private static let rangePattern = /(-?[0-9.]+)-(-?[0-9.]+)/

        /// "*0.05", "*.1", "6", "-2".
        static func parsePoints(_ text: String) -> Points? {
            let text = text.trimmingCharacters(in: .whitespaces)
            if text.hasPrefix("*") {
                return Double(text.dropFirst()).map(Points.perUnit)
            }
            return Double(text).map(Points.flat)
        }
    }

    /// The rules for a set of positions: "QB|RB|WR|PK" in MFL's export.
    public struct Group: Sendable, Equatable {
        public var positions: Set<String>
        public var rules: [Rule]

        public init(positions: Set<String>, rules: [Rule]) {
            self.positions = positions
            self.rules = rules
        }
    }

    /// Rule groups in MFL's order. A position takes the rules of every group that lists it.
    public var groups: [Group]

    public init(groups: [Group]) {
        self.groups = groups
    }

    /// Every rule that applies to a position ("TE", "Def").
    public func rules(for position: String) -> [Rule] {
        groups.filter { $0.positions.contains(position) }.flatMap(\.rules)
    }

    // MARK: Decoding

    private struct Wire: Decodable {
        struct Text: Decodable { let t: String; enum CodingKeys: String, CodingKey { case t = "$t" } }
        struct Group: Decodable {
            let positions: String
            let rule: OneOrMany<WireRule>
        }
        struct WireRule: Decodable {
            let event: Text
            let range: Text?
            let points: Text
        }
        struct Rules: Decodable { let positionRules: OneOrMany<Group> }
        let rules: Rules
    }

    /// Decodes the `rules` export. Rules that don't parse are skipped rather than failing the lot.
    public init(json data: Data) throws {
        let wire = try JSONDecoder().decode(Wire.self, from: data)
        groups = wire.rules.positionRules.values.map { group in
            let positions = Set(group.positions.split(separator: "|").map {
                $0.trimmingCharacters(in: .whitespaces)
            })
            let rules = group.rule.values.compactMap { rule -> Rule? in
                guard let points = Rule.parsePoints(rule.points.t),
                      let range = Rule.parseRange(rule.range?.t ?? "-99999-99999") else { return nil }
                return Rule(event: rule.event.t.trimmingCharacters(in: .whitespaces), range: range, points: points)
            }
            return Group(positions: positions, rules: rules)
        }
    }

    // MARK: Valuing one play's stats

    /// Stats measured once per occurrence, as a length: "FG" is a made field goal's distance,
    /// "RS" a rushing TD's. MFL evaluates these rules for each occurrence, so a play's value is
    /// just whichever rules its length falls in.
    public static let lengthEvents: Set<String> = [
        "FG", "MG", "PS", "RS", "RC", "IR", "DR", "FR", "FT", "IT", "KO", "PR", "BF", "MF", "BP", "TT", "DD",
    ]

    /// Fantasy points for one play's stats for a player at `position`.
    ///
    /// Only stats that belong to a single play count:
    /// - Length stats (`lengthEvents`) score each rule whose range holds the length: flat
    ///   points, or per yard of it.
    /// - Count stats (yards, catches, TDs, sacks…) score per-unit rules whose range starts at 1
    ///   or below, as stat × rate. A per-unit rule starting higher ("PY 300-999") only applies
    ///   once a game total gets there, so it can't be pinned on one play.
    /// - Flat points on a count stat are tiers or bonuses ("TPA 0-1 10", "PY 300-999 3"),
    ///   which depend on the game total; skipped.
    ///
    /// Rounded to hundredths, so 0.05 × 31 + 4 is exactly 5.55.
    public func points(for stats: [String: Double], position: String) -> Double {
        var total = 0.0
        for rule in rules(for: position) {
            guard let value = stats[rule.event] else { continue }
            if Self.lengthEvents.contains(rule.event) {
                guard rule.range.contains(value) else { continue }
                switch rule.points {
                case let .flat(points): total += points
                case let .perUnit(rate): total += value * rate
                }
            } else if case let .perUnit(rate) = rule.points, rule.range.lowerBound <= 1 {
                total += value * rate
            }
        }
        return (total * 100).rounded() / 100
    }
}
