import Foundation
import Testing
@testable import GameAnnouncerCore

/// Plays and players from the 2026-W08 recordings, valued with league 10479's rules.
enum W08 {
    static let t0 = Date(timeIntervalSince1970: 1_793_556_000)

    static func side(_ id: String, _ code: String, _ location: String, _ nickname: String) -> GameState.Side {
        GameState.Side(espnID: id, team: NFLTeam(mfl: code), location: location, nickname: nickname, score: 0)
    }

    static let indAtJax = GameState(id: "401873028", away: side("11", "IND", "Indianapolis", "Colts"),
                                     home: side("30", "JAC", "Jacksonville", "Jaguars"),
                                     phase: .live, period: 2, clock: "5:00", possessionESPNID: nil, inRedZone: false)
    static let lvAtNyj = GameState(id: "401873029", away: side("13", "LVR", "Las Vegas", "Raiders"),
                                    home: side("20", "NYJ", "New York", "Jets"),
                                    phase: .live, period: 4, clock: "5:00", possessionESPNID: nil, inRedZone: false)
    static let tenAtCin = GameState(id: "401873031", away: side("10", "TEN", "Tennessee", "Titans"),
                                     home: side("4", "CIN", "Cincinnati", "Bengals"),
                                     phase: .live, period: 3, clock: "5:00", possessionESPNID: nil, inRedZone: false)
    static let tbAtAtl = GameState(id: "401873025", away: side("27", "TBB", "Tampa Bay", "Buccaneers"),
                                    home: side("1", "ATL", "Atlanta", "Falcons"),
                                    phase: .live, period: 2, clock: "5:00", possessionESPNID: nil, inRedZone: false)

    static let tuten = FantasyPlayer(id: "17052", name: "Tuten, Bhayshul", position: "RB", team: NFLTeam(mfl: "JAC"))
    static let lawrence = FantasyPlayer(id: "15237", name: "Lawrence, Trevor", position: "QB", team: NFLTeam(mfl: "JAC"))
    static let briThomas = FantasyPlayer(id: "16618", name: "Thomas Jr., Brian", position: "WR", team: NFLTeam(mfl: "JAC"))
    static let bryThomas = FantasyPlayer(id: "17764", name: "Thomas Jr., Bryan", position: "DE", team: NFLTeam(mfl: "JAC"))
    static let jaguars = FantasyPlayer(id: "0509", name: "Jaguars, Jacksonville", position: "Def", team: NFLTeam(mfl: "JAC"))
    static let colts = FantasyPlayer(id: "0502", name: "Colts, Indianapolis", position: "Def", team: NFLTeam(mfl: "IND"))
    static let higgins = FantasyPlayer(id: "14835", name: "Higgins, Tee", position: "WR", team: NFLTeam(mfl: "CIN"))
    static let burrow = FantasyPlayer(id: "14777", name: "Burrow, Joe", position: "QB", team: NFLTeam(mfl: "CIN"))
    static let bowers = FantasyPlayer(id: "16641", name: "Bowers, Brock", position: "TE", team: NFLTeam(mfl: "LVR"))
    static let jeanty = FantasyPlayer(id: "17042", name: "Jeanty, Ashton", position: "RB", team: NFLTeam(mfl: "LVR"))
    static let cousins = FantasyPlayer(id: "10700", name: "Cousins, Kirk", position: "QB", team: NFLTeam(mfl: "LVR"))
    static let irving = FantasyPlayer(id: "16598", name: "Irving, Bucky", position: "RB", team: NFLTeam(mfl: "TBB"))
    static let javonte = FantasyPlayer(id: "15256", name: "Williams, Javonte", position: "RB", team: NFLTeam(mfl: "DAL"))
    static let jameson = FantasyPlayer(id: "15756", name: "Williams, Jameson", position: "WR", team: NFLTeam(mfl: "DET"))

    static let database = PlayerDatabase(players: [tuten, lawrence, briThomas, bryThomas, jaguars, colts, higgins, burrow,
                                                    bowers, jeanty, cousins, irving, javonte, jameson])

    static func valuer(mine: [FantasyPlayer], theirs: [FantasyPlayer] = [], threshold: Double = 5) throws -> PlayValuer {
        PlayValuer(rules: try leagueRules(), myStarters: mine, opponentStarters: theirs,
                   names: PlayerNames(database), threshold: threshold)
    }

    static func play(_ id: String, _ kind: PlayKind, _ text: String, offense: String, away: Int = 0, home: Int = 0,
                      at: Date = t0) -> Play {
        Play(id: id, sequence: Int(id.suffix(4)) ?? 0, kind: kind, text: text, awayScore: away, homeScore: home,
             offenseTeamID: offense, wallclock: at)
    }

    static let tutenTD = play("4018730281838", .touchdown,
                               "B.Tuten right tackle for 39 yards, TOUCHDOWN. C.Little extra point is GOOD, Center-R.Matiscik, Holder-L.Cooke.",
                               offense: "30", home: 21)
    static let higginsTD = play("4018730312562", .touchdown,
                                 "(Shotgun) J.Burrow pass deep right to T.Higgins for 17 yards, TOUCHDOWN. E.McPherson extra point is GOOD, Center-W.Wagner, Holder-R.Rehkow.",
                                 offense: "4", away: 13, home: 21)
    static let bowersTD = play("4018730292415", .touchdown,
                                "K.Cousins pass short middle to B.Bowers for 2 yards, TOUCHDOWN. M.Gay extra point is GOOD, Center-A.Ward, Holder-A.Cole.",
                                offense: "13", away: 21, home: 23)
    static let jeantyCatch = play("4018730293145", .other,
                                   "(Shotgun) K.Cousins pass short left to A.Jeanty to NYJ 13 for 45 yards (J.Sherwood; M.Fitzpatrick).",
                                   offense: "13", away: 28, home: 30)
    static let irvingRun = play("4018730252364", .other, "(Shotgun) B.Irving left end to ATL 35 for 46 yards (C.Henderson).",
                                 offense: "27", home: 9)
    static let boerkircherTD = play("4018730281428", .touchdown,
                                     "T.Lawrence pass deep left to N.Boerkircher for 31 yards, TOUCHDOWN. C.Little extra point is GOOD, Center-R.Matiscik, Holder-L.Cooke.",
                                     offense: "30", home: 14)
    static let pickSix = play("4018730282125", .touchdown,
                               "(Shotgun) D.Jones pass short left intended for T.Warren INTERCEPTED by R.Lane [R.Orhorhoro] at JAX 8. R.Lane for 92 yards, TOUCHDOWN. C.Little extra point is GOOD, Center-R.Matiscik, Holder-L.Cooke.",
                               offense: "11", home: 28)
}
