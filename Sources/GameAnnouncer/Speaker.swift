import AVFoundation
import GameAnnouncerCore
import Observation

/// Speaks announcements one after another using the system voices, and publishes what it's
/// saying now and how much is waiting, for the now-speaking strip. How it sounds comes from
/// the chosen commentator (`Persona`), with optional fine-tuning on top.
@MainActor
@Observable
final class Speaker {
    @ObservationIgnored private let synthesizer = AVSpeechSynthesizer()
    @ObservationIgnored private var delegate: SpeechDelegate?

    /// Utterances handed to the synthesizer and not yet finished, oldest first.
    @ObservationIgnored private var pending: [AVSpeechUtterance] = []

    /// The sound to play as each utterance starts, keyed by utterance. The utterance's
    /// `preUtteranceDelay` leaves room for it, so it finishes before the words begin.
    @ObservationIgnored private var stingers: [ObjectIdentifier: StingerSound] = [:]
    @ObservationIgnored private var stingerPlayer: AVAudioPlayer?

    /// The announcement being spoken (or about to be), if any.
    private(set) var current: String?
    /// Announcements waiting behind `current`.
    private(set) var queued = 0

    // MARK: Commentator and fine-tuning (persisted, except in demo mode)

    /// The chosen commentator's ID, or nil for a custom voice: settings from before
    /// commentators existed that picked a system voice keep it.
    private(set) var personaID: String? {
        didSet { Self.save(personaID, "persona") }
    }
    /// A specific system voice instead of the commentator's pick.
    var voiceIdentifier: String? {
        didSet { Self.save(voiceIdentifier, "voice") }
    }
    /// Speed and pitch instead of the commentator's.
    var rateOverride: Float? {
        didSet { Self.save(rateOverride, "speechRate") }
    }
    var pitchOverride: Float? {
        didSet { Self.save(pitchOverride, "speechPitch") }
    }

    var persona: Persona? { Persona.named(personaID) }
    var rate: Float { rateOverride ?? persona?.rate ?? AVSpeechUtteranceDefaultSpeechRate }
    var pitch: Float { pitchOverride ?? persona?.pitch ?? 1 }
    var style: AnnouncementStyle { persona?.style ?? .standard }
    var isFineTuned: Bool { voiceIdentifier != nil || rateOverride != nil || pitchOverride != nil }

    init() {
        let defaults = UserDefaults.standard
        let savedVoice = defaults.string(forKey: "voice")
        voiceIdentifier = savedVoice
        rateOverride = (defaults.object(forKey: "speechRate") as? NSNumber)?.floatValue
        pitchOverride = (defaults.object(forKey: "speechPitch") as? NSNumber)?.floatValue
        if let saved = Persona.named(defaults.string(forKey: "persona")) {
            personaID = saved.id
        } else if savedVoice == nil {
            personaID = Persona.all[0].id
            Self.save(personaID, "persona") // so a voice chosen later reads as fine-tuning, not custom
        }
        let delegate = SpeechDelegate(speaker: self)
        self.delegate = delegate
        synthesizer.delegate = delegate
    }

    private static func save(_ value: Any?, _ key: String) {
        guard !LiveSession.isDemo else { return }
        UserDefaults.standard.set(value, forKey: key)
    }

    /// Switches commentator and drops any fine-tuning.
    func choose(_ persona: Persona) {
        personaID = persona.id
        resetFineTuning()
    }

    func resetFineTuning() {
        voiceIdentifier = nil
        rateOverride = nil
        pitchOverride = nil
    }

    /// Stops whatever is playing and calls a sample play the way `persona` would.
    func sample(_ persona: Persona) {
        stop()
        let fineTuned = persona.id == personaID
        speak(persona.sampleText, voice: fineTuned ? resolvedVoice() : Self.bestVoice(for: persona),
              rate: fineTuned ? rate : persona.rate, pitch: fineTuned ? pitch : persona.pitch)
    }

    // MARK: Voices

    /// The voice announcements use now.
    func resolvedVoice() -> AVSpeechSynthesisVoice? {
        if let voiceIdentifier, let voice = AVSpeechSynthesisVoice(identifier: voiceIdentifier) { return voice }
        if let persona { return Self.bestVoice(for: persona) }
        return AVSpeechSynthesisVoice(language: "en-US")
    }

    /// The best installed voice for a commentator. Looked up each time, so a voice the user
    /// downloads is used straight away.
    static func bestVoice(for persona: Persona,
                          among voices: [AVSpeechSynthesisVoice] = AVSpeechSynthesisVoice.speechVoices())
        -> AVSpeechSynthesisVoice? {
        let candidates = voices.map {
            VoiceCandidate(identifier: $0.identifier, name: $0.name, language: $0.language,
                           quality: VoiceQuality(rawValue: $0.quality.rawValue) ?? .standard)
        }
        guard let pick = Persona.pickVoice(candidates: candidates, locale: persona.locale,
                                           preferredNames: persona.preferredNames)
        else { return AVSpeechSynthesisVoice(language: persona.locale) }
        return voices.first { $0.identifier == pick.identifier }
    }

    static var englishVoices: [AVSpeechSynthesisVoice] {
        AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language.hasPrefix("en") }
            .sorted { ($0.quality.rawValue, $0.name) > ($1.quality.rawValue, $1.name) }
    }

    /// Queues a call. With a `stinger`, the sound plays when this call's turn comes and the
    /// words wait for it: AVSpeechSynthesizer reports `didStart` at the beginning of
    /// `preUtteranceDelay`, not when the voice begins, so the delay is the sound's length.
    func say(_ text: String, stinger: StingerSound? = nil) {
        speak(text, voice: resolvedVoice(), rate: rate, pitch: pitch, stinger: stinger)
    }

    /// Plays a stinger on its own, for the preview button in Settings.
    func preview(_ sound: StingerSound) {
        play(sound)
    }

    private func play(_ sound: StingerSound) {
        stingerPlayer?.stop()
        guard sound != .off, let player = try? AVAudioPlayer(data: sound.wavData) else { return }
        stingerPlayer = player
        player.play()
    }

    private func speak(_ text: String, voice: AVSpeechSynthesisVoice?, rate: Float, pitch: Float,
                       stinger: StingerSound? = nil) {
        let utterance = AVSpeechUtterance(string: text)
        if let stinger, stinger != .off {
            utterance.preUtteranceDelay = stinger.duration + 0.15
            stingers[ObjectIdentifier(utterance)] = stinger
        }
        utterance.voice = voice ?? AVSpeechSynthesisVoice(language: "en-US")
        utterance.rate = rate
        utterance.pitchMultiplier = pitch
        pending.append(utterance)
        publish()
        synthesizer.speak(utterance) // queued behind anything already speaking
    }

    /// Stops the current announcement and drops everything queued behind it.
    func stop() {
        synthesizer.stopSpeaking(at: .immediate)
        // didCancel arrives later for each dropped utterance; clear now so the strip goes at once.
        pending.removeAll()
        stingers.removeAll()
        stingerPlayer?.stop()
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
        if let sound = stingers.removeValue(forKey: ObjectIdentifier(utterance)) { play(sound) }
    }

    fileprivate func ended(_ utterance: AVSpeechUtterance) {
        stingers.removeValue(forKey: ObjectIdentifier(utterance))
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
