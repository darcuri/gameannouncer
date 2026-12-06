import GameAnnouncerCore
import SwiftUI

/// A band under the toolbar while an announcement is being spoken: what's being said, how
/// many are waiting, and a Stop button that also clears the queue.
struct NowSpeakingStrip: View {
    @Environment(LiveSession.self) private var session

    var body: some View {
        let speaker = session.speaker
        HStack(spacing: 12) {
            Image(systemName: "waveform")
                .symbolEffect(.variableColor.iterative)
                .foregroundStyle(Self.accent)
                .font(.body.weight(.semibold))
                .accessibilityHidden(true)
            Text(speaker.current ?? "")
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityLabel("Now speaking: \(speaker.current ?? "")")
            if speaker.queued > 0 {
                Text("+\(speaker.queued) queued")
                    .foregroundStyle(Self.secondary)
                    .monospacedDigit()
            }
            Button("Stop") { speaker.stop() }
                .buttonStyle(StripButtonStyle())
                .help("Stop speaking and clear the queue")
                .accessibilityLabel("Stop announcements")
        }
        .font(.callout)
        .foregroundStyle(Self.text)
        .padding(.horizontal, 16)
        .padding(.vertical, 7)
        .background(Self.background)
        .accessibilityElement(children: .contain)
    }

    // An "on air" band that reads the same in light and dark mode.
    static let background = Color(red: 0.12, green: 0.23, blue: 0.17)
    static let accent = Color(red: 0.36, green: 0.83, blue: 0.54)
    static let text = Color(red: 0.91, green: 0.96, blue: 0.93)
    static let secondary = Color(red: 0.62, green: 0.79, blue: 0.68)

    private struct StripButtonStyle: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View {
            configuration.label
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 12)
                .padding(.vertical, 3)
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(NowSpeakingStrip.accent))
                .opacity(configuration.isPressed ? 0.6 : 1)
                .contentShape(Rectangle())
        }
    }
}

/// "TOUCHDOWN!" across the top of the window for a few seconds after a big play in scope.
struct BigPlayBannerView: View {
    @Environment(LiveSession.self) private var session
    let banner: BigPlayBanner

    private var tint: Color {
        switch banner.kind {
        case .interception, .fumbleLost: .orange
        case .bigPlay: .pink
        default: .green
        }
    }

    /// The tint, darkened in light mode so the label and close button stay readable.
    private var ink: Color {
        switch banner.kind {
        case .interception, .fumbleLost: Self.adaptive(light: Color(red: 0.6, green: 0.3, blue: 0), dark: .orange)
        case .bigPlay: Self.adaptive(light: Color(red: 0.7, green: 0.1, blue: 0.3), dark: .pink)
        default: Self.adaptive(light: Color(red: 0.12, green: 0.42, blue: 0.2), dark: .green)
        }
    }

    private static func adaptive(light: Color, dark: Color) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? NSColor(dark) : NSColor(light)
        })
    }

    var body: some View {
        HStack(spacing: 14) {
            Text(banner.label)
                .font(.caption.weight(.heavy))
                .tracking(0.8)
                .foregroundStyle(ink)
                .fixedSize()
            if banner.mine {
                InvolvementTag(text: "MINE", color: .accentColor)
            }
            if banner.opp {
                InvolvementTag(text: "OPP", color: .orange)
            }
            Text(banner.text)
                .font(.body.weight(.semibold))
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button { session.dismissBanner() } label: {
                Image(systemName: "xmark")
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(ink)
                    .frame(width: 24, height: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Dismiss")
            .accessibilityLabel("Dismiss")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(tint.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(tint.opacity(0.8), lineWidth: 1.5))
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityText)
        .accessibilityAction(named: "Dismiss") { session.dismissBanner() }
    }

    private var accessibilityText: String {
        let who = banner.mine ? ", your player" : banner.opp ? ", your opponent's player" : ""
        return "\(banner.label.capitalized)\(who): \(banner.text)"
    }
}

/// The small outlined MINE / OPP tag.
struct InvolvementTag: View {
    let text: String
    let color: Color

    var body: some View {
        Text(text)
            .font(.caption2.weight(.bold))
            .foregroundStyle(color)
            .padding(.horizontal, 5)
            .padding(.vertical, 1)
            .overlay(Capsule().strokeBorder(color))
            .fixedSize()
    }
}

