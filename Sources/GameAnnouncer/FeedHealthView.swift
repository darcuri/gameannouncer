import GameAnnouncerCore
import SwiftUI

extension FeedStatus {
    var color: Color {
        switch self {
        case .healthy: .green
        case .degraded: .orange
        case .down: .red
        }
    }
}

/// "Every 30s" and a dot plus a word for how the feeds are doing; click for details.
struct FeedHealthIndicator: View {
    @Environment(LiveSession.self) private var session
    @State private var showDetails = false

    private var cadence: String {
        let seconds = Int(session.refreshInterval.rounded())
        return seconds >= 120 ? "Every \(seconds / 60) min" : "Every \(seconds)s"
    }

    var body: some View {
        let status = session.feedHealth.overall
        HStack(spacing: 10) {
            Text(cadence)
                .foregroundStyle(.secondary)
                .help("How often the feeds are refreshed. It slows down between games.")
            Button { showDetails.toggle() } label: {
                HStack(spacing: 5) {
                    Circle().fill(status.color).frame(width: 8, height: 8)
                    Text(status.label)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Feed health")
            .accessibilityLabel("Feed health: \(status.label)")
            .popover(isPresented: $showDetails, arrowEdge: .top) {
                FeedHealthPopover(health: session.feedHealth)
            }
        }
    }
}

private struct FeedHealthPopover: View {
    let health: FeedHealth

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Feed health").font(.headline)
            ForEach(FeedSource.allCases) { source in
                SourceRow(source: source, entry: health.source(source),
                          scoresChanged: source == .mflLiveScoring ? health.mflScoresChanged : nil)
                if source != FeedSource.allCases.last { Divider() }
            }
        }
        .padding(16)
        .frame(width: 320)
    }
}

private struct SourceRow: View {
    let source: FeedSource
    let entry: FeedHealth.Source
    let scoresChanged: Date?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Circle().fill(entry.attempts == 0 ? Color.secondary : entry.status.color).frame(width: 8, height: 8)
                Text(source.label).font(.subheadline.weight(.semibold))
                Spacer()
                Text(entry.attempts == 0 ? "No data yet" : entry.status.label).foregroundStyle(.secondary)
            }
            LabeledContent("Last success") {
                if let last = entry.lastSuccess {
                    Text("\(last.formatted(date: .omitted, time: .standard)) (\(Text(last, style: .relative)) ago)")
                } else {
                    Text(source == .espnPlays ? "Only fetched during live games" : "Never")
                }
            }
            if let rate = entry.successRate {
                LabeledContent("Last \(entry.attempts) refreshes") {
                    Text("\(entry.successes) of \(entry.attempts) succeeded (\(Int((rate * 100).rounded()))%)")
                }
            }
            if source == .mflLiveScoring {
                LabeledContent("Scores last changed") {
                    if let scoresChanged {
                        Text("\(Text(scoresChanged, style: .relative)) ago")
                    } else {
                        Text("No change seen yet")
                    }
                }
                Text("MFL updates scores in batches every few minutes, so long gaps here are normal.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .font(.callout)
        .monospacedDigit()
    }
}
