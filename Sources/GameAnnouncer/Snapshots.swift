import AppKit

/// Development aid for README screenshots and visual checks:
///
///     GameAnnouncer -demo YES -snapshotDir <folder> [-snapshotAppearance light|dark] [-snapshotSettings YES]
///
/// Once the first update has loaded, it sizes the window, captures each tab to
/// `<folder>/<tab>-<appearance>.png` with `screencapture`, and quits. `-snapshotSettings YES`
/// also captures the Settings window to `settings-<appearance>.png`. Capturing the real
/// window needs Screen Recording permission for whatever launched the app (e.g. Terminal).
/// On the setup screen it captures `setup-<appearance>.png` instead.
@MainActor
enum Snapshots {
    /// Applied at launch, before any window appears, so every tab renders in it.
    static func applyAppearance() {
        switch UserDefaults.standard.string(forKey: "snapshotAppearance") {
        case "light": NSApp.appearance = NSAppearance(named: .aqua)
        case "dark": NSApp.appearance = NSAppearance(named: .darkAqua)
        default: break
        }
    }

    /// True when `-snapshotAppearance light|dark` is forcing the appearance.
    static var overridesAppearance: Bool {
        ["light", "dark"].contains(UserDefaults.standard.string(forKey: "snapshotAppearance"))
    }

    static func runIfRequested(_ session: LiveSession, openSettings: () -> Void) async {
        guard let dir = UserDefaults.standard.string(forKey: "snapshotDir") else { return }
        let folder = URL(filePath: dir)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // `-theme midnight` (or any theme) names the files after the theme.
        let appearance = UserDefaults.standard.string(forKey: "snapshotAppearance")
            ?? UserDefaults.standard.string(forKey: "theme")
            ?? (NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? "dark" : "light")

        // With no league or scores-only mode chosen there's no update to wait for: capture the
        // setup screen instead (`-leagueID "" -scoresOnly NO` gets there without touching settings).
        let setup = !session.isConfigured
        while !setup, session.lastUpdate == nil {
            try? await Task.sleep(for: .seconds(1))
        }
        guard let window = NSApp.windows.first(where: { $0.isVisible && $0.title.hasPrefix("GameAnnouncer") }) else {
            print("no GameAnnouncer window to capture")
            NSApp.terminate(nil)
            return
        }
        window.setContentSize(NSSize(width: 1280, height: 760))
        window.center()

        if setup {
            try? await Task.sleep(for: .seconds(1.5))
            capture(window, to: folder.appending(path: "setup-\(appearance).png"))
            NSApp.terminate(nil)
            return
        }

        for tab in session.tabs {
            session.selectedTab = tab
            try? await Task.sleep(for: .seconds(1.5))
            capture(window, to: folder.appending(path: "\(tab.rawValue)-\(appearance).png"))
        }
        if UserDefaults.standard.bool(forKey: "snapshotSettings") {
            openSettings()
            try? await Task.sleep(for: .seconds(1.5))
            // Each pane to settings-<pane>-<appearance>.png; the first also to settings-<appearance>.png.
            for pane in SettingsPane.allCases {
                SettingsNavigation.shared.pane = pane
                try? await Task.sleep(for: .seconds(1.2))
                guard let settings = NSApp.windows.first(where: { $0.isVisible && $0 !== window }) else {
                    print("no Settings window to capture")
                    break
                }
                let file = folder.appending(path: "settings-\(pane.rawValue)-\(appearance).png")
                capture(settings, to: file)
                if pane == SettingsPane.allCases[0] {
                    try? FileManager.default.removeItem(at: folder.appending(path: "settings-\(appearance).png"))
                    try? FileManager.default.copyItem(at: file, to: folder.appending(path: "settings-\(appearance).png"))
                }
            }
        }
        NSApp.terminate(nil)
    }

    private static func capture(_ window: NSWindow, to file: URL) {
        let path = file.path(percentEncoded: false)
        let capture = Process()
        capture.executableURL = URL(filePath: "/usr/sbin/screencapture")
        capture.arguments = ["-x", "-o", "-l", String(window.windowNumber), path]
        try? capture.run()
        capture.waitUntilExit()
        print(capture.terminationStatus == 0 ? "captured \(path)" : "screencapture failed for \(path)")
    }
}
