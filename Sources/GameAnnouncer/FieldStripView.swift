import GameAnnouncerCore
import SwiftUI

/// A drawing of the field for a live game: end zones in team colors, the ball, and during a
/// drive the direction, line to gain and red zone. The away team's end zone is on the left,
/// matching the away-first order of game cards and scores.
///
/// `.full` (game cards) adds the down and distance, the ball's spot and the last play;
/// `.compact` (player rows) is just a thin strip.
struct FieldStripView: View {
    enum Style { case full, compact }

    let game: GameState
    var style: Style = .full

    var body: some View {
        if let markers = game.fieldMarkers {
            switch style {
            case .full: full(markers)
            case .compact: strip(markers, height: 10).frame(maxWidth: 220)
            }
        }
    }

    private func full(_ markers: FieldMarkers) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if markers.downText != nil || markers.spotText != nil {
                HStack(alignment: .firstTextBaseline) {
                    if let down = markers.downText {
                        Text(down)
                            .fontWeight(.semibold)
                            .foregroundStyle(markers.inRedZone ? Color.red : Color.primary)
                    }
                    Spacer(minLength: 8)
                    if let spot = markers.spotText {
                        Text(spot).foregroundStyle(.secondary)
                    }
                }
                .font(.caption)
                .lineLimit(1)
            }
            strip(markers, height: 28)
            if let last = markers.lastPlayText {
                Text(last)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func strip(_ markers: FieldMarkers, height: CGFloat) -> some View {
        let colors = game.endZoneColorHexes
        let compact = style == .compact
        let away = game.away.abbreviation, home = game.home.abbreviation
        return Canvas { context, size in
            let w = size.width, h = size.height
            let endZone = w * 10 / 120
            let field = w - 2 * endZone
            func x(_ fraction: Double) -> CGFloat { endZone + field * fraction }

            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Self.turf))

            // Red zone: the 20 yards in front of the goal line being attacked.
            if markers.inRedZone, let right = markers.drivesRight {
                let from = right ? x(0.8) : x(0)
                context.fill(Path(CGRect(x: from, y: 0, width: field * 0.2, height: h)),
                             with: .color(Self.redZone))
            }

            // Yard lines every 10 yards.
            for yard in stride(from: 10, through: 90, by: 10) {
                let lineX = x(Double(yard) / 100)
                context.fill(Path(CGRect(x: lineX - 0.5, y: 0, width: 1, height: h)),
                             with: .color(.white.opacity(yard == 50 ? 0.6 : 0.35)))
            }

            // End zones, with the team abbreviations on the full strip.
            for (hex, abbreviation, originX) in [(colors.away, away, 0.0), (colors.home, home, w - endZone)] {
                let rect = CGRect(x: originX, y: 0, width: endZone, height: h)
                context.fill(Path(rect), with: .color(hex.flatMap(Color.init(hex:)) ?? .gray))
                if !compact {
                    let light = hex.flatMap(RGB.init(hex:)).map { $0.luminance > 0.55 } ?? false
                    let label = Text(abbreviation)
                        .font(.system(size: min(10, endZone / 3), weight: .bold))
                        .foregroundColor(light ? .black : .white)
                    context.draw(label, at: CGPoint(x: rect.midX, y: rect.midY))
                }
            }

            // Line to gain.
            if let line = markers.lineToGain {
                let lineWidth: CGFloat = compact ? 2 : 3
                context.fill(Path(CGRect(x: x(line) - lineWidth / 2, y: 0, width: lineWidth, height: h)),
                             with: .color(Self.lineToGain))
            }

            // Ball, with a chevron in front of it pointing the way the offense is going.
            let ballX = x(markers.ball)
            let ballSize = compact ? CGSize(width: 8, height: 6) : CGSize(width: 16, height: 11)
            let ball = Path(ellipseIn: CGRect(x: ballX - ballSize.width / 2, y: h / 2 - ballSize.height / 2,
                                              width: ballSize.width, height: ballSize.height))
            context.fill(ball, with: .color(Self.leather))
            context.stroke(ball, with: .color(.white), lineWidth: compact ? 1 : 1.5)
            if let right = markers.drivesRight {
                let direction: CGFloat = right ? 1 : -1
                let tipX = ballX + direction * (ballSize.width / 2 + (compact ? 5 : 8))
                let backX = tipX - direction * (compact ? 3 : 5)
                let half = compact ? 2.5 : 4.5
                var chevron = Path()
                chevron.move(to: CGPoint(x: backX, y: h / 2 - half))
                chevron.addLine(to: CGPoint(x: tipX, y: h / 2))
                chevron.addLine(to: CGPoint(x: backX, y: h / 2 + half))
                context.stroke(chevron, with: .color(.white),
                               style: StrokeStyle(lineWidth: compact ? 1.25 : 2, lineCap: .round, lineJoin: .round))
            }
        }
        .frame(height: height)
        .clipShape(RoundedRectangle(cornerRadius: compact ? 2.5 : 5))
        .accessibilityElement()
        .accessibilityLabel(accessibilityText(markers))
    }

    private func accessibilityText(_ markers: FieldMarkers) -> String {
        var parts: [String] = []
        if let offense = game.homeHasBall.map({ $0 ? game.home : game.away }), markers.drivesRight != nil {
            parts.append("\(offense.location) \(offense.nickname) ball")
        }
        if let down = markers.downText { parts.append(down) } else if let spot = markers.spotText { parts.append(spot) }
        if markers.inRedZone { parts.append("in the red zone") }
        return parts.joined(separator: ", ")
    }

    private static let turf = Color(red: 0.23, green: 0.49, blue: 0.25)
    private static let redZone = Color(red: 0.86, green: 0.05, blue: 0.12).opacity(0.62)
    private static let lineToGain = Color(red: 1, green: 0.84, blue: 0.04)
    private static let leather = Color(red: 0.36, green: 0.2, blue: 0.07)
}

extension Color {
    /// ESPN's team colors: "00338d", with or without "#".
    init?(hex: String) {
        guard let rgb = RGB(hex: hex) else { return nil }
        self.init(red: rgb.red, green: rgb.green, blue: rgb.blue)
    }
}
