import Foundation

/// A commentator: a voice locale, a pace and pitch, and a way of calling plays. The voice
/// itself is chosen at speak time from what's installed (`Persona.pickVoice`), because
/// voice identifiers change when the user downloads a better version.
public struct Persona: Sendable, Identifiable, Equatable {
    public var id: String
    public var name: String
    /// Short region code shown on the card: "US", "UK", "AU", "IE".
    public var region: String
    public var blurb: String
    /// BCP 47 language code of the voices to look for, like "en-GB".
    public var locale: String
    /// Voice names to prefer, best first, when several of the same quality are installed.
    public var preferredNames: [String]
    /// AVSpeechUtterance rate (0–1, where 0.5 is normal speed) and pitch multiplier (0.5–2).
    public var rate: Float
    public var pitch: Float
    public var style: AnnouncementStyle

    public init(id: String, name: String, region: String, blurb: String, locale: String,
                preferredNames: [String], rate: Float, pitch: Float, style: AnnouncementStyle) {
        self.id = id
        self.name = name
        self.region = region
        self.blurb = blurb
        self.locale = locale
        self.preferredNames = preferredNames
        self.rate = rate
        self.pitch = pitch
        self.style = style
    }

    public static let all: [Persona] = [
        Persona(id: "booth", name: "Booth Veteran", region: "US", blurb: "Steady, authoritative play-by-play",
                locale: "en-US", preferredNames: ["Evan", "Nathan", "Tom", "Alex", "Aaron"],
                rate: 0.50, pitch: 1.0, style: .standard),
        Persona(id: "spark", name: "Sideline Spark", region: "US", blurb: "Fast and breathless, every call a highlight",
                locale: "en-US", preferredNames: ["Ava", "Allison", "Joelle", "Noelle", "Samantha"],
                rate: 0.56, pitch: 1.1, style: .hype),
        Persona(id: "prof", name: "Press Box Prof", region: "US", blurb: "Calm analyst, measured and thoughtful",
                locale: "en-US", preferredNames: ["Zoe", "Susan", "Nathan", "Samantha"],
                rate: 0.46, pitch: 0.9, style: .measured),
        Persona(id: "fleet", name: "Fleet Street", region: "UK", blurb: "Dry, precise London commentary",
                locale: "en-GB", preferredNames: ["Daniel", "Arthur", "Oliver", "Serena", "Kate", "Jamie"],
                rate: 0.50, pitch: 1.0, style: .measured),
        Persona(id: "cross", name: "Southern Cross", region: "AU", blurb: "Upbeat, big-energy sideline call",
                locale: "en-AU", preferredNames: ["Lee", "Matilda", "Karen", "Gordon"],
                rate: 0.54, pitch: 1.05, style: .hype),
        Persona(id: "late", name: "Late Show", region: "IE", blurb: "Warm and relaxed, tells the story",
                locale: "en-IE", preferredNames: ["Moira"],
                rate: 0.47, pitch: 0.95, style: .standard),
    ]

    public static func named(_ id: String?) -> Persona? {
        all.first { $0.id == id }
    }

    // MARK: Sample call

    /// What the play button on a commentator's card says, in that commentator's style.
    public var sampleText: String { Announcement.text(for: Self.sampleEvent, style: style) }

    /// A defensive touchdown late in a close game.
    public static let sampleEvent: GameEvent = {
        let game = GameState(
            id: "SAMPLE",
            away: .init(espnID: "25", team: NFLTeam(mfl: "SFO"), location: "San Francisco", nickname: "49ers", score: 21),
            home: .init(espnID: "26", team: NFLTeam(mfl: "SEA"), location: "Seattle", nickname: "Seahawks", score: 31),
            phase: .live, period: 4, clock: "8:31", possessionESPNID: "25", inRedZone: false)
        let play = Play(id: "1", sequence: 1, kind: .touchdown,
                        text: "Kendrick Monroe 38 Yd Interception Return (Jason Kerr Kick)",
                        awayScore: 21, homeScore: 31, offenseTeamID: "25")
        return GameEvent(kind: .touchdown, game: game, team: game.home, play: play,
                         awayScore: 21, homeScore: 31, observedAt: Date(timeIntervalSince1970: 0))
    }()
}

// MARK: Choosing a voice

/// AVSpeechSynthesisVoiceQuality, without importing AVFoundation into Core.
public enum VoiceQuality: Int, Sendable, Comparable {
    case standard = 1, enhanced, premium

    public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }

    public var label: String {
        switch self {
        case .standard: "Standard"
        case .enhanced: "Enhanced"
        case .premium: "Premium"
        }
    }
}

/// An installed system voice, as far as choosing one is concerned.
public struct VoiceCandidate: Sendable, Equatable {
    public var identifier: String
    public var name: String
    /// "en-US"
    public var language: String
    public var quality: VoiceQuality

    public init(identifier: String, name: String, language: String, quality: VoiceQuality) {
        self.identifier = identifier
        self.name = name
        self.language = language
        self.quality = quality
    }

    /// The old MacinTalk novelty voices (Bubbles, Zarvox, Bad News…). Never a commentator.
    var isNovelty: Bool {
        identifier.hasPrefix("com.apple.speech.synthesis.voice.") && !identifier.hasSuffix(".Alex")
    }

    /// Eloquence voices (Eddy, Flo, Reed…) are robotic; use them only when nothing else fits.
    var isEloquence: Bool { identifier.hasPrefix("com.apple.eloquence.") }
}

extension Persona {
    /// The best installed voice for a locale: Premium over Enhanced over Standard, with
    /// `preferredNames` breaking ties. Falls back to any voice of the same language
    /// ("en-GB" → other "en" voices), then to American English.
    public static func pickVoice(candidates: [VoiceCandidate], locale: String,
                                 preferredNames: [String]) -> VoiceCandidate? {
        let usable = candidates.filter { !$0.isNovelty }
        let wanted = normalized(locale)
        let prefix = wanted.split(separator: "-").first.map(String.init) ?? wanted
        let tiers: [(VoiceCandidate) -> Bool] = [
            { normalized($0.language) == wanted },
            { (normalized($0.language).split(separator: "-").first.map(String.init) ?? "") == prefix },
            { normalized($0.language) == "en-us" },
        ]
        for tier in tiers {
            let matches = usable.filter(tier)
            if let best = matches.min(by: { rank($0, preferredNames) < rank($1, preferredNames) }) {
                return best
            }
        }
        return nil
    }

    private static func normalized(_ language: String) -> String {
        language.replacingOccurrences(of: "_", with: "-").lowercased()
    }

    /// Lower is better.
    private static func rank(_ voice: VoiceCandidate, _ preferredNames: [String])
        -> (Int, Int, Int, String, String) {
        // "Ava (Premium)" counts as "Ava".
        let preferred = preferredNames.firstIndex { voice.name == $0 || voice.name.hasPrefix($0 + " ") }
        return (-voice.quality.rawValue, preferred ?? Int.max, voice.isEloquence ? 1 : 0, voice.name, voice.identifier)
    }
}
