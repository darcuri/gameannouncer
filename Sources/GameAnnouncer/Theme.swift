import AppKit
import SwiftUI

/// The Appearance setting. Everything but Midnight maps straight onto `NSApp.appearance`;
/// Midnight is the dark appearance plus true-black surfaces where the app draws its own.
enum AppTheme: String, CaseIterable, Identifiable {
    case automatic, light, dark, highContrastLight, highContrastDark, midnight

    var id: String { rawValue }

    var label: String {
        switch self {
        case .automatic: "Automatic"
        case .light: "Light"
        case .dark: "Dark"
        case .highContrastLight: "High Contrast Light"
        case .highContrastDark: "High Contrast Dark"
        case .midnight: "Midnight"
        }
    }

    /// nil follows the system.
    var appearanceName: NSAppearance.Name? {
        switch self {
        case .automatic: nil
        case .light: .aqua
        case .dark, .midnight: .darkAqua
        case .highContrastLight: .accessibilityHighContrastAqua
        case .highContrastDark: .accessibilityHighContrastDarkAqua
        }
    }

    var isMidnight: Bool { self == .midnight }

    /// Sets `NSApp.appearance`. `-snapshotAppearance light|dark` (see `Snapshots`) wins, so
    /// screenshots don't depend on the saved theme.
    @MainActor
    func apply() {
        guard !Snapshots.overridesAppearance else { return }
        NSApplication.shared.appearance = appearanceName.flatMap(NSAppearance.init(named:))
    }
}

extension EnvironmentValues {
    /// True under the Midnight theme, where our own surfaces are true black.
    @Entry var midnight = false
}

extension View {
    /// The app's backdrop: the window and everything that would otherwise draw a gray
    /// scroll background. Apply once near the root.
    func themedWindowBackground() -> some View {
        modifier(MidnightWindow())
    }

    /// A rounded card. Midnight draws it true black with a hairline edge; otherwise `fill`.
    func themedCard(cornerRadius: CGFloat, fill: some ShapeStyle = .background.secondary) -> some View {
        modifier(ThemedCard(cornerRadius: cornerRadius, fill: AnyShapeStyle(fill)))
    }

    /// A flat panel such as the Live Calls column.
    func themedPanel() -> some View {
        modifier(ThemedPanel())
    }
}

private struct MidnightWindow: ViewModifier {
    @Environment(\.midnight) private var midnight

    func body(content: Content) -> some View {
        content
            .scrollContentBackground(midnight ? .hidden : .automatic)
            .background(midnight ? Color.black : Color.clear)
            .background(WindowColor(color: midnight ? .black : nil))
    }
}

private struct ThemedCard: ViewModifier {
    @Environment(\.midnight) private var midnight
    let cornerRadius: CGFloat
    let fill: AnyShapeStyle

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius)
        content.background {
            if midnight {
                shape.fill(Color.black).overlay(shape.strokeBorder(Color.white.opacity(0.14)))
            } else {
                shape.fill(fill)
            }
        }
    }
}

private struct ThemedPanel: ViewModifier {
    @Environment(\.midnight) private var midnight

    func body(content: Content) -> some View {
        content.background(midnight ? Color.black : Color(nsColor: .windowBackgroundColor))
    }
}

/// Paints the hosting NSWindow, so no gray shows through at the edges or under the toolbar.
private struct WindowColor: NSViewRepresentable {
    let color: NSColor?

    func makeNSView(context: Context) -> NSView { NSView() }

    func updateNSView(_ view: NSView, context: Context) {
        // The window isn't attached yet on the first pass.
        DispatchQueue.main.async { view.window?.backgroundColor = color ?? .windowBackgroundColor }
    }
}
