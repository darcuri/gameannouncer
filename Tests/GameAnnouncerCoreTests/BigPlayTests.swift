import Foundation
import Testing
@testable import GameAnnouncerCore

// MARK: The differ

private func differ(_ valuer: PlayValuer?, games: [GameState]) -> EventDiffer {
    var differ = EventDiffer()
    differ.valuer = valuer
    _ = differ.ingest(scoreboard: games, at: W08.t0)
    return differ
}

@Test func ordinaryBigPlayBecomesABigPlayEvent() throws {
    var d = differ(try W08.valuer(mine: [W08.jeanty]), games: [W08.lvAtNyj])
    let events = d.ingest(plays: [W08.jeantyCatch], gameID: W08.lvAtNyj.id, at: W08.t0)
    #expect(events.map(\.kind) == [.bigPlay])
    #expect(events.first?.impacts.map(\.points) == [5.5])
    #expect(events.first?.team?.nickname == "Raiders")
    #expect(d.ingest(plays: [W08.jeantyCatch], gameID: W08.lvAtNyj.id, at: W08.t0 + 30).isEmpty, "never twice")
}

@Test func ordinaryPlaysUnderTheThresholdStayQuiet() throws {
    var d = differ(try W08.valuer(mine: [W08.irving]), games: [W08.tbAtAtl])
    #expect(d.ingest(plays: [W08.irvingRun], gameID: W08.tbAtAtl.id, at: W08.t0).isEmpty)
}

@Test func touchdownThatIsBigIsOneEventWithItsPoints() throws {
    var d = differ(try W08.valuer(mine: [W08.higgins], theirs: [W08.burrow]), games: [W08.tenAtCin])
    let events = d.ingest(plays: [W08.higginsTD], gameID: W08.tenAtCin.id, at: W08.t0)
    #expect(events.map(\.kind) == [.touchdown])
    #expect(events.first?.impacts.map(\.player) == [W08.higgins], "Burrow's 4.85 isn't over 5")
}

@Test func staleBigPlaysAreNotAnnounced() throws {
    var d = differ(try W08.valuer(mine: [W08.jeanty]), games: [W08.lvAtNyj])
    let old = Play(id: W08.jeantyCatch.id, sequence: 1, kind: .other, text: W08.jeantyCatch.text, offenseTeamID: "13",
                   wallclock: W08.t0 - 600)
    #expect(d.ingest(plays: [old], gameID: W08.lvAtNyj.id, at: W08.t0).isEmpty)
}

@Test func firstSightWithoutWallclockIsNotAnnounced() throws {
    var d = differ(try W08.valuer(mine: [W08.jeanty]), games: [W08.lvAtNyj])
    var catchPlay = W08.jeantyCatch
    catchPlay.wallclock = nil
    #expect(d.ingest(plays: [catchPlay], gameID: W08.lvAtNyj.id, at: W08.t0).isEmpty)
}

@Test func withoutAValuerNothingChanges() {
    var d = differ(nil, games: [W08.lvAtNyj, W08.tenAtCin])
    #expect(d.ingest(plays: [W08.jeantyCatch], gameID: W08.lvAtNyj.id, at: W08.t0).isEmpty)
    let touchdown = d.ingest(plays: [W08.higginsTD], gameID: W08.tenAtCin.id, at: W08.t0)
    #expect(touchdown.map(\.kind) == [.touchdown])
    #expect(touchdown.first?.impacts.isEmpty == true)
}

@Test func scoringPlaysAreValuedFromTheRawText() throws {
    // ESPN swaps a scoring play's text for its summary; the raw call is kept for valuing.
    var summary = W08.higginsTD
    summary.text = "Tee Higgins 17 Yd pass from Joe Burrow (Evan McPherson Kick)"
    summary.rawText = W08.higginsTD.text
    let v = try W08.valuer(mine: [W08.higgins])
    #expect(v.impacts(for: summary, in: W08.tenAtCin).map(\.points) == [8.7])
}

// MARK: Wording

private func event(_ kind: GameEvent.Kind, _ play: Play, _ game: GameState, impacts: [FantasyImpact],
                   tryPending: Bool = false) -> GameEvent {
    let team = game.side(espnID: play.offenseTeamID)
    return GameEvent(kind: kind, game: game, team: team, play: play, awayScore: play.awayScore,
                     homeScore: play.homeScore, observedAt: W08.t0, tryPending: tryPending, impacts: impacts)
}

@Test func touchdownCallAddsThePoints() throws {
    let v = try W08.valuer(mine: [W08.higgins])
    var summary = W08.higginsTD
    summary.text = "Tee Higgins 17 Yd pass from Joe Burrow (Evan McPherson Kick)"
    summary.rawText = W08.higginsTD.text
    let pending = event(.touchdown, summary, W08.tenAtCin, impacts: v.impacts(for: summary, in: W08.tenAtCin), tryPending: true)
    #expect(Announcement.text(for: pending)
            == "Touchdown, Cincinnati Bengals! Tee Higgins 17 yard pass from Joe Burrow. Worth 8.7 points for your Tee Higgins.")
    let scored = event(.touchdown, summary, W08.tenAtCin, impacts: pending.impacts)
    #expect(Announcement.text(for: scored)
            == "Touchdown, Cincinnati Bengals! Tee Higgins 17 yard pass from Joe Burrow. Worth 8.7 points for your Tee Higgins. Cincinnati Bengals lead 21 to 13.")
}

