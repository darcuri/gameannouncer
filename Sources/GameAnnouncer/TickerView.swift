import SwiftUI

/// The Live Calls column: the latest plays as compact cards, newest on top, so the log can be
/// followed from the Fantasy and NFL Games tabs. New calls are tinted for a few seconds.
struct TickerView: View {
    @Environment(LiveSession.self) private var session
    /// Entries already on screen; nil until the column has seen the log once.
    @State private var known: Set<UUID>?
    @State private var highlighted: Set<UUID> = []

    var body: some View {
        let entries = Array(session.log.prefix(50))
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("LIVE CALLS")
                    .font(.caption.weight(.bold))
                    .tracking(0.6)
                Spacer()
                Text(session.log.count == 1 ? "1 call" : "\(session.log.count) calls")
                    .font(.caption)
                    .monospacedDigit()
            }
            .foregroundStyle(.secondary)
            .padding(.horizontal, 12)
            .padding(.top, 12)
            .padding(.bottom, 8)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)

            ScrollView {
                LazyVStack(spacing: 8) {
                    ForEach(entries) { entry in
                        PlayRow(entry: entry, style: .compact, highlighted: highlighted.contains(entry.id))
                            .transition(.move(edge: .top).combined(with: .opacity))
                    }
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 12)
                .animation(.snappy, value: entries.first?.id)
            }
            .overlay {
                if entries.isEmpty {
                    ContentUnavailableView("No calls yet", systemImage: "waveform",
                                           description: Text("Plays appear here as they happen."))
                }
            }
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .onAppear { noteNewEntries(highlight: false) }
        .onChange(of: session.log.first?.id) { noteNewEntries(highlight: true) }
    }

    /// Highlights entries that arrived since the last look, except the first batch (launch,
    /// or the log refilling after a restart), which would light up everything at once.
    private func noteNewEntries(highlight: Bool) {
        let ids = Set(session.log.map(\.id))
        guard let known, !known.isEmpty, highlight else {
            self.known = ids
            return
        }
        let fresh = ids.subtracting(known)
        self.known = ids
        guard !fresh.isEmpty else { return }
        highlighted.formUnion(fresh)
        Task {
            try? await Task.sleep(for: .seconds(4))
            withAnimation(.easeOut(duration: 0.6)) { highlighted.subtract(fresh) }
        }
    }
}
