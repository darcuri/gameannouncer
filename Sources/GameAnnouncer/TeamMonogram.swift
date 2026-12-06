import GameAnnouncerCore
import SwiftUI

/// A team's abbreviation in a circle of its primary color. No logos or mascots: those are
/// trademarked. The fill follows the field strip's end zones, so teams that share a primary
/// color get the home team's alternate.
struct TeamMonogram: View {
    enum Size {
        case small, regular

        var diameter: CGFloat { self == .small ? 22 : 34 }
        var fontSize: CGFloat { self == .small ? 8 : 11.5 }
    }

    let side: GameState.Side
    let game: GameState
    var size = Size.regular

    var body: some View {
        let rgb = game.monogramColorHex(for: side).flatMap(RGB.init(hex:))
        let fill = rgb.map { Color(red: $0.red, green: $0.green, blue: $0.blue) } ?? Color.gray
        let ink: Color = (rgb?.prefersDarkInk ?? false) ? .black : .white
        Text(side.abbreviation)
            .font(.system(size: size.fontSize, weight: .bold, design: .rounded))
            .minimumScaleFactor(0.6)
            .lineLimit(1)
            .foregroundStyle(ink)
            .frame(width: size.diameter, height: size.diameter)
            .background(fill, in: Circle())
            // Near-black teams (LV, PIT) would vanish into a dark window without a rim.
            .overlay(Circle().strokeBorder(.primary.opacity(0.25), lineWidth: 0.5))
            .accessibilityElement()
            .accessibilityLabel("\(side.location) \(side.nickname)")
    }
}

/// The monogram(s) for a logged play: the team that did it, or both teams for plays that
/// belong to the game (kickoff, halftime, final).
struct PlayMonograms: View {
    let event: GameEvent
    var size = TeamMonogram.Size.regular

    var body: some View {
        if let team = event.team {
            TeamMonogram(side: team, game: event.game, size: size)
        } else {
            HStack(spacing: -4) {
                TeamMonogram(side: event.game.away, game: event.game, size: size)
                TeamMonogram(side: event.game.home, game: event.game, size: size)
            }
        }
    }
}
