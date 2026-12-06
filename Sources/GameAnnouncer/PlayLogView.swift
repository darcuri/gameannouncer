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

struct SettingsView: View {
    @Environment(LiveSession.self) private var session

    var body: some View {
        @Bindable var session = session
        Form {
            CommentatorPicker()
            Section("League") {
                LabeledContent("League", value: session.league?.name ?? session.leagueID ?? "—")
                LabeledContent("Your team", value: session.franchiseID.map(session.franchiseName) ?? "—")
                Button("Change League…") {
                    session.leagueID = nil
                    session.franchiseID = nil
                    session.restart()
                }
            }
            Section("Announcements") {
                Picker("Announce", selection: $session.scope) {
                    Text("All NFL games").tag(FantasyContext.Scope.all)
                    Text("Games with my or my opponents' starters").tag(FantasyContext.Scope.myGames)
                    Text("Plays by my or my opponents' starters").tag(FantasyContext.Scope.myPlayers)
                }
                ForEach(SpokenCategory.allCases) { category in
                    Toggle(category.label, isOn: Binding(
                        get: { !session.mutedCategories.contains(category) },
                        set: { on in
                            if on { session.mutedCategories.remove(category) } else { session.mutedCategories.insert(category) }
                        }
                    ))
                }
            }
            Section("Display") {
                Toggle("Show jersey numbers", isOn: $session.showJerseyNumbers)
                Toggle("Show player headshots", isOn: $session.showHeadshots)
            }
        }
        .formStyle(.grouped)
        .frame(width: 560, height: 760)
    }
}
