import AppKit
import GameAnnouncerCore
import SwiftUI

/// Matchup list on the left, the selected matchup's starters side by side on the right.
struct FantasyGamesView: View {
    @Environment(LiveSession.self) private var session
    @State private var selection: Int? = 0

    var body: some View {
        let matchups = session.matchups
        HSplitView {
            List(selection: $selection) {
                ForEach(matchups.indices, id: \.self) { index in
                    MatchupRow(matchup: matchups[index])
                        .tag(index)
                }
            }
            .frame(minWidth: 240, idealWidth: 270, maxWidth: 360)

            Group {
                if let index = selection ?? (matchups.isEmpty ? nil : 0), matchups.indices.contains(index) {
                    MatchupDetail(matchup: matchups[index])
                } else {
                    ContentUnavailableView("Waiting for live scoring", systemImage: "sportscourt")
                }
            }
            .frame(minWidth: 600, maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

private struct MatchupRow: View {
    @Environment(LiveSession.self) private var session
    let matchup: LiveScoring.Matchup

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(ordered, id: \.id) { franchise in
                HStack {
                    Text(session.franchiseName(franchise.id))
                        .fontWeight(franchise.id == session.franchiseID ? .bold : .regular)
                        .lineLimit(1)
                    Spacer()
                    Text(franchise.score, format: .number.precision(.fractionLength(2)))
                        .monospacedDigit()
                        .fontWeight(matchup.isLeading(franchise.id) ? .semibold : .regular)
                }
            }
        }
        .padding(.vertical, 3)
    }

    /// Away team on top, like a scoreboard.
    private var ordered: [LiveScoring.Franchise] {
        matchup.franchises.sorted { !$0.isHome && $1.isHome }
    }
}

private struct MatchupDetail: View {
    @Environment(LiveSession.self) private var session
    let matchup: LiveScoring.Matchup

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                MatchupHeader(matchup: matchup, ordered: ordered)
                HStack(alignment: .top, spacing: 16) {
                    ForEach(ordered, id: \.id) { franchise in
                        TeamColumn(franchise: franchise)
                    }
                }
            }
            .padding(16)
        }
    }

    /// My team on the left when I'm in the matchup; otherwise away first, like a scoreboard.
    private var ordered: [LiveScoring.Franchise] {
        let scoreboard = matchup.franchises.sorted { !$0.isHome && $1.isHome }
        guard let mine = scoreboard.first(where: { $0.id == session.franchiseID }) else { return scoreboard }
        return [mine] + scoreboard.filter { $0.id != mine.id }
    }
}

/// Both teams' names and scores in one card, with the margin between them and where each
/// team's starters are in their games.
private struct MatchupHeader: View {
    @Environment(LiveSession.self) private var session
    let matchup: LiveScoring.Matchup
    let ordered: [LiveScoring.Franchise]

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            if let left = ordered.first {
                side(left, alignment: .leading)
            }
            VStack(spacing: 4) {
                Text("VS").font(.callout.weight(.semibold))
                if let margin {
                    Text(margin).font(.caption.monospacedDigit())
                }
            }
            .foregroundStyle(.secondary)
            .fixedSize()
            if ordered.count > 1 {
                side(ordered[1], alignment: .trailing)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
        .themedCard(cornerRadius: 10)
    }

    private func side(_ franchise: LiveScoring.Franchise, alignment: HorizontalAlignment) -> some View {
        let leading = matchup.isLeading(franchise.id)
        let progress = GameProgress.of(franchise, players: session.players, games: session.games)
        return VStack(alignment: alignment, spacing: 2) {
            HStack(spacing: 8) {
                Text(session.franchiseName(franchise.id))
                    .font(.title3.weight(.semibold))
                    .lineLimit(1)
                if franchise.id == session.franchiseID {
                    Text("YOU")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 4))
                }
            }
            Text(franchise.score, format: .number.precision(.fractionLength(2)))
                .font(.system(size: 44, weight: .bold).monospacedDigit())
                .foregroundStyle(leading ? Color.primary : Color.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(progress.summary)
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: Alignment(horizontal: alignment, vertical: .center))
        .accessibilityElement(children: .combine)
    }

    /// "up 0.10" or "down 0.10" when it's my matchup, "by 0.10" otherwise, or "tied".
    private var margin: String? {
        guard ordered.count == 2 else { return nil }
        let difference = ordered[0].score - ordered[1].score
        let amount = abs(difference).formatted(.number.precision(.fractionLength(2)))
        if difference == 0 { return "tied" }
        guard ordered[0].id == session.franchiseID else { return "by \(amount)" }
        return difference > 0 ? "up \(amount)" : "down \(amount)"
    }
}

