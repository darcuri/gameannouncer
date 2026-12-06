import AppKit
import GameAnnouncerCore
import ImageIO
import SwiftUI

/// Loads ESPN headshots and team logos once per run.
///
/// Not `AsyncImage`, which starts over (and flashes its placeholder) whenever a row is
/// rebuilt, as rows are on every refresh. Images are cached, concurrent requests for the same
/// URL share one download, and misses (a 404, or anything that isn't an image) are
/// remembered and not retried.
actor HeadshotLoader {
    static let shared = HeadshotLoader()

    /// NSCache is thread-safe, so views can check it synchronously before the first frame.
    private nonisolated(unsafe) let cache = NSCache<NSString, NSImage>()
    private var misses = Set<URL>()
    private var inFlight: [URL: Task<Outcome, Never>] = [:]

    /// An NSImage that's never mutated after it's made, so it can cross to the main actor.
    struct LoadedImage: @unchecked Sendable { let image: NSImage }

    private enum Outcome: Sendable {
        case loaded(LoadedImage)
        /// ESPN answered but has no usable picture: don't ask again this run.
        case missing
        /// Offline or a server hiccup: try again next time the row appears.
        case failed
    }

    nonisolated func cached(_ url: URL) -> NSImage? {
        cache.object(forKey: url.absoluteString as NSString)
    }

    func image(for url: URL) async -> NSImage? {
        if let image = cached(url) { return image }
        if misses.contains(url) { return nil }
        let task = inFlight[url] ?? Task<Outcome, Never> {
            guard let (data, response) = try? await URLSession.shared.data(from: url),
                  let status = (response as? HTTPURLResponse)?.statusCode
            else { return .failed }
            guard status == 200 else { return (400..<500).contains(status) ? .missing : .failed }
            return Self.thumbnail(data, maxPixels: 120).map { .loaded(LoadedImage(image: $0)) } ?? .missing
        }
        inFlight[url] = task
        let outcome = await task.value
        inFlight[url] = nil
        switch outcome {
        case .loaded(let loaded):
            cache.setObject(loaded.image, forKey: url.absoluteString as NSString)
            return loaded.image
        case .missing:
            misses.insert(url)
            return nil
        case .failed:
            return nil
        }
    }

    /// ESPN's headshots are about 350 KB at 600×436; rows show them at 36 points.
    private static func thumbnail(_ data: Data, maxPixels: Int) -> NSImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true,
                  kCGImageSourceThumbnailMaxPixelSize: maxPixels,
                  kCGImageSourceCreateThumbnailWithTransform: true,
              ] as CFDictionary)
        else { return nil }
        return NSImage(cgImage: image, size: NSSize(width: image.width, height: image.height))
    }

    /// Players by ESPN ID; team defenses by their team's logo. None in demo mode, whose
    /// players are made up.
    @MainActor
    static func url(for player: FantasyPlayer) -> URL? {
        guard !LiveSession.isDemo else { return nil }
        if player.isTeamDefense {
            return URL(string: "https://a.espncdn.com/i/teamlogos/nfl/500/\(player.team.espnAbbreviation.lowercased()).png")
        }
        guard let id = player.espnID, !id.hasPrefix("demo-"), id.allSatisfy(\.isNumber) else { return nil }
        return URL(string: "https://a.espncdn.com/i/headshots/nfl/players/full/\(id).png")
    }
}

/// A 36-point headshot with a ring showing where the player's game is, the jersey number on a
/// badge, and initials (or the team code, for defenses) until a picture loads or if none does.
/// The ring is an overlay, so changing state never moves the row.
struct PlayerAvatar: View {
    let player: FantasyPlayer
    let ring: RingState
    /// The player's team color, for the live ring and defense monograms.
    let teamColor: Color?
    let jersey: String?

    @State private var image: NSImage?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let size: CGFloat = 36
    private static let gold = Color(red: 0.88, green: 0.66, blue: 0)
    private static let red = Color(red: 0.84, green: 0, blue: 0.08)

    var body: some View {
        let url = HeadshotLoader.url(for: player)
        picture
            .frame(width: Self.size, height: Self.size)
            .clipShape(Circle())
            .overlay { ringOverlay }
            .overlay(alignment: .bottomTrailing) { badge }
            .task(id: url) {
                guard let url else { image = nil; return }
                image = HeadshotLoader.shared.cached(url)
                if image == nil { image = await HeadshotLoader.shared.image(for: url) }
            }
    }

    @ViewBuilder private var picture: some View {
        if let image {
            Image(nsImage: image)
                .resizable()
                .aspectRatio(contentMode: player.isTeamDefense ? .fit : .fill)
                .padding(player.isTeamDefense ? 4 : 0)
                .frame(width: Self.size, height: Self.size, alignment: .top)
                .background(Color.secondary.opacity(0.15))
        } else {
            Text(player.initials)
                .font(.system(size: player.initials.count > 2 ? 10 : 12, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: Self.size, height: Self.size)
                .background(player.isTeamDefense ? (teamColor ?? .gray) : Color(white: 0.56))
        }
    }

    @ViewBuilder private var ringOverlay: some View {
        switch ring {
        case .none:
            EmptyView()
        case .preGame:
            Circle().strokeBorder(Color.secondary.opacity(0.6), lineWidth: 1)
        case .live:
            Circle().strokeBorder(teamColor ?? .accentColor, lineWidth: 3)
        case .hasBall:
            Circle().strokeBorder(Self.gold, lineWidth: 3)
                .shadow(color: Self.gold.opacity(0.8), radius: 4)
        case .redZone:
            if reduceMotion {
                Circle().strokeBorder(Self.red, lineWidth: 4)
                    .overlay(alignment: .topTrailing) {
                        Circle().fill(Self.red).frame(width: 8, height: 8)
                            .overlay(Circle().strokeBorder(.background, lineWidth: 1.5))
                            .offset(x: 2, y: -2)
                    }
            } else {
                // One clock for every pulsing ring, so they all beat together.
                TimelineView(.animation(minimumInterval: 1 / 30)) { context in
                    let period = 1.4
                    let phase = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: period) / period
                    Circle().strokeBorder(Self.red, lineWidth: 3)
                        .background {
                            Circle().stroke(Self.red.opacity(0.55 * (1 - phase)), lineWidth: 2)
                                .scaleEffect(1 + 0.3 * phase)
                        }
                }
            }
        }
    }

    @ViewBuilder private var badge: some View {
        if let jersey, !jersey.isEmpty {
            Text(jersey)
                .font(.system(size: 9, weight: .bold).monospacedDigit())
                .foregroundStyle(.background)
                .padding(.horizontal, 3)
                .background(.primary, in: Capsule())
                .offset(x: 4, y: 3)
        }
    }
}
