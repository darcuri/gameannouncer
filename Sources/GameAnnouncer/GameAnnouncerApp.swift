import AppKit
import SwiftUI

@main
struct GameAnnouncerApp: App {
    @State private var session: LiveSession

    init() {
        // scripts/make-app.sh renders the icon through the app itself.
        if let flag = CommandLine.arguments.firstIndex(of: "--render-icon"),
           CommandLine.arguments.indices.contains(flag + 1) {
            do {
                try AppIcon.writePNG(to: URL(filePath: CommandLine.arguments[flag + 1]))
                exit(0)
            } catch {
                FileHandle.standardError.write(Data("couldn't render icon: \(error)\n".utf8))
                exit(1)
            }
        }

        let bundled = Bundle.main.bundleURL.pathExtension == "app"
        if bundled {
            // The demo saves nothing, this included.
            if !LiveSession.isDemo { Self.adoptUnbundledSettings() }
        } else {
            // `swift run` has no bundle: ask for a normal Dock app and supply the icon.
            NSApplication.shared.setActivationPolicy(.regular)
            NSApplication.shared.applicationIconImage = AppIcon.image()
        }
        Snapshots.applyAppearance()
        let session = LiveSession()
        session.theme.apply()
        _session = State(initialValue: session)
    }

    /// GameAnnouncer.app keeps its settings under its bundle ID, while `swift run` builds use the
    /// "GameAnnouncer" domain. On the bundled app's first launch, copy the league setup across.
    private static func adoptUnbundledSettings() {
        let defaults = UserDefaults.standard
        guard defaults.string(forKey: "leagueID") == nil, !defaults.bool(forKey: "scoresOnly"),
              let unbundled = UserDefaults(suiteName: "GameAnnouncer"),
              unbundled.string(forKey: "leagueID") != nil || unbundled.bool(forKey: "scoresOnly")
        else { return }
        for key in ["leagueID", "franchiseID", "scoresOnly", "scope", "muted", "mutedCategories", "voice",
                    "showJerseyNumbers", "showHeadshots", "persona", "speechRate", "speechPitch", "showTicker",
                    "theme", "stingerSound", "stingerPolicy", "keepDisplayAwake", "bigPlayThreshold"] {
            if let value = unbundled.object(forKey: key) { defaults.set(value, forKey: key) }
        }
    }

    var body: some Scene {
        WindowGroup("GameAnnouncer") {
            RootView()
                .environment(session)
                .environment(\.midnight, session.theme.isMidnight)
                .themedWindowBackground()
                .frame(minWidth: 960, minHeight: 620)
                .onAppear { NSApplication.shared.activate() }
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
                    session.endKeepAwake()
                }
        }
        .commands {
            if LiveSession.isDemo {
                CommandGroup(before: .appTermination) {
                    Button("Exit Demo") { DemoLauncher.exitDemo() }
                    Divider()
                }
            }
            CommandGroup(after: .toolbar) {
                Button("Refresh Now") { session.refreshNow() }
                    .keyboardShortcut("r")
                Toggle("Mute Announcements", isOn: $session.muted)
                    .keyboardShortcut("m", modifiers: [.command, .shift])
                Toggle("Keep Display Awake While Live", isOn: $session.keepDisplayAwake)
                Toggle("Show Live Calls", isOn: $session.showTicker)
                    .keyboardShortcut("t", modifiers: [.command, .option])
            }
        }

        Settings {
            SettingsView()
                .environment(session)
        }
    }
}
