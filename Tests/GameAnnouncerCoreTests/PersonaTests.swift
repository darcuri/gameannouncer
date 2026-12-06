import Foundation
import Testing
@testable import GameAnnouncerCore

// MARK: Announcement styles

private let game = GameState(
    id: "G1",
    away: .init(espnID: "33", team: NFLTeam(mfl: "BAL"), location: "Baltimore", nickname: "Ravens", score: 0),
    home: .init(espnID: "2", team: NFLTeam(mfl: "BUF"), location: "Buffalo", nickname: "Bills", score: 7),
    phase: .live, period: 1, clock: "10:00", possessionESPNID: "2", inRedZone: false)

private func event(_ kind: GameEvent.Kind, _ text: String = "", offense: String = "2",
                   away: Int = 0, home: Int = 7, tryPending: Bool = false) -> GameEvent {
    let play = text.isEmpty ? nil : Play(id: "1", sequence: 1, kind: .other, text: text,
                                         awayScore: away, homeScore: home, offenseTeamID: offense)
    return GameEvent(kind: kind, game: game, team: game.home, play: play, awayScore: away, homeScore: home,
                     observedAt: .now, tryPending: tryPending)
}

private func call(_ event: GameEvent, _ style: AnnouncementStyle) -> String {
    Announcement.text(for: event, style: style)
}

@Test func standardStyleIsUnchanged() {
    let td = event(.touchdown, "Josh Allen 5 Yd Rush (Tyler Bass Kick)")
    #expect(call(td, .standard) == Announcement.text(for: td))
    #expect(call(td, .standard) == "Touchdown, Buffalo Bills! Josh Allen 5 yard run. Buffalo Bills lead 7 to 0.")
}

@Test func hypeShoutsTouchdowns() {
    let td = event(.touchdown, "Josh Allen 5 Yd Rush (Tyler Bass Kick)")
    #expect(call(td, .hype) == "TOUCHDOWN! Buffalo Bills! Josh Allen 5 yard run! Buffalo Bills lead 7 to 0.")
    let pending = event(.touchdown, "Josh Allen 5 Yd Rush", home: 6, tryPending: true)
    #expect(call(pending, .hype) == "TOUCHDOWN! Buffalo Bills! Josh Allen 5 yard run!")
    let pickSix = event(.touchdown, "Kendrick Monroe 38 Yd Interception Return (Jason Kerr Kick)", offense: "33")
    #expect(call(pickSix, .hype)
        == "TOUCHDOWN! Buffalo Bills Defense, Kendrick Monroe, 38 yard interception! Buffalo Bills lead 7 to 0.")
}

@Test func hypeExcitesTakeawaysAndSacks() {
    #expect(call(event(.sack, offense: "33", home: 0), .hype) == "Sack! Buffalo Bills!")
    #expect(call(event(.interception, offense: "33", home: 0), .hype) == "Interception! Buffalo Bills!")
    #expect(call(event(.fumbleLost, offense: "33", home: 0), .hype) == "Fumble! Recovered by Buffalo Bills!")
    #expect(call(event(.safety, home: 2), .hype) == "Safety! Two points for Buffalo Bills! Buffalo Bills lead 2 to 0.")
}

@Test func measuredDropsExclamations() {
    let td = event(.touchdown, "Josh Allen 5 Yd Rush (Tyler Bass Kick)")
    #expect(call(td, .measured) == "Touchdown, Buffalo Bills. Josh Allen 5 yard run. Buffalo Bills lead 7 to 0.")
    #expect(call(event(.safety, home: 2), .measured) == "Safety. Two points for Buffalo Bills. Buffalo Bills lead 2 to 0.")
}

@Test func stylesLeaveRoutinePlaysAlone() {
    let fieldGoal = event(.fieldGoal, "Tyler Bass 44 Yd Field Goal", home: 3)
    let redZone = event(.redZone)
    for style in AnnouncementStyle.allCases {
        #expect(call(fieldGoal, style) == Announcement.text(for: fieldGoal))
        #expect(call(redZone, style) == Announcement.text(for: redZone))
    }
}

@Test func everyPersonaHasASample() {
    #expect(Set(Persona.all.map(\.id)).count == 6)
    #expect(Persona.named("booth")?.sampleText
        == "Touchdown, Seattle Seahawks Defense, Kendrick Monroe, 38 yard interception. Seattle Seahawks lead 31 to 21.")
    #expect(Persona.named("spark")?.sampleText
        == "TOUCHDOWN! Seattle Seahawks Defense, Kendrick Monroe, 38 yard interception! Seattle Seahawks lead 31 to 21.")
    #expect(Persona.named("nobody") == nil)
}

// MARK: Picking a voice

private func voice(_ name: String, _ language: String, _ quality: VoiceQuality, id: String? = nil) -> VoiceCandidate {
    VoiceCandidate(identifier: id ?? "com.apple.voice.\(quality).\(language).\(name)", name: name,
                   language: language, quality: quality)
}

@Test func betterQualityWins() {
    let voices = [voice("Samantha", "en-US", .standard), voice("Ava", "en-US", .premium), voice("Evan", "en-US", .enhanced)]
    #expect(Persona.pickVoice(candidates: voices, locale: "en-US", preferredNames: ["Evan"])?.name == "Ava")
}

@Test func preferredNamesBreakTies() {
    let voices = [voice("Ava", "en-US", .enhanced), voice("Evan (Enhanced)", "en-US", .enhanced),
                  voice("Zoe", "en-US", .enhanced)]
    #expect(Persona.pickVoice(candidates: voices, locale: "en-US", preferredNames: ["Nathan", "Evan"])?.name
        == "Evan (Enhanced)")
    #expect(Persona.pickVoice(candidates: voices, locale: "en-US", preferredNames: [])?.name == "Ava")
}

@Test func fallsBackThroughLanguages() {
    let voices = [voice("Samantha", "en-US", .standard), voice("Karen", "en-AU", .standard),
                  voice("Thomas", "fr-FR", .premium)]
    #expect(Persona.pickVoice(candidates: voices, locale: "en-AU", preferredNames: [])?.name == "Karen")
    // No Irish voice: another English one, best quality first.
    let withDaniel = voices + [voice("Daniel", "en-GB", .enhanced)]
    #expect(Persona.pickVoice(candidates: withDaniel, locale: "en-IE", preferredNames: ["Moira"])?.name == "Daniel")
    // Nothing in the language at all: American English.
    #expect(Persona.pickVoice(candidates: voices, locale: "de-DE", preferredNames: [])?.name == "Samantha")
    #expect(Persona.pickVoice(candidates: [], locale: "en-US", preferredNames: []) == nil)
}

@Test func noveltyAndRoboticVoicesComeLast() {
    let voices = [
        voice("Bubbles", "en-US", .standard, id: "com.apple.speech.synthesis.voice.Bubbles"),
        voice("Eddy", "en-US", .standard, id: "com.apple.eloquence.en-US.Eddy"),
        voice("Samantha", "en-US", .standard, id: "com.apple.voice.compact.en-US.Samantha"),
    ]
    #expect(Persona.pickVoice(candidates: voices, locale: "en-US", preferredNames: [])?.name == "Samantha")
    #expect(Persona.pickVoice(candidates: Array(voices.prefix(2)), locale: "en-US", preferredNames: [])?.name == "Eddy")
    #expect(Persona.pickVoice(candidates: Array(voices.prefix(1)), locale: "en-US", preferredNames: []) == nil)
}
