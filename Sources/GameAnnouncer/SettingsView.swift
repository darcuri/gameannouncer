import GameAnnouncerCore
import Observation
import SwiftUI

/// The tabs of the Settings window, in toolbar order.
enum SettingsPane: String, CaseIterable, Identifiable {
    case commentator, announcements, league, display, general

    var id: String { rawValue }

    var title: String {
        switch self {
        case .commentator: "Commentator"
        case .announcements: "Announcements"
        case .league: "League"
        case .display: "Display"
        case .general: "General"
        }
    }

    var symbol: String {
        switch self {
        case .commentator: "mic"
        case .announcements: "speaker.wave.2"
        case .league: "trophy"
        case .display: "rectangle.3.group"
        case .general: "gearshape"
        }
    }

    /// Each pane has a fixed width and a height that fits its content, so the window
    /// resizes as you switch tabs, like System Settings.
    var size: CGSize {
        switch self {
        case .commentator: CGSize(width: 600, height: 640)
        case .announcements: CGSize(width: 520, height: 700)
        case .league: CGSize(width: 520, height: 230)
        case .display: CGSize(width: 520, height: 260)
        case .general: CGSize(width: 520, height: 150)
        }
    }
}

/// Which Settings tab is showing. Shared so snapshots can step through the panes.
@MainActor
@Observable
final class SettingsNavigation {
    static let shared = SettingsNavigation()
    var pane = SettingsPane.commentator
}

struct SettingsView: View {
    @State private var navigation = SettingsNavigation.shared

    var body: some View {
        TabView(selection: $navigation.pane) {
            ForEach(SettingsPane.allCases) { pane in
                SettingsPaneView(pane: pane)
                    .tabItem { Label(pane.title, systemImage: pane.symbol) }
                    .tag(pane)
            }
        }
    }
}

private struct SettingsPaneView: View {
    @Environment(LiveSession.self) private var session
    let pane: SettingsPane

    var body: some View {
        @Bindable var session = session
        Form {
            switch pane {
            case .commentator:
                CommentatorPicker()
            case .announcements:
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
                Section("Sound before a call") {
                    HStack {
                        Picker("Sound", selection: $session.stingerSound) {
                            ForEach(StingerSound.allCases) { Text($0.label).tag($0) }
                        }
                        Button { session.speaker.preview(session.stingerSound) } label: {
                            Image(systemName: "play.fill")
                        }
                        .disabled(session.stingerSound == .off)
                        .help("Hear the sound")
                        .accessibilityLabel("Hear the sound")
                    }
                    Picker("Play it", selection: $session.stingerPolicy) {
                        ForEach(StingerPolicy.allCases) { Text($0.label).tag($0) }
                    }
                    .disabled(session.stingerSound == .off)
                    Text("Big plays are touchdowns, safeties and takeaways. The sound finishes before the call begins.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                Section("Test") {
                    Button("Test Live Call") { session.testCall() }
                    Text("Plays a sample touchdown the way a real one arrives, even while muted. It isn't added to the play log.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            case .league:
                Section("League") {
                    LabeledContent("League", value: session.league?.name ?? session.leagueID ?? "—")
                    LabeledContent("Your team", value: session.franchiseID.map(session.franchiseName) ?? "—")
                    Button("Change League…") {
                        session.leagueID = nil
                        session.franchiseID = nil
                        session.restart()
                    }
                }
            case .display:
                Section("Display") {
                    Picker("Appearance", selection: $session.theme) {
                        ForEach(AppTheme.allCases) { Text($0.label).tag($0) }
                    }
                    Toggle("Show jersey numbers", isOn: $session.showJerseyNumbers)
                    Toggle("Show player headshots", isOn: $session.showHeadshots)
                    Toggle("Show the Live Calls column", isOn: $session.showTicker)
                }
            case .general:
                Section("General") {
                    Toggle("Keep the display awake while games are live", isOn: $session.keepDisplayAwake)
                    Text("Holds off display sleep while any game is live or at halftime. It lets go between games and when you quit.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: pane.size.width, height: pane.size.height)
    }
}
