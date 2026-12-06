import Testing
@testable import GameAnnouncerCore

@Test func bigPlaysGetBannerLabels() {
    #expect(Announcement.bannerLabel(for: .touchdown) == "TOUCHDOWN!")
    #expect(Announcement.bannerLabel(for: .safety) == "SAFETY!")
    #expect(Announcement.bannerLabel(for: .interception) == "INTERCEPTION")
    #expect(Announcement.bannerLabel(for: .fumbleLost) == "FUMBLE")
}

@Test func routinePlaysGetNoBanner() {
    let routine: [GameEvent.Kind] = [.fieldGoal, .otherScore, .tryFailed, .twoPointGood, .sack, .redZone,
                                     .kickoff, .halftime, .final, .scoreCorrection]
    for kind in routine {
        #expect(Announcement.bannerLabel(for: kind) == nil, "\(kind)")
    }
}