@Test func twoPlayersOverTheThresholdAreBothNamed() throws {
    let v = try W08.valuer(mine: [W08.higgins], theirs: [W08.burrow], threshold: 4.5)
    let e = event(.touchdown, W08.higginsTD, W08.tenAtCin, impacts: v.impacts(for: W08.higginsTD, in: W08.tenAtCin), tryPending: true)
    #expect(Announcement.text(for: e).hasSuffix("Worth 8.7 points for your Tee Higgins, 4.85 for their Joe Burrow."))
}

@Test func bigPlayCall() throws {
    let v = try W08.valuer(mine: [W08.jeanty], theirs: [W08.cousins])
    let e = event(.bigPlay, W08.jeantyCatch, W08.lvAtNyj, impacts: v.impacts(for: W08.jeantyCatch, in: W08.lvAtNyj))
    #expect(Announcement.text(for: e, names: PlayerNames(W08.database))
            == "Big play! Ashton Jeanty, 45 yard catch from Kirk Cousins, worth 5.5 points for your Ashton Jeanty.")
    #expect(Announcement.text(for: e, names: PlayerNames(W08.database), style: .hype)
            == "BIG PLAY! Ashton Jeanty, 45 yard catch from Kirk Cousins, worth 5.5 points for your Ashton Jeanty!")
    #expect(Announcement.text(for: e, names: PlayerNames(W08.database), style: .measured)
            == "Big play. Ashton Jeanty, 45 yard catch from Kirk Cousins, worth 5.5 points for your Ashton Jeanty.")
}

@Test func runsAndDefensesReadNaturally() throws {
    let run = event(.bigPlay, W08.irvingRun, W08.tbAtAtl,
                    impacts: [FantasyImpact(player: W08.irving, isMine: false, points: 4.6, role: .rusher, yards: 46)])
    #expect(Announcement.text(for: run) == "Big play! Bucky Irving, 46 yard run, worth 4.6 points for their Bucky Irving.")
    let v = try W08.valuer(mine: [], theirs: [W08.jaguars])
    let pick = event(.touchdown, W08.pickSix, W08.indAtJax, impacts: v.impacts(for: W08.pickSix, in: W08.indAtJax), tryPending: true)
    #expect(Announcement.text(for: pick).hasSuffix("Worth 8 points for their Jaguars defense."))
}

@Test func noImpactsLeavesCallsUntouched() {
    let plain = event(.touchdown, W08.higginsTD, W08.tenAtCin, impacts: [])
    #expect(!Announcement.text(for: plain).contains("Worth"))
}

@Test func bannerShowsThePoints() throws {
    let v = try W08.valuer(mine: [W08.jeanty, W08.higgins])
    let big = event(.bigPlay, W08.jeantyCatch, W08.lvAtNyj, impacts: v.impacts(for: W08.jeantyCatch, in: W08.lvAtNyj))
    #expect(Announcement.bannerLabel(for: big) == "BIG PLAY · 5.5 PTS")
    let td = event(.touchdown, W08.higginsTD, W08.tenAtCin, impacts: v.impacts(for: W08.higginsTD, in: W08.tenAtCin))
    #expect(Announcement.bannerLabel(for: td) == "TOUCHDOWN · 8.7 PTS")
    #expect(Announcement.bannerLabel(for: event(.touchdown, W08.higginsTD, W08.tenAtCin, impacts: [])) == "TOUCHDOWN!")
    let fieldGoal = event(.fieldGoal, W08.higginsTD, W08.tenAtCin, impacts: [FantasyImpact(player: W08.higgins, isMine: true, points: 6)])
    #expect(Announcement.bannerLabel(for: fieldGoal) == "BIG PLAY · 6 PTS")
    #expect(Announcement.bannerLabel(for: event(.fieldGoal, W08.higginsTD, W08.tenAtCin, impacts: [])) == nil)
}

@Test func pointsReadWithoutTrailingZeros() {
    #expect(Announcement.points(8.7) == "8.7")
    #expect(Announcement.points(5.55) == "5.55")
    #expect(Announcement.points(6) == "6")
}

// MARK: Settings and the log

@Test func bigPlaysGetTheStingerForBigPlays() throws {
    let v = try W08.valuer(mine: [W08.jeanty])
    let big = event(.bigPlay, W08.jeantyCatch, W08.lvAtNyj, impacts: v.impacts(for: W08.jeantyCatch, in: W08.lvAtNyj))
    #expect(StingerPolicy.shouldPlay(sound: .horn, policy: .bigPlays, event: big))
    #expect(!StingerPolicy.shouldPlay(sound: .off, policy: .bigPlays, event: big))
    let bigFieldGoal = event(.fieldGoal, W08.higginsTD, W08.tenAtCin, impacts: [FantasyImpact(player: W08.higgins, isMine: true, points: 6)])
    #expect(StingerPolicy.shouldPlay(sound: .horn, policy: .bigPlays, event: bigFieldGoal))
    #expect(!StingerPolicy.shouldPlay(sound: .horn, policy: .bigPlays, event: event(.fieldGoal, W08.higginsTD, W08.tenAtCin, impacts: [])))
}

