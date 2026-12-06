import Testing
@testable import GameAnnouncerCore

// Play-by-play text from the 2026-W08 recordings.

@Test func rushingTouchdownWithTheExtraPoint() throws {
    let stats = PlayStats(text: "B.Tuten right tackle for 39 yards, TOUCHDOWN. C.Little extra point is GOOD, Center-R.Matiscik, Holder-L.Cooke.")
    let tuten = try #require(stats.line("B.Tuten", side: .offense))
    #expect(tuten.stats == ["RA": 1, "RY": 39, "#R": 1, "RS": 39])
    #expect(tuten.role == .rusher && tuten.yards == 39)
    #expect(stats.line("C.Little", side: .offense)?.stats == ["EP": 1])
    #expect(stats.players.count == 2, "long snapper and holder aren't players")
}

@Test func passingTouchdownCreditsBothEnds() throws {
    let stats = PlayStats(text: "(Shotgun) J.Burrow pass deep right to T.Higgins for 17 yards, TOUCHDOWN. E.McPherson extra point is GOOD, Center-W.Wagner, Holder-R.Rehkow.")
    #expect(stats.line("J.Burrow", side: .offense)?.stats == ["PA": 1, "PC": 1, "PY": 17, "#P": 1, "PS": 17])
    #expect(stats.line("T.Higgins", side: .offense)?.stats == ["CC": 1, "CY": 17, "#C": 1, "RC": 17])
    #expect(stats.passer == "J.Burrow")
}

@Test func catchWithSpotAndTacklers() throws {
    let stats = PlayStats(text: "(Shotgun) K.Cousins pass short left to A.Jeanty to NYJ 13 for 45 yards (J.Sherwood; M.Fitzpatrick).")
    let jeanty = try #require(stats.line("A.Jeanty", side: .offense))
    #expect(jeanty.stats == ["CC": 1, "CY": 45])
    #expect(jeanty.role == .receiver && jeanty.yards == 45)
    #expect(stats.line("J.Sherwood", side: .defense) == nil, "tacklers get nothing")
}

@Test func touchdownNotGivenOnAnAcceptedPenaltyDeclinedClause() {
    let stats = PlayStats(text: "(Shotgun) K.Cousins pass short left to B.Bowers for 12 yards, TOUCHDOWN.Penalty on NYJ-J.Brownlee, Defensive Pass Interference, declined. M.Gay extra point is GOOD, Center-A.Ward, Holder-A.Cole.")
    #expect(stats.line("B.Bowers", side: .offense)?.stats["#C"] == 1)
}

@Test func noPlayPenaltiesWipeTheStats() {
    let stats = PlayStats(text: "(Shotgun) D.Prescott pass deep right to G.Pickens to ARZ 24 for 35 yards (M.Melton) [J.Burch].PENALTY on DAL-T.Booker, Offensive Holding, 10 yards, enforced at DAL 41 - No Play.")
    #expect(stats.isEmpty)
}

@Test func penaltyAfterThePlayKeepsIt() {
    let stats = PlayStats(text: "(Shotgun) B.Tuten right end pushed ob at IND 36 for 8 yards (A.Ajiake).PENALTY on IND-A.Adebawore, Defensive Holding, 5 yards, enforced at IND 36.")
    #expect(stats.line("B.Tuten", side: .offense)?.stats["RY"] == 8)
}

@Test func onlyTheCallAfterAReversalCounts() {
    let overturned = PlayStats(text: "(Shotgun) J.Goff pass deep middle to A.St. Brown for 24 yards, TOUCHDOWN.The Replay Official reviewed the pass completion ruling, and the play was REVERSED.(Shotgun) J.Goff pass incomplete deep middle to A.St. Brown.")
    #expect(overturned.line("A.St. Brown", side: .offense) == nil)
    let shortened = PlayStats(text: "J.Allen pass short right to K.Shakir for 6 yards, TOUCHDOWN.The Replay Official reviewed the runner was inbounds ruling, and the play was REVERSED.J.Allen pass short right to K.Shakir pushed ob at BLT 1 for 5 yards (K.Martin).")
    #expect(shortened.line("K.Shakir", side: .offense)?.stats == ["CC": 1, "CY": 5])
}

