import AVFoundation
import Observation

/// Speaks announcements one after another using the system voices, and publishes what it's
/// saying now and how much is waiting, for the now-speaking strip.
@MainActor
@Observable
final class Speaker {
    @ObservationIgnored private let synthesizer = AVSpeechSynthesizer()
    @ObservationIgnored private var delegate: SpeechDelegate?

    /// Utterances handed to the synthesizer and not yet finished, oldest first.
    @ObservationIgnored private var pending: [AVSpeechUtterance] = []

    /// The announcement being spoken (or about to be), if any.
    private(set) var current: String?
    /// Announcements waiting behind `current`.
    private(set) var queued = 0

    var voiceIdentifier: String? = UserDefaults.standard.string(forKey: "voice") {
        didSet { UserDefaults.standard.set(voiceIdentifier, forKey: "voice") }
    }

    init() {
        let delegate = SpeechDelegate(speaker: self)
        self.delegate = delegate
        synthesizer.delegate = delegate
    }

    static var englishVoices: [AVSpeechSynthesisVoice] {
        AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language.hasPrefix("en") }
            .sorted { ($0.quality.rawValue, $0.name) > ($1.quality.rawValue, $1.name) }
    }

    func say(_ text: String) {
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = voiceIdentifier.flatMap(AVSpeechSynthesisVoice.init(identifier:))
            ?? AVSpeechSynthesisVoice(language: "en-US")
        pending.append(utterance)
        publish()
        synthesizer.speak(utterance) // queued behind anything already speaking
    }

    /// Stops the current announcement and drops everything queued behind it.
    func stop() {
        synthesizer.stopSpeaking(at: .immediate)
        // didCancel arrives later for each dropped utterance; clear now so the strip goes at once.
        pending.removeAll()
        publish()
    }

    /// Demo mode is always muted, so nothing would ever show in the strip; screenshots
    /// seed it directly.
    func showForDemo(current: String, queued: Int) {
        self.current = current
        self.queued = queued
    }

    // MARK: Delegate callbacks

    fileprivate func started(_ utterance: AVSpeechUtterance) {
        // Anything ahead of it is done, even if its callback hasn't arrived yet.
        guard let index = pending.firstIndex(where: { $0 === utterance }) else { return }
        pending.removeFirst(index)
        publish()
    }

    fileprivate func ended(_ utterance: AVSpeechUtterance) {
        pending.removeAll { $0 === utterance }
        publish()
    }

    private func publish() {
        current = pending.first?.speechString
        queued = max(0, pending.count - 1)
    }
}

/// AVSpeechSynthesizer calls its delegate off the main actor; hop back before touching Speaker.
private final class SpeechDelegate: NSObject, AVSpeechSynthesizerDelegate, @unchecked Sendable {
    // Set once in init, then only read.
    private weak var speaker: Speaker?

    init(speaker: Speaker) {
        self.speaker = speaker
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didStart utterance: AVSpeechUtterance) {
        nonisolated(unsafe) let utterance = utterance // only compared by identity on the main actor
        Task { @MainActor in self.speaker?.started(utterance) }
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        nonisolated(unsafe) let utterance = utterance // only compared by identity on the main actor
        Task { @MainActor in self.speaker?.ended(utterance) }
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        nonisolated(unsafe) let utterance = utterance // only compared by identity on the main actor
        Task { @MainActor in self.speaker?.ended(utterance) }
    }
}
