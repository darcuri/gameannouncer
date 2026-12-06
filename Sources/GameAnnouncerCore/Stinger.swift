import Foundation

/// The short sound played before a spoken call.
public enum StingerSound: String, Sendable, CaseIterable, Identifiable {
    case off, whistle, horn, chime

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .off: "Off"
        case .whistle: "Whistle"
        case .horn: "Horn"
        case .chime: "Chime"
        }
    }
}

/// Which calls get a stinger.
public enum StingerPolicy: String, Sendable, CaseIterable, Identifiable {
    /// Touchdowns, safeties and takeaways: the plays that get a banner.
    case bigPlays
    case everyCall

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .bigPlays: "Big plays only"
        case .everyCall: "Before every call"
        }
    }

    /// Whether a call of this kind is announced with the sound first.
    public static func shouldPlay(sound: StingerSound, policy: StingerPolicy, kind: GameEvent.Kind) -> Bool {
        guard sound != .off else { return false }
        switch policy {
        case .everyCall: return true
        case .bigPlays: return Announcement.bannerLabel(for: kind) != nil
        }
    }

    /// The same for a whole event: one worth more than the big-play threshold to someone in
    /// my matchup is a big play, whatever its kind.
    public static func shouldPlay(sound: StingerSound, policy: StingerPolicy, event: GameEvent) -> Bool {
        shouldPlay(sound: sound, policy: policy, kind: event.kind) || (sound != .off && event.isBig)
    }
}

// MARK: Synthesized sounds

extension StingerSound {
    public static let sampleRate = 44_100

    /// How long the sound lasts. The speaker waits this long (plus a breath) before speaking.
    public var duration: TimeInterval {
        switch self {
        case .off: 0
        case .whistle: 0.6
        case .horn: 0.8
        case .chime: 0.9
        }
    }

    /// Mono samples in -1...1, made from plain tones so nothing third-party is bundled:
    /// a pea whistle (a ~2.9 kHz tone with a fast tremolo), an air horn (two detuned,
    /// harmonic-rich notes) and a two-note chime with a bell-like decay.
    public var samples: [Float] {
        let rate = Double(Self.sampleRate)
        let count = Int(duration * rate)
        guard count > 0 else { return [] }
        var out = [Float](repeating: 0, count: count)
        for i in 0..<count {
            let t = Double(i) / rate
            let p = t / duration
            // Short fades on both ends so nothing clicks.
            let edge = min(1, t / 0.01, (duration - t) / 0.03)
            let value: Double
            switch self {
            case .off:
                value = 0
            case .whistle:
                let tremolo = 0.65 + 0.35 * sin(2 * .pi * 32 * t)
                let glide = 2800 + 250 * sin(.pi * p)
                value = 0.7 * sin(2 * .pi * glide * t) * tremolo * (1 - 0.3 * p)
            case .horn:
                func note(_ f: Double) -> Double {
                    (sin(2 * .pi * f * t) + 0.5 * sin(2 * .pi * 2 * f * t) + 0.33 * sin(2 * .pi * 3 * f * t)
                        + 0.25 * sin(2 * .pi * 4 * f * t)) / 2.1
                }
                value = 0.7 * (note(233) + note(311) * 0.8 + note(235.5) * 0.5) / 2.3 * min(1, p * 25)
            case .chime:
                func bell(_ f: Double, at start: Double) -> Double {
                    let s = t - start
                    guard s >= 0 else { return 0 }
                    return (sin(2 * .pi * f * s) + 0.3 * sin(2 * .pi * 2.76 * f * s)) * exp(-5 * s)
                }
                value = 0.6 * (bell(1318.5, at: 0) + bell(1760, at: 0.18)) / 1.3
            }
            out[i] = Float(max(-1, min(1, value * edge)))
        }
        return out
    }

    /// The sound as a 16-bit mono WAV file, ready for an audio player.
    public var wavData: Data {
        let pcm = samples.map { Int16(($0 * 32_000).rounded()) }
        var data = Data()
        func put32(_ v: UInt32) { withUnsafeBytes(of: v.littleEndian) { data.append(contentsOf: $0) } }
        func put16(_ v: UInt16) { withUnsafeBytes(of: v.littleEndian) { data.append(contentsOf: $0) } }
        data.append(contentsOf: Array("RIFF".utf8)); put32(UInt32(36 + pcm.count * 2))
        data.append(contentsOf: Array("WAVEfmt ".utf8)); put32(16); put16(1); put16(1)
        put32(UInt32(Self.sampleRate)); put32(UInt32(Self.sampleRate * 2)); put16(2); put16(16)
        data.append(contentsOf: Array("data".utf8)); put32(UInt32(pcm.count * 2))
        for sample in pcm { put16(UInt16(bitPattern: sample)) }
        return data
    }
}