@Test func namesWithSpacesAndLongInitials() {
    let stats = PlayStats(text: "A.St. Brown right end to MIN 30 for 10 yards (H.Smith; K.Van Noy).")
    #expect(stats.line("A.St. Brown", side: .offense)?.stats["RY"] == 10)
    let bri = PlayStats(text: "(Shotgun) T.Lawrence pass short middle to Bri.Thomas for 12 yards, TOUCHDOWN. C.Little extra point is GOOD, Center-R.Matiscik, Holder-L.Cooke.")
    #expect(bri.line("Bri.Thomas", side: .offense)?.stats["#C"] == 1)
}

@Test func eligibleReportsAndDirectSnapsAreSkipped() {
    let stats = PlayStats(text: "G.Dellinger reported in as eligible.  T.Pollard left end for 1 yard, TOUCHDOWN. TWO-POINT CONVERSION ATTEMPT. C.Ward rushes left end. ATTEMPT SUCCEEDS.")
    #expect(stats.line("T.Pollard", side: .offense)?.stats == ["RA": 1, "RY": 1, "#R": 1, "RS": 1])
    #expect(stats.line("C.Ward", side: .offense)?.stats == ["R2": 1])
    #expect(stats.line("G.Dellinger", side: .offense) == nil)
    let snap = PlayStats(text: "Direct snap to P.Freiermuth.  P.Freiermuth up the middle for 1 yard, TOUCHDOWN. C.Boswell extra point is GOOD, Center-C.Kuntz, Holder-C.Johnston.")
    #expect(snap.line("P.Freiermuth", side: .offense)?.stats["#R"] == 1)
}

@Test func twoPointPasses() {
    let good = PlayStats(text: "K.Murray pass short middle to T.Hockenson for 8 yards, TOUCHDOWN. TWO-POINT CONVERSION ATTEMPT. K.Murray pass to J.Addison is complete. ATTEMPT SUCCEEDS.")
    #expect(good.line("K.Murray", side: .offense)?.stats["P2"] == 1)
    #expect(good.line("J.Addison", side: .offense)?.stats == ["C2": 1])
    #expect(good.line("T.Hockenson", side: .offense)?.stats["#C"] == 1)
    let failed = PlayStats(text: "(Shotgun) J.Allen pass short left to D.Moore for 11 yards, TOUCHDOWN. TWO-POINT CONVERSION ATTEMPT. J.Allen pass to J.Hawes is incomplete. ATTEMPT FAILS.")
    #expect(failed.line("J.Hawes", side: .offense) == nil)
    #expect(failed.line("J.Allen", side: .offense)?.stats["P2"] == nil)
}

@Test func pickSixGoesToTheDefense() {
    let stats = PlayStats(text: "(Shotgun) D.Jones pass short left intended for T.Warren INTERCEPTED by R.Lane [R.Orhorhoro] at JAX 8. R.Lane for 92 yards, TOUCHDOWN. C.Little extra point is GOOD, Center-R.Matiscik, Holder-L.Cooke.")
    #expect(stats.units[.defense]?["IC"] == 1)
    #expect(stats.units[.defense]?["#T"] == 1)
    #expect(stats.line("D.Jones", side: .offense)?.stats["IN"] == 1)
    #expect(stats.line("D.Jones", side: .offense)?.stats["#P"] == nil)
    #expect(stats.line("T.Warren", side: .offense) == nil)
    #expect(stats.line("C.Little", side: .offense) == nil, "the scoring team kicks the extra point")
    #expect(stats.line("C.Little", side: .defense)?.stats == ["EP": 1])
}

@Test func fumbleReturnTouchdownIsTheDefenses() {
    let stats = PlayStats(text: "(Shotgun) J.Williams left tackle to ARZ 2 for 2 yards (B.Baker). FUMBLES (B.Baker), recovered by DAL-J.Mitchell at ARZ -2. TOUCHDOWN. B.Aubrey extra point is GOOD, Center-T.Sieg, Holder-B.Anger.",
                          offenseCodes: ["ARI", "ARZ"], defenseCodes: ["DAL"])
    let williams = stats.line("J.Williams", side: .offense)
    #expect(williams?.stats == ["RA": 1, "RY": 2, "FU": 1, "FL": 1], "no rushing TD")
    #expect(stats.units[.defense]?["FC"] == 1)
    #expect(stats.units[.defense]?["#T"] == 1)
}

