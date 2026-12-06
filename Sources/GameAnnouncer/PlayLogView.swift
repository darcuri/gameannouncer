import GameAnnouncerCore
import SwiftUI

/// Everything GameAnnouncer noticed, newest first. Spoken entries get a speaker icon.
struct PlayLogView: View {
    @Environment(LiveSession.self) private var session
    // The demo opens on every play type so it shows the full range of announcements.
    @State private var scoringOnly = !LiveSession.isDemo

    var body: some View {
        let entries = session.log.filter { !scoringOnly || [.scoring, .fieldGoals].contains(SpokenCategory($0.event.kind)) }
        VStack(spacing: 0) {
            HStack {
                Picker("Show", selection: $scoringOnly) {
                    Text("Scores").tag(true)
                    Text("All plays").tag(false)
                }
                .pickerStyle(.segmented)
                .fixedSize()
                Spacer()
                Text("\(entries.count) entries").foregroundStyle(.secondary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)

            List(entries) { entry in
                PlayRow(entry: entry, style: .full)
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