private struct TeamColumn: View {
    @Environment(LiveSession.self) private var session
    let franchise: LiveScoring.Franchise
    @State private var showBench = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("\(session.franchiseName(franchise.id)) · starters")
                .font(.callout.weight(.semibold))
                .foregroundStyle(.secondary)
                .lineLimit(1)

            Divider()
            PlayerTable(players: sorted(franchise.starters))

            DisclosureGroup("Bench (\(franchise.bench.count))", isExpanded: $showBench) {
                PlayerTable(players: sorted(franchise.bench))
                    .opacity(0.75)
            }
            .font(.callout)
        }
        .padding(12)
        .themedCard(cornerRadius: 8)
        .frame(maxWidth: .infinity)
    }

    /// Position, then name, then ID: MFL reorders its list as scores change, so anything less
    /// than a total order makes rows within a position jump around.
    private func sorted(_ scores: [LiveScoring.PlayerScore]) -> [LiveScoring.PlayerScore] {
        scores.sorted { a, b in
            let (rankA, rankB) = (positionRank(a), positionRank(b))
            if rankA != rankB { return rankA < rankB }
            let (nameA, nameB) = (session.player(a.id)?.name ?? "", session.player(b.id)?.name ?? "")
            if nameA != nameB { return nameA.localizedStandardCompare(nameB) == .orderedAscending }
            return a.id < b.id
        }
    }

    private func positionRank(_ score: LiveScoring.PlayerScore) -> Int {
        let order = ["QB", "RB", "WR", "TE", "PK", "Def"]
        return order.firstIndex(of: session.player(score.id)?.position ?? "") ?? order.count
    }
}

private struct PlayerTable: View {
    @Environment(LiveSession.self) private var session
    let players: [LiveScoring.PlayerScore]

    var body: some View {
        // Name, then team or NFL score and game status, then points by scoring category,
        // each on its own line so names get the full width.
        VStack(alignment: .leading, spacing: 8) {
            ForEach(players, id: \.id) { score in
                let player = session.player(score.id)
                let game = player.flatMap { session.game(for: $0.team) }
                HStack(alignment: .center, spacing: 10) {
                    if session.showHeadshots {
                        AvatarColumn(player: player, game: game)
                    } else {
                        Text(player?.position ?? "")
                            .font(.caption.bold())
                            .foregroundStyle(.secondary)
                            .frame(width: 30, alignment: .leading)
                    }
                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 4) {
                            if let player {
                                PlayerName(player: player)
                            } else {
                                Text("Player \(score.id)").lineLimit(1)
                            }
                            // With headshots, the ring around the picture says this instead.
                            if !session.showHeadshots, let player, let game, game.phase == .live, game.possessionTeam == player.team {
                                Image(systemName: "football.fill")
                                    .font(.caption2)
                                    .foregroundStyle(game.inRedZone ? .red : .brown)
                                    .help(game.inRedZone ? "In the red zone" : "Has the ball")
                            }
                        }
                        HStack(spacing: 6) {
                            if let player, let game, game.phase != .scheduled {
                                GameScoreText(game: game, team: player.team)
                            } else {
                                Text(player?.team.code ?? "")
                                    .foregroundStyle(.secondary)
                            }
                            GameStatusText(game: game, secondsRemaining: score.gameSecondsRemaining)
                        }
                        .font(.caption)
                        BreakdownText(lines: session.breakdowns[score.id].filter { $0.points != 0 })
                        // Only while this player's side of the ball is on the field.
                        if let player, let game, game.field != nil, game.isOnField(player) {
                            FieldStripView(game: game, style: .compact)
                                .padding(.top, 3)
                        }
                    }
                    Spacer(minLength: 8)
                    Text(score.score, format: .number.precision(.fractionLength(2)))
                        .monospacedDigit()
                }
            }
        }
    }
}

/// A fixed 40-point column: the ringed headshot with the jersey number, and the position
/// below it.
private struct AvatarColumn: View {
    @Environment(LiveSession.self) private var session
    @Environment(\.colorScheme) private var colorScheme
    let player: FantasyPlayer?
    let game: GameState?

