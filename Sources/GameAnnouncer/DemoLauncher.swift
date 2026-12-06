import AppKit

/// "Try the Demo" from the setup screen, and the way back.
///
/// The demo runs as a second copy of the app launched with `-demo YES`: the same code path as
/// the command-line flag and the screenshot runs. `LiveSession.isDemo` stays a launch-time
/// constant, so every settings write that's already skipped in demo mode stays skipped, and
/// nothing has to switch a running session in and out of demo mode. This copy hides while the
/// demo runs and is brought back, as it was, when the demo exits.
@MainActor
enum DemoLauncher {
    /// Set on a demo started from the app: the copy to return to.
    static let returnPID: pid_t? = UserDefaults.standard.string(forKey: "demoReturnPID").flatMap { pid_t($0) }

    /// A demo started from the setup screen, which gets an Exit Demo button. A command-line
    /// demo (and its screenshots) looks just as it always has.
    static var isInAppDemo: Bool { LiveSession.isDemo && returnPID != nil }

    /// Starts the demo copy, then hides this one. Throws if it couldn't be started.
    static func launch() async throws {
        let arguments = ["-demo", "YES", "-demoReturnPID", String(ProcessInfo.processInfo.processIdentifier),
                         // Keep the demo's windows out of the real app's saved state.
                         "-ApplePersistenceIgnoreState", "YES"]
        try await start(arguments: arguments)
        NSApp.hide(nil)
    }

    /// Quits the demo and brings back the copy that started it. If that copy has gone, starts
    /// a fresh one, which opens wherever the saved settings say (the setup screen, if none).
    static func exitDemo() {
        if returnPID != nil {
            if let original = originalApp() {
                original.unhide()
                original.activate()
            } else {
                Task {
                    try? await start(arguments: [])
                    NSApp.terminate(nil)
                }
                return
            }
        }
        NSApp.terminate(nil)
    }

    private static func originalApp() -> NSRunningApplication? {
        guard let returnPID, let app = NSRunningApplication(processIdentifier: returnPID), !app.isTerminated,
              app.executableURL?.resolvingSymlinksInPath() == Bundle.main.executableURL?.resolvingSymlinksInPath()
        else { return nil }
        return app
    }

    /// Another copy of this app, as a new instance. `swift run` builds have no bundle, so they
    /// run the executable directly.
    private static func start(arguments: [String]) async throws {
        if Bundle.main.bundleURL.pathExtension == "app" {
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.arguments = arguments
            configuration.createsNewApplicationInstance = true
            configuration.activates = true
            _ = try await NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: configuration)
        } else if let executable = Bundle.main.executableURL {
            let process = Process()
            process.executableURL = executable
            process.arguments = arguments
            try process.run()
        }
    }
}
