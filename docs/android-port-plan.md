# Bringing features back from the Android port

The Android port, GameDay Live (`com.motiskoventures.gameday`), added a number of features. Six were picked for the Mac app. Each was analyzed against the code and the recorded game day in `Fixtures/2026-W08`. Mockups: https://claude.ai/artifact/ScoovbAYFW1WWHJSVRxGMp

| # | Feature | Effort | Main files |
|---|---|---|---|
| 15 | Matchup header | ~1 day | FantasyGamesView, Fantasy.swift |
| 5 | Now-speaking strip and big-play banner | 0.5–1 day | Speaker, LiveSession, RootView, new BannerViews.swift |
| 22 | Live calls ticker beside Fantasy and NFL Games | 0.5–1 day | RootView, PlayLogView → new PlayRow.swift, LiveSession |
| 7 | Commentator picker | 1–1.5 days | Speaker, new Persona.swift + CommentatorPicker.swift, Announcement.swift |
| 1 | Field strip on game cards and player rows | 1–1.5 days | ESPNModels, Game.swift, new FieldStripView.swift, NFLGamesView, FantasyGamesView |
| 2 | Player headshots with a state ring | 1–1.5 days | new Headshot.swift, FantasyGamesView, Core RingState |

Total: about 5.5–7.5 days.

First skipped, later built: a big-play announcement based on fantasy points (#10). Valuing a single play means fetching the league's scoring rules and scoring each ESPN play ourselves, because MFL's per-player scores lag and bundle several plays together. See "Big plays" below.

## Suggested order

1. **#15 matchup header.** Small and self-contained.
2. **#5 banner and strip.** Makes `Speaker` observable and adds delegate callbacks. #7 builds on that, so this goes first.
3. **#22 ticker.** Pulls the play row out into a shared `PlayRow` and adds `LiveSession.replay(_:)`.
4. **#7 commentators.** Uses the observable `Speaker` from #5.
5. **#1 field strip.** Adds ESPN team colors, which #2 uses for its rings. That replaces the hard-coded color table #2's analysis proposed.
6. **#2 headshots.** Edits the same player row as #1's compact strip, so it goes after it.

## Per feature

### #15 Matchup header
- One card above both columns: name, YOU tag, big score, "7 live · 1 yet · 1 final" and the margin under VS.
- MFL doesn't say whether a player's game is final (`gameSecondsRemaining` is 0 for both finished games and byes). Derive live, yet, final and bye from the ESPN game for each starter, with a pure helper in Core and tests.
- Matchups without your team: no YOU tag, scoreboard order.

### #5 Now-speaking strip and big-play banner
- `Speaker` becomes `@Observable` with an `AVSpeechSynthesizerDelegate` that publishes `current` and `queued`. Stop calls `stopSpeaking(.immediate)`, which also clears the queue.
- `LiveSession.record(_:)` sets `banner` from a single Core predicate, `bannerLabel(for:)`. It returns a label for touchdowns, safeties, interceptions and lost fumbles (field goals optional) and nil for everything else. Unit-test it in Core. The banner auto-dismisses after about 8 seconds and a new one replaces the old.
- Both sit in a row between the toolbar and the tabs, not an overlay. The banner still shows when muted; the strip doesn't.
- Demo mode is always muted, so it needs a hook to seed both for screenshots.

### #22 Live calls ticker
- A plain `HStack` in RootView around the TabView. `.inspector` and a third split-view column were considered and rejected.
- Shown on Fantasy and NFL Games, hidden on Touchdowns & Plays. Hidden automatically when the window is below about 1140pt, with hysteresis. Toggle in the toolbar and View menu (⌥⌘T), saved.
- Replay ignores mute, since it is something you asked for.
- Snapshots are 1180pt wide; make them 1280pt so the content isn't cramped.

### #7 Commentator picker
- Six original personas, each a locale, preferred voice names, rate, pitch and a phrasing style: Booth Veteran (US), Sideline Spark (US), Press Box Prof (US), Fleet Street (UK), Southern Cross (AU), Late Show (IE).
- Pick the best installed voice at speak time (Premium, then Enhanced, then Default). If only a Standard voice is installed, the card shows a hint to download a better one in System Settings.
- Save the persona ID, not the voice ID, because voice IDs change when a voice is downloaded. A saved "voice" with no persona keeps working as a custom voice.
- `AnnouncementStyle` (standard, hype, measured) is a small post-pass on the text. Standard output stays byte-identical, so existing tests don't change.
- Fine-tune keeps today's system voice picker and adds speed and pitch.

### #1 Field strip
- Everything comes from the ESPN scoreboard the app already polls, under `competitions[0].situation`: `yardLine` (0 = home goal line), `possession`, `downDistanceText`, `distance` and `lastPlay.text`. Team colors come from `competitors[].team.color`.
- Draw the arrow, line to gain and red zone only when there's a live down with possession. At halftime, timeouts, kickoffs and right after scores the data is stale. The recordings show `isRedZone` stuck on during extra points.
- One `Canvas`-based `FieldStripView` with a full style (cards) and a compact style (player rows).
- Some teams share a color (DAL, NE and SEA are all `002a5c`), so fall back to the alternate color.

### #2 Headshots with a state ring
- Headshots come from `a.espncdn.com/i/headshots/nfl/players/full/{espnID}.png`. Check this URL before building. MFL already supplies ESPN IDs.
- A small actor-based loader with an `NSCache` that remembers misses. Not `AsyncImage`, which flashes on every refresh.
- Ring states come from a pure `RingState` in Core: none (final or bye), pre-game hairline, live in team color, gold when the team has the ball, pulsing red in the red zone. The ring replaces the 🏈 icon.
- Reduce Motion gets a static thick ring instead of the pulse. Demo mode shows initials.
- A setting turns headshots off and brings back today's row.

## Found along the way

ARCHITECTURE.md said MFL live scoring updates "within about 30 seconds". In the 2026-W08 recordings, player scores changed only in batches about every 200 seconds. The file changes every poll, but only because of game clocks. Corrected in the second batch.

## Second batch

Built after the first six shipped (PR #5): #3 team monograms, #4 themes, #6 unread counts on tabs, #8 sound before a call, #12 Test Live Call, #20 play log filters, #21 play log cards, #23 scores only (no league), #24 Try the Demo, #25 MFL sign-in in the Keychain, #26 Settings panes, #27 keep display awake, #28 feed health.

Still open: #16 several leagues at once, #17 CONFLICT tag (needs #16), #18 Best Ball. Skipped: #9, #14, #19, #29.

## Big plays (#10)

Built after the second batch. A play worth more than 5.0 fantasy points (adjustable, 1–20) to a starter in my matchup, mine or my opponent's, is called as a big play: "Big play! Ashton Jeanty, 45 yard catch from Kirk Cousins, worth 5.5 points for your Ashton Jeanty." Touchdowns add the worth to their own call, so they're announced once. Each ESPN play is read into MFL stat codes (`PlayStats`) and scored with the league's `TYPE=rules` export (`ScoringRules`, `PlayValuer`); see ARCHITECTURE.md, "Valuing a play". Settings › Announcements has the Big plays toggle and threshold, plus Presets (Everything, Scores only, My players only). The banner, sound, play log badge and filter, and unread counts all know about big plays.

Checked with `gameannouncer-replay --all-starters --big-only` against MFL's later score changes: 16 of 24 estimates in the week 8 recording matched exactly, and the rest were MFL batching another play into the same update or a recording gap. In the 2026-12-06 (week 13) recording, 1 of 2 settled estimates matched; the other was 0.5 high because ESPN later cut the catch from 42 to 37 yards.
