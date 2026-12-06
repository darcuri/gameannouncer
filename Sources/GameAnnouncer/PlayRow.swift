import GameAnnouncerCore
import SwiftUI

/// One logged play. `.full` is a row of the Touchdowns & Plays list; `.compact` is a card in
/// the Live Calls column, with a button to hear it again.
struct PlayRow: View {
    enum Style { case full, compact }

    @Environment(LiveSession.self) private var session
    let entry: LogEntry
    var style = Style.full
    /// Just arrived: the compact card is tinted for a few seconds.
    var highlighted = false

    var body: some View {
        switch style {
        case .full: full
        case .compact: compact
        }
    }

    private var time: String { entry.time.formatted(date: .omitted, time: .shortened) }

    private var full: some View {
        HStack(alignment: .center, spacing: 12) {
            PlayMonograms(event: entry.event)
                .frame(width: 68, alignment: .center)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    KindBadge(kind: entry.event.kind, points: entry.event.impacts.first?.points)
                    Text(time)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                    if entry.involvesMine {
                        InvolvementTag(text: "MINE", color: .accentColor)
                    } else if entry.involvesOpponent {
                        InvolvementTag(text: "OPP", color: .orange)
                    }
                }
                Text(entry.text)
                    .fontWeight(entry.involvesMine ? .semibold : .regular)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            Button { session.replay(entry) } label: {
                Image(systemName: entry.spoken ? "speaker.wave.2.fill" : "speaker.wave.2")
                    .foregroundStyle(entry.spoken ? Color.accentColor : Color.secondary)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(entry.spoken ? "Announced. Replay this call" : "Replay this call")
            .accessibilityLabel("Replay this call")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .themedCard(cornerRadius: 10, fill: Color(nsColor: .controlBackgroundColor))
        .overlay(RoundedRectangle(cornerRadius: 10)
            .strokeBorder(entry.involvesMine ? Color.accentColor.opacity(0.6) : Color(nsColor: .separatorColor)))
        .accessibilityElement(children: .combine)
        .accessibilityAction(named: "Replay") { session.replay(entry) }
    }

    private var compact: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                PlayMonograms(event: entry.event, size: .small)
                Text(time)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                Label(entry.event.kind.shortLabel, systemImage: entry.event.kind.symbolName)
                    .labelStyle(.titleAndIcon)
                    .fontWeight(.bold)
                    .foregroundStyle(entry.event.kind.tint)
                if let points = entry.event.impacts.first?.points {
                    Text("\(Announcement.points(points)) PTS")
                        .fontWeight(.bold)
                        .foregroundStyle(GameEvent.Kind.bigPlay.tint)
                        .fixedSize()
                }
                if entry.involvesMine {
                    Text("MINE").fontWeight(.bold).foregroundStyle(Color.accentColor)
                } else if entry.involvesOpponent {
                    Text("OPP").fontWeight(.bold).foregroundStyle(.orange)
                }
                Spacer(minLength: 0)
                Button { session.replay(entry) } label: {
                    Image(systemName: "speaker.wave.2")
                        .foregroundStyle(Color.accentColor)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Replay this call")
                .accessibilityLabel("Replay this call")
            }
            .font(.caption)
            .lineLimit(1)
            Text(entry.text)
                .font(.callout)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .themedCard(cornerRadius: 8, fill: highlighted ? Color.green.opacity(0.12) : Color(nsColor: .controlBackgroundColor))
        .overlay(RoundedRectangle(cornerRadius: 8)
            .strokeBorder(highlighted ? Color.green.opacity(0.7) : Color(nsColor: .separatorColor)))
        .accessibilityElement(children: .combine)
        .accessibilityAction(named: "Replay") { session.replay(entry) }
    }
}

/// "TD", "INT", "RZ" in a filled capsule tinted by the kind. A play that was big for someone
/// in my matchup adds its points: "BIG · 5.5 PTS", or "TD" then "8.7 PTS".
struct KindBadge: View {
    let kind: GameEvent.Kind
    var points: Double?

    var body: some View {
        HStack(spacing: 4) {
            if kind == .bigPlay, let points {
                capsule("BIG · \(Announcement.points(points)) PTS", kind.tint)
            } else {
                capsule(kind.badgeLabel, kind.tint)
                if let points {
                    capsule("\(Announcement.points(points)) PTS", GameEvent.Kind.bigPlay.tint)
                }
            }
        }
    }

    private func capsule(_ text: String, _ tint: Color) -> some View {
        Text(text)
            .font(.caption2.weight(.heavy))
            .foregroundStyle(tint)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(tint.opacity(0.16), in: Capsule())
            .fixedSize()
    }
}

extension GameEvent.Kind {
    var symbolName: String {
        switch SpokenCategory(self) {
        case .scoring, .fieldGoals: "flag.checkered"
        case .bigPlays: "flame.fill"
        case .turnovers: "arrow.triangle.2.circlepath"
        case .sacks: "figure.american.football"
        case .redZone: "exclamationmark.circle"
        case .gameStatus: "clock"
        }
    }

    var tint: Color {
        switch SpokenCategory(self) {
        case .scoring, .fieldGoals: .green
        case .bigPlays: .pink
        case .turnovers: .orange
        case .sacks: .purple
        case .redZone: .red
        case .gameStatus: .secondary
        }
    }

    /// "TD", "RED ZONE": the kind tag on Live Calls cards.
    var shortLabel: String {
        switch self {
        case .touchdown: "TD"
        case .fieldGoal: "FG"
        case .safety: "SAFETY"
        case .otherScore: "SCORE"
        case .tryFailed: "TRY FAILED"
        case .twoPointGood: "2-PT"
        case .sack: "SACK"
        case .interception: "INT"
        case .fumbleLost: "FUMBLE"
        case .redZone: "RED ZONE"
        case .kickoff: "KICKOFF"
        case .halftime: "HALFTIME"
        case .final: "FINAL"
        case .scoreCorrection: "CORRECTION"
        case .bigPlay: "BIG PLAY"
        }
    }
}