    var body: some View {
        VStack(spacing: 3) {
            if let player {
                let ring = RingState.of(game: game, team: player.team)
                PlayerAvatar(player: player, ring: ring, teamColor: teamColor(player),
                             jersey: session.showJerseyNumbers ? player.jersey : nil)
                    .help(ring.description.map { $0.prefix(1).uppercased() + $0.dropFirst() } ?? "")
                    .accessibilityElement()
                    .accessibilityLabel([player.displayName, ring.description].compactMap { $0 }.joined(separator: ", "))
            } else {
                Circle().fill(.quaternary).frame(width: 36, height: 36)
            }
            Text(player?.position ?? "")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(width: 40)
    }

    /// The team's ESPN color. In dark mode a very dark one (navies, the Raiders' black) would
    /// disappear, so it's lightened. Not swapped for the alternate color: Buffalo's is red,
    /// which would read as the red zone.
    private func teamColor(_ player: FantasyPlayer) -> Color? {
        guard let side = game?.side(for: player.team), let main = side.colorHex.flatMap(RGB.init(hex:)) else { return nil }
        guard colorScheme == .dark, main.luminance < 0.06 else { return Color(red: main.red, green: main.green, blue: main.blue) }
        func lighten(_ c: Double) -> Double { c + (1 - c) * 0.4 }
        return Color(red: lighten(main.red), green: lighten(main.green), blue: lighten(main.blue))
    }
}

/// The player's name, jersey number and injury badge. The name opens recent news (or, for
/// team defenses, which ESPN has no news for, just the injury status when there is one).
private struct PlayerName: View {
    @Environment(LiveSession.self) private var session
    let player: FantasyPlayer
    @State private var showNews = false
    @State private var hovering = false

    var body: some View {
        let status = session.status(for: player)
        HStack(spacing: 4) {
            if player.espnID != nil || !status.isEmpty {
                Button { showNews = true } label: { name(status) }
                    .buttonStyle(.plain)
                    .onHover { inside in
                        hovering = inside
                        if inside { NSCursor.pointingHand.push() } else { NSCursor.pop() }
                    }
                    .onDisappear { if hovering { NSCursor.pop(); hovering = false } }
                    .popover(isPresented: $showNews, arrowEdge: .bottom) {
                        PlayerNewsView(player: player)
                    }
            } else {
                name(status)
            }
            // With headshots on, the number is on the avatar's badge instead.
            if session.showJerseyNumbers, !session.showHeadshots, let jersey = player.jersey, !jersey.isEmpty {
                Text("#\(jersey)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            InjuryBadge(status: status)
        }
    }

    private func name(_ status: PlayerStatus) -> some View {
        Text(player.displayName)
            .lineLimit(1)
            .underline(hovering)
            .foregroundStyle(status.changedInGame ? Color.red : Color.primary)
    }
}

/// "Q" / "O" / "IR" in a small capsule, or a cross when there's only a play-by-play note.
struct InjuryBadge: View {
    let status: PlayerStatus

    var body: some View {
        if let report = status.report {
            Text(report.code)
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(.white)
                .padding(.horizontal, 4)
                .padding(.vertical, 1)
                .background(Self.color(report.code), in: RoundedRectangle(cornerRadius: 3))
                .help([report.summary, status.note].compactMap { $0 }.joined(separator: "\n"))
        } else if let note = status.note {
            Image(systemName: "cross.case.fill")
                .font(.caption2)
                .foregroundStyle(status.changedInGame ? .red : .orange)
                .help(note)
        }
    }

    /// Orange for "might play", red for "won't".
    static func color(_ code: String) -> Color {
        ["Q", "P", "DTD"].contains(code) ? .orange : .red
    }
}

/// "BUF 17, MIA 10", away team first, with the player's team emphasized.
private struct GameScoreText: View {
    let game: GameState
    let team: NFLTeam

    var body: some View {
        HStack(spacing: 0) {
            side(game.away)
            Text(", ").foregroundStyle(.secondary)
            side(game.home)
        }
        .font(.caption.monospacedDigit())
        .lineLimit(1)
    }

    private func side(_ side: GameState.Side) -> some View {
        Text("\(side.team.code) \(side.score)")
            .foregroundStyle(side.team == team ? Color.primary : Color.secondary)
            .fontWeight(side.team == team ? .semibold : .regular)
    }
}

/// "159 Passing Yards 7.95 · 1 Passing TDs 4.00", wrapping as needed.
private struct BreakdownText: View {
    let lines: [ScoringBreakdowns.Line]

    var body: some View {
        if !lines.isEmpty {
            lines.enumerated().reduce(Text("")) { text, item in
                let (index, line) = item
                let points = line.points.formatted(.number.precision(.fractionLength(2)))
                return text
                    + Text(index == 0 ? "" : "  ·  ")
                    // Non-breaking spaces, so lines wrap between items, not inside one.
                    + Text("\(line.count) \(line.category) ".replacingOccurrences(of: " ", with: "\u{00A0}"))
                    + Text(points).foregroundColor(line.points < 0 ? .red : .primary).monospacedDigit()
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct GameStatusText: View {
    let game: GameState?
    let secondsRemaining: Int

    var body: some View {
        Group {
            if let game {
                Text(game.statusText)
                    .foregroundStyle(game.phase == .live ? Color.green : Color.secondary)
            } else {
                Text(secondsRemaining == 0 ? "Bye" : "—").foregroundStyle(.secondary)
            }
        }
        .font(.caption.monospacedDigit())
        .lineLimit(1)
    }
}
