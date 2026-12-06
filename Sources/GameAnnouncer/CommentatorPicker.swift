import AVFoundation
import GameAnnouncerCore
import SwiftUI

/// Settings section for who calls the plays: a card per commentator, plus fine-tuning
/// (speed, pitch, a specific system voice) on top of the chosen one.
struct CommentatorPicker: View {
    @Environment(LiveSession.self) private var session
    @State private var showFineTune = false

    private let columns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]

    var body: some View {
        let speaker = session.speaker
        let voices = AVSpeechSynthesisVoice.speechVoices()
        Section {
            VStack(alignment: .leading, spacing: 10) {
                Text("Each commentator is a voice, a pace and a way of calling plays. Click one to use it, or its play button to hear a sample call.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if speaker.persona == nil {
                    Text("You're using a custom voice. Choose a commentator to replace it.")
                        .font(.callout)
                }
                LazyVGrid(columns: columns, spacing: 10) {
                    ForEach(Persona.all) { persona in
                        CommentatorCard(persona: persona,
                                        quality: Speaker.bestVoice(for: persona, among: voices).map(Self.quality),
                                        selected: persona.id == speaker.personaID)
                    }
                }
                if let persona = speaker.persona, let voice = speaker.resolvedVoice(), Self.quality(voice) == .standard {
                    Label("\(persona.name) sounds best with a Premium or Enhanced voice. Download one in System Settings › Accessibility › Spoken Content.",
                          systemImage: "arrow.down.circle")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.vertical, 4)

            DisclosureGroup("Fine-tune", isExpanded: $showFineTune) {
                FineTuneControls(voices: voices)
            }
        } header: {
            Text("Commentator")
        }
    }

    static func quality(_ voice: AVSpeechSynthesisVoice) -> VoiceQuality {
        VoiceQuality(rawValue: voice.quality.rawValue) ?? .standard
    }
}

/// One commentator: region, name, how good the installed voice is, a blurb and a play button.
private struct CommentatorCard: View {
    @Environment(LiveSession.self) private var session
    let persona: Persona
    let quality: VoiceQuality?
    let selected: Bool

    var body: some View {
        HStack(spacing: 12) {
            Button { session.speaker.choose(persona) } label: {
                HStack(spacing: 12) {
                    Text(persona.region)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(.quaternary))
                        .overlay(Circle().strokeBorder(.separator))
                    VStack(alignment: .leading, spacing: 2) {
                        // Name and badge on one line when they fit, else stacked.
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: 6) {
                                Text(persona.name).font(.headline).fixedSize()
                                if let quality { QualityBadge(quality: quality) }
                            }
                            VStack(alignment: .leading, spacing: 2) {
                                Text(persona.name).font(.headline).lineLimit(1)
                                if let quality { QualityBadge(quality: quality) }
                            }
                        }
                        Text(persona.blurb)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Use \(persona.name), \(persona.blurb)")
            .accessibilityAddTraits(selected ? .isSelected : [])

            Button { session.speaker.sample(persona) } label: {
                Image(systemName: "play.fill")
                    .font(.caption)
                    .foregroundStyle(.white)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(Color.accentColor))
            }
            .buttonStyle(.plain)
            .help("Hear \(persona.name)")
            .accessibilityLabel("Hear \(persona.name)")
        }
        .padding(10)
        .frame(maxHeight: .infinity)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color(nsColor: .controlBackgroundColor)))
        .overlay(RoundedRectangle(cornerRadius: 10)
            .strokeBorder(selected ? Color.accentColor : Color(nsColor: .separatorColor), lineWidth: selected ? 2 : 1))
    }
}

private struct QualityBadge: View {
    let quality: VoiceQuality

    private var color: Color {
        switch quality {
        case .premium: .green
        case .enhanced: .blue
        case .standard: .orange
        }
    }

    var body: some View {
        Text(quality.label)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 5)
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(color))
            .fixedSize()
            .help("Best installed voice: \(quality.label)")
    }
}

/// Speed, pitch and a specific system voice, on top of the chosen commentator.
private struct FineTuneControls: View {
    @Environment(LiveSession.self) private var session
    let voices: [AVSpeechSynthesisVoice]

    var body: some View {
        let speaker = session.speaker
        VStack(alignment: .leading, spacing: 8) {
            LabeledContent("Speed") {
                HStack {
                    Slider(value: Binding(get: { speaker.rate }, set: { speaker.rateOverride = $0 }), in: 0.3...0.7)
                    Text(String(format: "%.2f×", speaker.rate / AVSpeechUtteranceDefaultSpeechRate))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .frame(width: 44, alignment: .trailing)
                }
            }
            LabeledContent("Pitch") {
                HStack {
                    Slider(value: Binding(get: { speaker.pitch }, set: { speaker.pitchOverride = $0 }), in: 0.5...2.0)
                    Text(String(format: "%.2f", speaker.pitch))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .frame(width: 44, alignment: .trailing)
                }
            }
            Picker("Voice", selection: Binding(get: { speaker.voiceIdentifier ?? "" },
                                               set: { speaker.voiceIdentifier = $0.isEmpty ? nil : $0 })) {
                if let persona = speaker.persona {
                    let pick = Speaker.bestVoice(for: persona, among: voices)
                    Text("\(persona.name)'s pick\(pick.map { " (\($0.name))" } ?? "")").tag("")
                } else {
                    Text("System default").tag("")
                }
                ForEach(Speaker.englishVoices, id: \.identifier) { v in
                    Text("\(v.name) (\(v.language))").tag(v.identifier)
                }
            }
            HStack {
                Button("Test") {
                    if let persona = speaker.persona {
                        speaker.sample(persona)
                    } else {
                        speaker.stop()
                        speaker.say(Persona.all[0].sampleText)
                    }
                }
                Spacer()
                Button("Reset to Commentator") { speaker.resetFineTuning() }
                    .disabled(speaker.persona == nil || !speaker.isFineTuned)
            }
        }
        .padding(.top, 6)
    }
}
