import Testing
@testable import GameAnnouncerCore

@Test func stingerOffNeverPlays() {
    for policy in StingerPolicy.allCases {
        #expect(!StingerPolicy.shouldPlay(sound: .off, policy: policy, kind: .touchdown))
    }
}

@Test func bigPlaysOnlyStingsTheBannerKinds() {
    #expect(StingerPolicy.shouldPlay(sound: .horn, policy: .bigPlays, kind: .touchdown))
    #expect(StingerPolicy.shouldPlay(sound: .horn, policy: .bigPlays, kind: .interception))
    #expect(!StingerPolicy.shouldPlay(sound: .horn, policy: .bigPlays, kind: .fieldGoal))
    #expect(!StingerPolicy.shouldPlay(sound: .horn, policy: .bigPlays, kind: .redZone))
    #expect(!StingerPolicy.shouldPlay(sound: .horn, policy: .bigPlays, kind: .final))
}

@Test func stingerSamplesAreAudibleBoundedAndTheRightLength() {
    #expect(StingerSound.off.samples.isEmpty)
    for sound in StingerSound.allCases where sound != .off {
        let samples = sound.samples
        #expect(samples.count == Int(sound.duration * Double(StingerSound.sampleRate)))
        let peak = samples.map { abs($0) }.max() ?? 0
        #expect(peak > 0.3 && peak <= 1, "\(sound)")
        #expect(sound.duration < 1.5, "short enough to precede a call")
        #expect(abs(samples[0]) < 0.05, "starts silent, no click")
    }
}

@Test func stingerWavHasAValidHeader() {
    let data = StingerSound.chime.wavData
    #expect(String(decoding: data.prefix(4), as: UTF8.self) == "RIFF")
    #expect(String(decoding: data[8..<12], as: UTF8.self) == "WAVE")
    #expect(data.count == 44 + StingerSound.chime.samples.count * 2)
}

@Test func everyCallStingsEverything() {
    #expect(StingerPolicy.shouldPlay(sound: .chime, policy: .everyCall, kind: .redZone))
    #expect(StingerPolicy.shouldPlay(sound: .chime, policy: .everyCall, kind: .kickoff))
}