@Test func catchThenLostFumbleKeepsTheCatch() {
    let stats = PlayStats(text: "(Shotgun) J.Brissett pass short middle to Z.Knight to ARZ 46 for 10 yards (C.Durant, D.Overshown). FUMBLES (D.Overshown), RECOVERED by DAL-L.Overton at ARZ 46.",
                          offenseCodes: ["ARI", "ARZ"], defenseCodes: ["DAL"])
    #expect(stats.line("Z.Knight", side: .offense)?.stats == ["CC": 1, "CY": 10, "FU": 1, "FL": 1])
    #expect(stats.units[.defense]?["FC"] == 1)
}

@Test func ownRecoveryIsNotLost() {
    let stats = PlayStats(text: "B.Mayfield to TB 24 for -1 yards. FUMBLES, and recovers at TB 24.")
    #expect(stats.line("B.Mayfield", side: .offense)?.stats == ["RA": 1, "RY": -1, "FU": 1])
    #expect(stats.units[.defense] == nil)
}

@Test func lateralYardsGoToTheLateralRunner() {
    let stats = PlayStats(text: "B.Mayfield to ATL 17 for -2 yards. FUMBLES, and recovers at ATL 18. B.Mayfield to ATL 16 for 2 yards. Lateral to B.Irving to ATL 1 for 15 yards (J.Bates). FUMBLES (J.Bates), ball out of bounds in End Zone, Touchback.")
    #expect(stats.line("B.Irving", side: .offense)?.stats["RY"] == 15)
}

@Test func sacksSplitBetweenDefenders() {
    let stats = PlayStats(text: "(Shotgun) D.Watson sacked at CLV 45 for -5 yards (sack split by P.Queen and C.Heyward). FUMBLES (P.Queen) [P.Queen], touched at CLV 45, RECOVERED by PIT-K.Benton at CLV 45.  The fumble was assisted by replay.",
                          offenseCodes: ["CLE", "CLV"], defenseCodes: ["PIT"])
    #expect(stats.units[.defense]?["SK"] == 1)
    #expect(stats.units[.defense]?["FC"] == 1)
    #expect(stats.line("P.Queen", side: .defense)?.stats["SK"] == 0.5)
    #expect(stats.line("D.Watson", side: .offense)?.stats["FL"] == 1)
}

@Test func safetyAndAbortedSnap() {
    let safety = PlayStats(text: "(No Huddle, Shotgun) T.Pollard up the middle tackled in End Zone for -3 yards, SAFETY (D.Knight, D.Lawrence).")
    #expect(safety.units[.defense]?["SF"] == 1)
    #expect(safety.line("T.Pollard", side: .offense)?.stats["RY"] == -3)
    let aborted = PlayStats(text: "(Shotgun) J.Taylor FUMBLES (Aborted) at JAX 49, RECOVERED by JAX-Bry.Thomas at 50. JAX-D.Hamilton was injured during the play.",
                            offenseCodes: ["IND"], defenseCodes: ["JAX", "JAC"])
    #expect(aborted.units[.defense]?["FC"] == 1)
}

@Test func kickoffReturnTouchdown() throws {
    // The kicking team starts with the ball, so the returner is on the defense side.
    let stats = PlayStats(text: "A.McNamara kicks 60 yards from NYJ 35 to LV 5. D.Laube for 95 yards, TOUCHDOWN. M.Gay extra point is GOOD, Center-A.Ward, Holder-A.Cole.")
    let laube = try #require(stats.line("D.Laube", side: .defense))
    #expect(laube.stats == ["#K": 1, "KY": 95, "#KT": 1, "KO": 95])
    #expect(stats.units[.defense]?["#T"] == 1)
}

@Test func fieldGoalsByLength() {
    let good = PlayStats(text: "C.Ryland 37 yard field goal is GOOD, Center-C.Kreiter, Holder-B.Gillikin.")
    #expect(good.line("C.Ryland", side: .offense)?.stats == ["FG": 37, "#F": 1])
    let missed = PlayStats(text: "B.Aubrey 61 yard field goal is No Good, Wide Right, Center-T.Sieg, Holder-B.Anger.")
    #expect(missed.line("B.Aubrey", side: .offense)?.stats == ["MG": 61, "#M": 1])
}

@Test func nonPlaysHaveNoStats() {
    #expect(PlayStats(text: "Timeout #2 by DAL at 07:23.").isEmpty)
    #expect(PlayStats(text: "END QUARTER 1").isEmpty)
    #expect(PlayStats(text: "J.Brissett pass incomplete deep right to R.Virgil.").line("R.Virgil", side: .offense) == nil)
}
