import Foundation
import GameAnnouncerCore

/// A fictional league on a busy Sunday afternoon, for screenshots and trying the app
/// without an MFL league: `GameAnnouncer -demo YES`. Fantasy teams and players are made
/// up; the NFL teams are real because the NFL Games tab is built around them.
@MainActor
enum DemoData {
    static let myFranchise = "0001"

    /// Sunday 3:12 PM, so the early games are late and the afternoon games are on.
    static let now: Date = {
        let today = Calendar.current.startOfDay(for: .now)
        return Calendar.current.date(bySettingHour: 15, minute: 12, second: 4, of: today) ?? .now
    }()

    private static func at(_ hour: Int, _ minute: Int) -> Date {
        Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: now) ?? now
    }

    // MARK: League

    static let league = FantasyLeague(name: "Sunday Showdown League", franchises: [
        .init(id: "0001", name: "Gridiron Gurus"),
        .init(id: "0002", name: "Blitz Brigade"),
        .init(id: "0003", name: "End Zone Express"),
        .init(id: "0004", name: "Fourth & Long"),
        .init(id: "0005", name: "Hail Mary Heroes"),
        .init(id: "0006", name: "Pigskin Pirates"),
        .init(id: "0007", name: "Red Zone Rebels"),
        .init(id: "0008", name: "The Audibles"),
        .init(id: "0009", name: "Two-Minute Drill"),
        .init(id: "0010", name: "Pick Six Posse"),
        .init(id: "0011", name: "Sack Masters"),
        .init(id: "0012", name: "Hang Time"),
    ])

    // MARK: Players

    private static func player(_ id: String, _ name: String, _ position: String, _ team: String,
                               _ jersey: String? = nil) -> FantasyPlayer {
        // Only individual players have a jersey, and only they have news to click through to.
        FantasyPlayer(id: id, name: name, position: position, team: NFLTeam(mfl: team),
                      jersey: jersey, espnID: jersey == nil ? nil : "demo-\(id)")
    }

    static let players = PlayerDatabase(players: [
        // Gridiron Gurus
        player("D01", "Brooks, Tyler", "QB", "BUF", "8"),
        player("D02", "Hale, Marcus", "RB", "PHI", "26"),
        player("D03", "Rivers, Dante", "RB", "KCC", "22"),
        player("D04", "Pierce, Jalen", "WR", "SFO", "11"),
        player("D05", "Whitaker, Cole", "WR", "DET", "84"),
        player("D06", "Lyons, Andre", "WR", "LAR", "17"),
        player("D07", "Kessler, Noah", "TE", "CIN", "88"),
        player("D08", "Ortiz, Sam", "PK", "BUF", "3"),
        player("D09", "Seahawks, Seattle", "Def", "SEA"),
        player("D10", "Marsh, Evan", "QB", "NYJ", "14"),
        player("D11", "Grant, Isaiah", "RB", "HOU", "28"),
        player("D12", "Barrett, Leo", "WR", "CHI", "13"),
        player("D13", "Callahan, Reid", "TE", "MIN", "86"),
        // Blitz Brigade
        player("D21", "Dunn, Caleb", "QB", "MIA", "9"),
        player("D22", "Vance, Jordan", "RB", "DAL", "20"),
        player("D23", "Foster, Malik", "RB", "SEA", "32"),
        player("D24", "Sutton, Trey", "WR", "DEN", "15"),
        player("D25", "Cole, Darius", "WR", "GBP", "80"),
        player("D26", "Ellis, Rashad", "WR", "ARI", "19"),
        player("D27", "Pratt, Owen", "TE", "BAL", "85"),
        player("D28", "Navarro, Luis", "PK", "DAL", "4"),
        player("D29", "Chiefs, Kansas City", "Def", "KCC"),
        player("D30", "Holt, Gavin", "QB", "JAC", "7"),
        player("D31", "Mercer, Ty", "RB", "NEP", "34"),
        player("D32", "Quinn, Elias", "WR", "MIN", "18"),
        // Unrostered, but named in plays
        player("D40", "Grady, Thomas", "QB", "SFO", "12"),
        player("D41", "Monroe, Kendrick", "CB", "SEA", "24"),
        player("D42", "Okafor, Victor", "DE", "BUF", "97"),
        player("D43", "Reyes, Mateo", "QB", "PHI", "5"),
        player("D44", "Lindqvist, Erik", "LB", "DAL", "54"),
        player("D45", "Bishop, Wade", "QB", "ARI", "1"),
    ])

    // MARK: Fantasy scoring

    private static func score(_ id: String, _ points: Double, starter: Bool = true, remaining: Int) -> LiveScoring.PlayerScore {
        LiveScoring.PlayerScore(id: id, score: points, isStarter: starter, gameSecondsRemaining: remaining)
    }

    private static func team(_ id: String, _ points: Double, home: Bool, yet: Int, playing: Int,
                             _ players: [LiveScoring.PlayerScore] = []) -> LiveScoring.Franchise {
        LiveScoring.Franchise(id: id, score: points, isHome: home, playersYetToPlay: yet,
                              playersCurrentlyPlaying: playing, players: players)
    }

    static let liveScoring = LiveScoring(matchups: [
        LiveScoring.Matchup(franchises: [
            team("0002", 96.60, home: false, yet: 1, playing: 5, [
                score("D21", 15.60, remaining: 1200), score("D22", 19.70, remaining: 2400),
                score("D23", 22.10, remaining: 600), score("D24", 12.40, remaining: 0),
                score("D25", 8.60, remaining: 1800), score("D26", 4.20, remaining: 3000),
                score("D27", 0, remaining: 3600), score("D28", 5.00, remaining: 2400),
                score("D29", 9.00, remaining: 0),
                score("D30", 0, starter: false, remaining: 3600), score("D31", 13.80, starter: false, remaining: 0),
                score("D32", 0, starter: false, remaining: 3600),
            ]),
            team("0001", 96.70, home: true, yet: 1, playing: 6, [
                score("D01", 21.40, remaining: 1200), score("D02", 14.20, remaining: 2400),
                score("D03", 18.90, remaining: 0), score("D04", 16.30, remaining: 600),
                score("D05", 9.80, remaining: 1800), score("D06", 3.10, remaining: 3000),
                score("D07", 0, remaining: 3600), score("D08", 7.00, remaining: 1200),
                score("D09", 6.00, remaining: 600),
                score("D10", 11.20, starter: false, remaining: 0), score("D11", 0, starter: false, remaining: 3600),
                score("D12", 0, starter: false, remaining: 3600), score("D13", 0, starter: false, remaining: 3600),
            ]),
        ]),
        LiveScoring.Matchup(franchises: [team("0003", 88.45, home: false, yet: 2, playing: 3),
                                         team("0004", 102.30, home: true, yet: 0, playing: 4)]),
        LiveScoring.Matchup(franchises: [team("0005", 71.20, home: false, yet: 3, playing: 2),
                                         team("0006", 64.85, home: true, yet: 2, playing: 4)]),
        LiveScoring.Matchup(franchises: [team("0007", 110.15, home: false, yet: 0, playing: 2),
                                         team("0008", 79.40, home: true, yet: 1, playing: 5)]),
        LiveScoring.Matchup(franchises: [team("0009", 58.90, home: false, yet: 4, playing: 3),
                                         team("0010", 83.75, home: true, yet: 2, playing: 2)]),
        LiveScoring.Matchup(franchises: [team("0011", 92.05, home: false, yet: 1, playing: 4),
                                         team("0012", 90.60, home: true, yet: 1, playing: 3)]),
    ])

    // MARK: Points by scoring category (each player's lines add up to their score above)

    static let breakdowns: ScoringBreakdowns = {
        func lines(_ items: [(String, String, Double)]) -> [ScoringBreakdowns.Line] {
            items.map { ScoringBreakdowns.Line(category: $0.1, count: $0.0, points: $0.2) }
        }
        let rec = "Receptions", recYds = "Receiving Yards", rushYds = "Rushing Yards", rushTD = "Rushing TDs"
        let passYds = "Passing Yards", passTD = "Passing TDs", int = "Interceptions", xp = "Extra Points"
        return ScoringBreakdowns(byPlayer: [
            "D01": lines([("235", passYds, 9.40), ("2", passTD, 8.00), ("1", rushTD, 6.00), ("1", int, -2.00)]),
            "D02": lines([("62", rushYds, 6.20), ("3", rec, 3.00), ("50", recYds, 5.00)]),
            "D03": lines([("1", rushTD, 6.00), ("89", rushYds, 8.90), ("2", rec, 2.00), ("20", recYds, 2.00)]),
            "D04": lines([("6", rec, 6.00), ("103", recYds, 10.30)]),
            "D05": lines([("4", rec, 4.00), ("58", recYds, 5.80)]),
            "D06": lines([("2", rec, 2.00), ("11", recYds, 1.10)]),
            "D08": lines([("1", "Field Goals 50+ Yards", 5.00), ("2", xp, 2.00)]),
            "D09": lines([("1", "Defensive TDs", 6.00), ("1", int, 2.00), ("21", "Total Points Allowed", -2.00)]),
            "D10": lines([("230", passYds, 9.20), ("1", passTD, 4.00), ("1", int, -2.00)]),
            "D21": lines([("190", passYds, 7.60), ("2", passTD, 8.00)]),
            "D22": lines([("1", rushTD, 6.00), ("77", rushYds, 7.70), ("4", rec, 4.00), ("20", recYds, 2.00)]),
            "D23": lines([("2", rushTD, 12.00), ("101", rushYds, 10.10)]),
            "D24": lines([("5", rec, 5.00), ("74", recYds, 7.40)]),
            "D25": lines([("3", rec, 3.00), ("56", recYds, 5.60)]),
            "D26": lines([("2", rec, 2.00), ("22", recYds, 2.20)]),
            "D28": lines([("1", "Field Goals 40-49 Yards", 4.00), ("1", xp, 1.00)]),
            "D29": lines([("3", "Sacks", 3.00), ("1", "Fumbles Recovered", 2.00), ("20", "Total Points Allowed", 4.00)]),
            "D31": lines([("1", rushTD, 6.00), ("48", rushYds, 4.80), ("3", rec, 3.00)]),
        ])
    }()

    // MARK: Injuries and news

    /// A few designations from before kickoff, one that changed at halftime, and a player
    /// hurt on a play who hasn't come back.
    static var injuries: InjuryTracker {
        var tracker = InjuryTracker()
        var reports = [
            "D06": InjuryReport(status: "Questionable", details: "Ankle"),
            "D25": InjuryReport(status: "Questionable", details: "Hamstring"),
            "D27": InjuryReport(status: "Doubtful", details: "Knee"),
            "D11": InjuryReport(status: "Out", details: "Hamstring"),
        ]
        tracker.ingest(mfl: reports) { _ in true }
        reports["D05"] = InjuryReport(status: "Questionable", details: "Shoulder")
        tracker.ingest(mfl: reports) { _ in true }
        tracker.ingest(plays: [
            Play(id: "demo-injury", sequence: 1, kind: .other,
                 text: "M.Reyes pass short right to M.Hale to DAL 41 for 6 yards (E.Lindqvist). PHI-M.Hale was injured during the play.",
                 period: 2, clock: "3:05"),
        ], gameID: philadelphiaDallas.id)
        return tracker
    }

    static func news(for player: FantasyPlayer) -> [PlayerNewsItem] {
        let last = player.name.split(separator: ",").first.map(String.init) ?? player.name
        var items: [PlayerNewsItem] = []
        let status = injuries.status(for: player, gameID: games.first { $0.teams.contains(player.team) }?.id)
        if status.changedInGame {
            items.append(PlayerNewsItem(
                id: "\(player.id)-injury", headline: "\(last) is questionable to return to Sunday's game.",
                body: "\(last) headed to the medical tent after taking a hit and was later seen jogging on the sideline. Consider him day-to-day until the team says more.",
                published: now.addingTimeInterval(-240), source: "Rotowire"))
        } else if let report = status.report {
            items.append(PlayerNewsItem(
                id: "\(player.id)-report", headline: "\(last) (\(report.details?.lowercased() ?? "undisclosed")) is listed as \(report.status.lowercased()) for Sunday.",
                body: "\(last) was limited in practice all week. A decision is expected closer to kickoff.",
                published: now.addingTimeInterval(-26 * 3600), source: "Rotowire"))
        }
        items.append(PlayerNewsItem(
            id: "\(player.id)-recap", headline: "\(last) turned in a steady performance in last week's win.",
            body: "He has been a reliable weekly starter and remains one for this matchup.",
            published: now.addingTimeInterval(-7 * 86_400), source: "Rotowire"))
        return items
    }

    // MARK: NFL games

    private static func side(_ id: String, _ code: String, _ location: String, _ nickname: String, _ score: Int) -> GameState.Side {
        let look = teamLooks[code]
        return GameState.Side(espnID: id, team: NFLTeam(mfl: code), location: location, nickname: nickname, score: score,
                              colorHex: look?.color, alternateColorHex: look?.alternate, record: look?.record)
    }

    /// ESPN's team colors (real) and season records (made up).
    private static let teamLooks: [String: (color: String, alternate: String, record: String)] = [
        "BUF": ("00338d", "d50a0a", "6-1"), "MIA": ("008e97", "fc4c02", "3-4"),
        "PHI": ("06424d", "000000", "5-2"), "DAL": ("002a5c", "b0b7bc", "4-3"),
        "KCC": ("e31837", "ffb612", "6-1"), "DEN": ("0a2343", "fc4c02", "3-4"),
        "SFO": ("aa0000", "b3995d", "4-3"), "SEA": ("002a5c", "69be28", "5-2"),
        "DET": ("0076b6", "bbbbbb", "5-2"), "GBP": ("204e32", "ffb612", "4-3"),
        "LAR": ("003594", "ffd100", "3-4"), "ARI": ("a40227", "ffffff", "4-3"),
        "NYJ": ("115740", "ffffff", "2-5"), "NEP": ("002a5c", "c60c30", "4-3"),
        "HOU": ("021018", "eb0028", "4-3"), "JAC": ("007487", "d7a22a", "5-2"),
        "CIN": ("fb4f14", "000000", "4-3"), "BAL": ("29126f", "000000", "4-3"),
        "CHI": ("0b1c3a", "e64100", "5-2"), "MIN": ("4f2683", "ffc62f", "6-1"),
    ]

    static let buffaloMiami = GameState(
        id: "G1", away: side("2", "BUF", "Buffalo", "Bills", 17), home: side("15", "MIA", "Miami", "Dolphins", 10),
        phase: .live, period: 3, clock: "4:12", possessionESPNID: "2", inRedZone: true,
        field: FieldSituation(yardLine: 5, down: 2, distance: 5, downDistanceText: "2nd & Goal at MIA 5", possessionText: "MIA 5",
                              lastPlayText: "(Shotgun) T.Brooks scrambles right end pushed ob at MIA 5 for 14 yards."),
        broadcast: "CBS")
    static let philadelphiaDallas = GameState(
        id: "G2", away: side("21", "PHI", "Philadelphia", "Eagles", 14), home: side("6", "DAL", "Dallas", "Cowboys", 17),
        phase: .live, period: 2, clock: "1:48", possessionESPNID: "6", inRedZone: false,
        field: FieldSituation(yardLine: 38, down: 1, distance: 10, downDistanceText: "1st & 10 at DAL 38", possessionText: "DAL 38",
                              lastPlayText: "M.Reyes pass short right to M.Hale to DAL 41 for 6 yards (E.Lindqvist). FUMBLES (E.Lindqvist), RECOVERED by DAL-E.Lindqvist at DAL 40. E.Lindqvist to DAL 38 for -2 yards."),
        broadcast: "FOX")
    static let kansasCityDenver = GameState(
        id: "G3", away: side("12", "KCC", "Kansas City", "Chiefs", 27), home: side("7", "DEN", "Denver", "Broncos", 20),
        phase: .final, period: 4, clock: "0:00", possessionESPNID: nil, inRedZone: false, broadcast: "CBS")
    static let sanFranciscoSeattle = GameState(
        id: "G4", away: side("25", "SFO", "San Francisco", "49ers", 21), home: side("26", "SEA", "Seattle", "Seahawks", 31),
        phase: .live, period: 4, clock: "8:31", possessionESPNID: "25", inRedZone: false,
        field: FieldSituation(yardLine: 38, down: 3, distance: 6, downDistanceText: "3rd & 6 at SEA 38", possessionText: "SEA 38",
                              lastPlayText: "(Shotgun) T.Grady pass short left to J.Pierce to SEA 38 for 4 yards (K.Monroe)."),
        broadcast: "FOX")
    static let detroitGreenBay = GameState(
        id: "G5", away: side("8", "DET", "Detroit", "Lions", 13), home: side("9", "GBP", "Green Bay", "Packers", 10),
        phase: .halftime, period: 2, clock: "0:00", possessionESPNID: nil, inRedZone: false,
        // Stale, as ESPN leaves it at halftime: no possession, and the strip isn't drawn.
        field: FieldSituation(yardLine: 65, down: 1, distance: 10, downDistanceText: "1st & 10 at DET 35", possessionText: "DET 35"),
        broadcast: "CBS")
    static let ramsArizona = GameState(
        id: "G6", away: side("14", "LAR", "Los Angeles", "Rams", 3), home: side("22", "ARI", "Arizona", "Cardinals", 0),
        phase: .live, period: 1, clock: "9:02", possessionESPNID: "22", inRedZone: true,
        field: FieldSituation(yardLine: 86, down: 1, distance: 10, downDistanceText: "1st & 10 at LAR 14", possessionText: "LAR 14",
                              lastPlayText: "(Shotgun) W.Bishop pass deep right to R.Ellis to LAR 14 for 22 yards."),
        broadcast: "FOX")
    static let jetsNewEngland = GameState(
        id: "G7", away: side("20", "NYJ", "New York", "Jets", 16), home: side("17", "NEP", "New England", "Patriots", 19),
        phase: .final, period: 4, clock: "0:00", possessionESPNID: nil, inRedZone: false, broadcast: "CBS")

    static let games: [GameState] = [
        kansasCityDenver, jetsNewEngland, buffaloMiami, philadelphiaDallas, sanFranciscoSeattle, detroitGreenBay, ramsArizona,
        GameState(id: "G8", away: side("34", "HOU", "Houston", "Texans", 0), home: side("30", "JAC", "Jacksonville", "Jaguars", 0),
                  phase: .scheduled, period: 0, clock: "", possessionESPNID: nil, inRedZone: false, kickoff: at(16, 5)),
        GameState(id: "G9", away: side("4", "CIN", "Cincinnati", "Bengals", 0), home: side("33", "BAL", "Baltimore", "Ravens", 0),
                  phase: .scheduled, period: 0, clock: "", possessionESPNID: nil, inRedZone: false, kickoff: at(16, 25)),
        GameState(id: "G10", away: side("3", "CHI", "Chicago", "Bears", 0), home: side("16", "MIN", "Minnesota", "Vikings", 0),
                  phase: .scheduled, period: 0, clock: "", possessionESPNID: nil, inRedZone: false, kickoff: at(20, 20)),
    ]

    // MARK: Play log (oldest first)

    private static func event(_ kind: GameEvent.Kind, _ game: GameState, team: GameState.Side?, offense: String? = nil,
                              text: String = "", away: Int, home: Int, at time: Date,
                              impacts: [FantasyImpact] = []) -> GameEvent {
        let play = text.isEmpty ? nil : Play(id: UUID().uuidString, sequence: 0, kind: .other, text: text,
                                             awayScore: away, homeScore: home, offenseTeamID: offense)
        return GameEvent(kind: kind, game: game, team: team, play: play, awayScore: away, homeScore: home, observedAt: time,
                         impacts: impacts)
    }

    /// What a play was worth to a demo starter, as `PlayValuer` would put it with the demo
    /// league's (made-up) rules: 0.1 a rushing or receiving yard, 1 a catch, 6 a touchdown.
    private static func worth(_ id: String, mine: Bool, _ points: Double, _ role: PlayStats.Role,
                              yards: Int, passer: String? = nil) -> FantasyImpact {
        FantasyImpact(player: players.players[id]!, isMine: mine, points: points, role: role, yards: yards, passer: passer)
    }

    static var events: [GameEvent] {
        let bufMia = buffaloMiami, phiDal = philadelphiaDallas, kcDen = kansasCityDenver
        let sfSea = sanFranciscoSeattle, detGb = detroitGreenBay, larAri = ramsArizona
        return [
            event(.touchdown, kcDen, team: kcDen.away, offense: "12", text: "Dante Rivers 4 Yd Rush (Harrison Butler Kick)",
                  away: 24, home: 20, at: at(14, 41)),
            event(.final, jetsNewEngland, team: nil, away: 16, home: 19, at: at(14, 52)),
            event(.final, kcDen, team: nil, away: 27, home: 20, at: at(14, 58)),
            event(.sack, bufMia, team: bufMia.away, offense: "15", text: "(Shotgun) C.Dunn sacked at MIA 30 for -7 yards (V.Okafor).",
                  away: 10, home: 10, at: at(15, 1)),
            event(.interception, sfSea, team: sfSea.home, offense: "25",
                  text: "(Shotgun) T.Grady pass short middle intended for J.Pierce INTERCEPTED by K.Monroe at SEA 22.",
                  away: 21, home: 24, at: at(15, 3)),
            event(.touchdown, sfSea, team: sfSea.home, offense: "25", text: "Kendrick Monroe 38 Yd Interception Return (Jason Kerr Kick)",
                  away: 21, home: 31, at: at(15, 4)),
            event(.bigPlay, sfSea, team: sfSea.away, offense: "25",
                  text: "(Shotgun) T.Grady pass deep right to J.Pierce to SEA 20 for 52 yards (K.Monroe).",
                  away: 21, home: 31, at: at(15, 5),
                  impacts: [worth("D04", mine: true, 6.2, .receiver, yards: 52, passer: "T.Grady")]),
            event(.bigPlay, phiDal, team: phiDal.home, offense: "6",
                  text: "J.Vance right end pushed ob at PHI 9 for 57 yards (E.Lindqvist).",
                  away: 14, home: 14, at: at(15, 5),
                  impacts: [worth("D22", mine: false, 5.7, .rusher, yards: 57)]),
            event(.fieldGoal, phiDal, team: phiDal.home, offense: "6", text: "Luis Navarro 44 Yd Field Goal",
                  away: 14, home: 17, at: at(15, 6)),
            event(.halftime, detGb, team: nil, away: 13, home: 10, at: at(15, 7)),
            event(.redZone, bufMia, team: bufMia.away, away: 17, home: 10, at: at(15, 8)),
            event(.touchdown, bufMia, team: bufMia.away, offense: "2", text: "Tyler Brooks 3 Yd Rush (Sam Ortiz Kick)",
                  away: 17, home: 10, at: at(15, 9), impacts: [worth("D01", mine: true, 6.3, .rusher, yards: 3)]),
            event(.fumbleLost, phiDal, team: phiDal.home, offense: "21",
                  text: "M.Reyes pass short right to M.Hale to DAL 41 for 6 yards (E.Lindqvist). FUMBLES (E.Lindqvist), RECOVERED by DAL-E.Lindqvist at DAL 40.",
                  away: 14, home: 17, at: at(15, 10)),
            event(.redZone, larAri, team: larAri.home, away: 3, home: 0, at: at(15, 11)),
        ]
    }
}