@Test func spokenIfItsCategoryIsOnOrItsBigAndBigPlaysAreOn() {
    let impact = [FantasyImpact(player: W08.higgins, isMine: true, points: 8.7)]
    let bigTD = event(.touchdown, W08.higginsTD, W08.tenAtCin, impacts: impact)
    let plainTD = event(.touchdown, W08.higginsTD, W08.tenAtCin, impacts: [])
    let big = event(.bigPlay, W08.jeantyCatch, W08.lvAtNyj, impacts: impact)
    #expect(SpokenCategory.isSpoken(bigTD, muted: [.scoring]))
    #expect(!SpokenCategory.isSpoken(plainTD, muted: [.scoring]))
    #expect(!SpokenCategory.isSpoken(bigTD, muted: [.scoring, .bigPlays]))
    #expect(SpokenCategory.isSpoken(bigTD, muted: [.bigPlays]))
    #expect(!SpokenCategory.isSpoken(big, muted: [.bigPlays]))
    #expect(SpokenCategory(.bigPlay) == .bigPlays)
}

@Test func presetsMatchTheToggles() {
    let everyCategory = Set(SpokenCategory.allCases)
    #expect(AnnouncementPreset.matching(muted: [], scope: .myGames) == .everything)
    #expect(AnnouncementPreset.matching(muted: [], scope: .all) == .everything)
    #expect(AnnouncementPreset.matching(muted: [], scope: .myPlayers) == .myPlayers)
    #expect(AnnouncementPreset.matching(muted: everyCategory.subtracting([.scoring, .fieldGoals, .bigPlays]), scope: .all)
            == .scoresOnly)
    #expect(AnnouncementPreset.matching(muted: [.sacks], scope: .all) == .custom)
    #expect(AnnouncementPreset.matching(muted: [.sacks], scope: .myPlayers) == .custom)
}

@Test func applyingAPresetRoundTrips() {
    for preset in AnnouncementPreset.allCases where preset != .custom {
        let applied = preset.apply(muted: [.redZone], scope: .myPlayers)
        #expect(AnnouncementPreset.matching(muted: applied.muted, scope: applied.scope) == preset)
    }
    #expect(AnnouncementPreset.everything.apply(muted: [.redZone], scope: .myPlayers).scope == .myGames)
    #expect(AnnouncementPreset.everything.apply(muted: [.redZone], scope: .all).scope == .all)
    let custom = AnnouncementPreset.custom.apply(muted: [.redZone], scope: .all)
    #expect(custom.muted == [.redZone] && custom.scope == .all)
}

@Test func bigPlaysShowUnderScoresAndCountOnFantasyGames() {
    #expect(PlayFilter.scores.matches(kind: .bigPlay, involvesMine: false, involvesOpponent: false))
    #expect(!PlayFilter.turnoversAndSacks.matches(kind: .bigPlay, involvesMine: false, involvesOpponent: false))
    #expect(GameEvent.Kind.bigPlay.badgeLabel == "BIG")
    #expect(!GameEvent.Kind.bigPlay.isScoringPlay)
    var unread = UnreadCounts()
    unread.noteLogged(.bigPlay, isBig: true, viewingPlays: false, viewingScores: false, viewingFantasy: false)
    unread.noteLogged(.touchdown, isBig: true, viewingPlays: false, viewingScores: false, viewingFantasy: true)
    unread.noteLogged(.touchdown, viewingPlays: false, viewingScores: false)
    #expect(unread == UnreadCounts(plays: 3, scores: 2, bigPlays: 1))
}

@Test func bigPlayersCountAsInvolvedEvenWhenTheTextSaysOtherwise() throws {
    // "Bri.Thomas" doesn't contain "B.Thomas", so text matching alone misses him.
    let catchTD = W08.play("401873028475", .touchdown,
                       "(Shotgun) T.Lawrence pass short middle to Bri.Thomas for 12 yards, TOUCHDOWN. C.Little extra point is GOOD, Center-R.Matiscik, Holder-L.Cooke.",
                       offense: "30", home: 7)
    let context = FantasyContext(myStarters: [W08.briThomas], opponentStarters: [])
    let plain = event(.touchdown, catchTD, W08.indAtJax, impacts: [])
    #expect(context.involvement(in: plain).isEmpty)
    let v = try W08.valuer(mine: [W08.briThomas])
    let big = event(.touchdown, catchTD, W08.indAtJax, impacts: v.impacts(for: catchTD, in: W08.indAtJax))
    #expect(context.involvement(in: big).map(\.player) == [W08.briThomas])
}
