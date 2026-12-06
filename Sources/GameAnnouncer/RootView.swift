import GameAnnouncerCore
import SwiftUI

enum RootTab: String, CaseIterable {
    case fantasy, nfl, plays
}

struct RootView: View {
    @Environment(LiveSession.self) private var session
    @Environment(\.openSettings) private var openSettings
    /// Whether the window is wide enough for the Live Calls column (with hysteresis).
    @State private var roomForTicker = true

    private var showsTicker: Bool {
        session.showTicker && session.selectedTab != .plays && roomForTicker
    }

    /// "Touchdowns & Plays (3)". `.badge` doesn't render on a macOS TabView tab item.
    private func tabTitle(_ title: String, _ unread: Int) -> String {
        unread > 0 ? "\(title) (\(unread))" : title
    }

    var body: some View {
        @Bindable var session = session
        VStack(spacing: 0) {
            if session.isConfigured {
                if session.speaker.current != nil {
                    NowSpeakingStrip()
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
                if let banner = session.banner {
                    BigPlayBannerView(banner: banner)
                        .id(banner.id)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
                TabView(selection: $session.selectedTab) {
                    if session.mode.hasLeague {
                        FantasyGamesView()
                            .tabItem { Text(tabTitle("Fantasy Games", session.unread.bigPlays)) }
                            .tag(RootTab.fantasy)
                    }
                    NFLGamesView()
                        .tabItem { Text(tabTitle("NFL Games", session.unread.scores)) }
                        .tag(RootTab.nfl)
                    PlayLogView()
                        .tabItem { Text(tabTitle("Touchdowns & Plays", session.unread.plays)) }
                        .tag(RootTab.plays)
                }
                .padding(.top, 6)
                .modifier(TickerColumn(shown: showsTicker))
            } else {
                LeagueSetupView()
            }
            Divider()
            StatusBar()
        }
        .animation(.snappy, value: session.speaker.current == nil)
        .animation(.snappy, value: session.banner?.id)
        .animation(.snappy, value: showsTicker)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width in
            if width < 1140 { roomForTicker = false } else if width >= 1180 { roomForTicker = true }
        }
        // MFL refused the league: polling has stopped until the user signs in (or cancels).
        .sheet(isPresented: Binding(get: { session.signInReason != nil },
                                    set: { if !$0 { session.signInReason = nil } })) {
            MFLSignInView(reason: session.signInReason)
        }
        .navigationTitle(session.league.map { "GameAnnouncer — \($0.name)" } ?? "GameAnnouncer")
        .navigationSubtitle(session.week.map { "Week \($0)" } ?? "")
        .toolbar {
            if DemoLauncher.isInAppDemo {
                ToolbarItem(placement: .navigation) {
                    Button { DemoLauncher.exitDemo() } label: {
                        Label("Exit Demo", systemImage: "xmark.circle")
                            .labelStyle(.titleAndIcon)
                    }
                    .help("Close the demo and go back to setup")
                }
            }
            if session.mode.hasLeague {
                // Without a league every game is announced, so there's nothing to pick.
                ToolbarItem {
                    Picker("Announce", selection: $session.scope) {
                        Text("All games").tag(FantasyContext.Scope.all)
                        Text("My games").tag(FantasyContext.Scope.myGames)
                        Text("My players").tag(FantasyContext.Scope.myPlayers)
                    }
                    .pickerStyle(.segmented)
                    .help("Which plays are announced out loud")
                }
            }
            if session.isConfigured {
                ToolbarItem {
                    CommentatorMenu()
                }
                ToolbarItem {
                    Toggle(isOn: $session.muted) {
                        Label("Mute", systemImage: session.muted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                    }
                    .help(session.muted ? "Announcements muted" : "Mute announcements")
                }
                ToolbarItem {
                    Button { session.refreshNow() } label: { Label("Refresh", systemImage: "arrow.clockwise") }
                        .help("Refresh now (⌘R)")
                }
                ToolbarItem {
                    Toggle(isOn: $session.showTicker) {
                        Label("Live Calls", systemImage: "sidebar.right")
                    }
                    .help(roomForTicker || !session.showTicker
                          ? (session.showTicker ? "Hide live calls (⌥⌘T)" : "Show live calls (⌥⌘T)")
                          : "Live calls need a wider window")
                }
            }
        }
        .task {
            session.start()
            await Snapshots.runIfRequested(session, openSettings: { openSettings() })
        }
    }
}

/// Puts the Live Calls column to the right of the tabs.
private struct TickerColumn: ViewModifier {
    let shown: Bool

    func body(content: Content) -> some View {
        HStack(spacing: 0) {
            content
            if shown {
                Divider()
                TickerView()
                    .frame(width: 300)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
    }
}

/// Toolbar menu showing who's calling the plays and for which games; switches commentator.
struct CommentatorMenu: View {
    @Environment(LiveSession.self) private var session

    private var scopeLabel: String {
        switch session.effectiveScope {
        case .all: "All games"
        case .myGames: "My games"
        case .myPlayers: "My players"
        }
    }

    var body: some View {
        let speaker = session.speaker
        Menu {
            Picker("Commentator", selection: Binding(
                get: { speaker.personaID },
                set: { id in Persona.named(id).map(speaker.choose) }
            )) {
                ForEach(Persona.all) { persona in
                    Text("\(persona.name) (\(persona.region))").tag(Optional(persona.id))
                }
            }
            .pickerStyle(.inline)
            Divider()
            SettingsLink { Text("Fine-tune…") }
        } label: {
            Label("\(speaker.persona?.name ?? "Custom voice") · \(scopeLabel)", systemImage: "mic")
                .labelStyle(.titleAndIcon)
        }
        .help("Commentator, and which plays are announced")
    }
}

/// Bottom bar, like the original: what's happening plus a countdown to the next update.
struct StatusBar: View {
    @Environment(LiveSession.self) private var session

    var body: some View {
        HStack(spacing: 12) {
            if let error = session.errorMessage {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .lineLimit(1)
                    .truncationMode(.tail)
            } else {
                Text(session.statusMessage)
            }
            Spacer()
            if session.isConfigured { FeedHealthIndicator() }
            if let last = session.lastUpdate {
                Text("Updated \(last.formatted(date: .omitted, time: .standard))")
                    .foregroundStyle(.secondary)
            }
            if let next = session.nextRefresh {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    let remaining = max(0, next.timeIntervalSince(context.date))
                    HStack(spacing: 6) {
                        ProgressView(value: 1 - remaining / session.refreshInterval)
                            .progressViewStyle(.linear)
                            .tint(.red)
                            .frame(width: 120)
                        Text("\(Int(remaining.rounded()))s")
                            .monospacedDigit()
                            .frame(width: 36, alignment: .trailing)
                    }
                }
            }
        }
        .font(.callout)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(.bar)
    }
}
