import GameAnnouncerCore
import SwiftUI

/// Everything GameAnnouncer noticed, newest first. Spoken entries get a speaker icon.
struct PlayLogView: View {
    @Environment(LiveSession.self) private var session
    // The demo opens on every play type so it shows the full range of announcements.
    @State private var filter = LiveSession.isDemo ? PlayFilter.all : .scores

    private func matches(_ entry: LogEntry, _ filter: PlayFilter) -> Bool {
        filter.matches(kind: entry.event.kind, involvesMine: entry.involvesMine,
                       involvesOpponent: entry.involvesOpponent)
    }

    var body: some View {
        let entries = session.log.filter { matches($0, filter) }
        VStack(spacing: 0) {
            HStack {
                Picker("Show", selection: $filter) {
                    ForEach(PlayFilter.allCases) { option in
                        Text("\(option.label) \(session.log.filter { matches($0, option) }.count)").tag(option)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)

            ScrollView {
                LazyVStack(spacing: 8) {
                    ForEach(entries) { entry in
                        PlayRow(entry: entry, style: .full)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 12)
            }
            .overlay {
                if entries.isEmpty {
                    ContentUnavailableView("Nothing yet", systemImage: "list.bullet",
                                           description: Text("Plays appear here as they happen."))
                }
            }
        }
    }
}
