# GameAnnouncer — Architecture Evaluation

## What the original did

MFL GameDay was a free, Windows-only desktop client for MyFantasyLeague:

- You entered a 5-digit league ID and clicked Start.
- It refreshed every **30–35 s** (the web live-scoring page refreshes every 90 s and stops after ~15 min idle).
- It had a fantasy matchups view and an **NFL games view**.
- It supported custom-scoring extras (home-field points, offense-minus-defense).
- It used **spoken announcements** (choice of 3 voices) for touchdowns, field goals, **Red Zone entries**, sacks, and more, for all NFL games or only games that touch your players.

Sources: [MFL GameDay page](https://home.myfantasyleague.com/game-day/), [MFL API reference](https://api.myfantasyleague.com/2025/api_info?STATE=details), [MFL FAQ 1135](https://www45.myfantasyleague.com/2025/support?FAQ=1135).

## Data sources (verified live on 2026-11-01)

| Need | Source | Notes |
|---|---|---|
| Current week | `api.myfantasyleague.com/fflnetdynamic{YEAR}/mfl_status.json` | Returns `LiveScoringWeek`, `CurrentWeek`, etc. |
| League, franchises, league host | `export?TYPE=league&L=…&JSON=1` | Gives the league's `wwwNN` host. Cache it per session. |
| Rosters / starters | `TYPE=rosters`, `TYPE=liveScoring&DETAILS=1` | |
| **Fantasy live scores** | `TYPE=liveScoring&L=…&W=…&DETAILS=1` | Per franchise: score, game seconds remaining, players yet to play / playing, per-player points. |
| Points by scoring category | League page `{host}/{YEAR}/live_scoring_summary?L=…&W=…` | No export has this. Each player's points cell has a `title` like `•7.95 pts for 159 Passing Yards`, using the league's own rules. Parsed by `ScoringBreakdowns`. HTML, so it can change without notice; fetched best-effort after `liveScoring` and skipped silently on failure (it may need a login for private leagues). |
| **League scoring rules** | `export?TYPE=rules&L=…&JSON=1`; descriptions of every code from `api.myfantasyleague.com/{YEAR}/export?TYPE=allRules&JSON=1` | `{"rules":{"positionRules":[{"positions":"QB\|RB\|WR\|PK","rule":[{"event":{"$t":"PY"},"range":{"$t":"0-999"},"points":{"$t":"*0.05"}}]}]}}`. `positionRules` and `rule` are `OneOrMany`. `points` is flat (`"6"`) or per unit (`"*0.1"`, also `"*.1"`); `range` is `"0-999"`, `"-999-0"` or one number. "Length" events (`FG`, `PS`, `RS`, `RC`, `TT`, `IR`, `FR`, …) score one occurrence of that many yards, so a range picks a bucket: league 10479's FG is 3/4/5/6 for 0-39/40-49/50-59/60-99. Fetched with the league, cached in Application Support as `rules-<league>-<year>.json` for a day (a stale copy is used if the fetch fails). The recorder saves `rules-<league>.json` once per run. |
| Projections | `TYPE=projectedScores` | Use for win-probability or "pace". |
| Player DB | `TYPE=players&DETAILS=1` (+`SINCE=`) | Changes about once a day, so cache it on disk. Includes **`espn_id`**, `jersey`, `sportsdata_id`, `stats_id`, and others for cross-source matching. |
| **NFL game state** | `fflnetdynamic{YEAR}/nfl_sched_{W}.json` | A static file that does update live (unlike `TYPE=nflSchedule`, which stopped in 2020). Per game: status, score, `gameSecondsRemaining`, `hasPossession`, **`inRedZone`**. Supports **ETag/Last-Modified**, so polling it is cheap. |
| **Injury designations** | `export?TYPE=injuries&W=…&JSON=1` | `{"injuries":{"timestamp","week","injury":[{"id","status","details","exp_return"}]}}`, by MFL player ID. Refreshed about every 10 minutes. `OneOrMany` applies: a single entry arrives as an object. |
| **Live injury lists** | `injuries` section of ESPN's game summary | Per team: `status`, `date`, `athlete.id`, `details.type`/`detail` ("Not Specified" is dropped). Fetched only for live games. Matched to MFL players by `espn_id`. |
| **Player news** | ESPN unofficial `site.api.espn.com/apis/fantasy/v2/games/ffl/news/players?playerId=<espn id>&limit=12` | Items have `id`, `type` ("Rotowire", "Story" or "Media"), `headline`, `description`, `story`, `published`, `links.web.href`. Rotowire's `story` is a plain paragraph; other types carry full HTML articles, so show `description` and link out. Team defenses have no ESPN ID, so no news. Undocumented. |
| **Jersey numbers** | ESPN unofficial `site.api.espn.com/apis/site/v2/sports/football/nfl/teams/{abbr}/roster` | `athletes[]` are position groups with `items[]` carrying `id` and `jersey` (a string, "0" is real; some have none). Takes ESPN abbreviations (`gb`, `kc`, `wsh`, `jax`), not MFL's (`GBP`, `KCC`), so `NFLTeam.espnAbbreviation` maps them. **MFL's `jersey` is often stale or missing** (Matthew Golden "22" vs ESPN's 0; week 8 recording: 65 of 517 matched players differed, e.g. team changes), so `JerseyOverrides` lets ESPN's number win and falls back to MFL's. Fetched in the background, once per NFL team with a rostered player (at most 32 requests), then daily. Never in demo mode. Matched by `espn_id`. |
| **Headshots** | `a.espncdn.com/i/headshots/nfl/players/full/<espn id>.png`; defenses use `a.espncdn.com/i/teamlogos/nfl/500/<espn abbr>.png` | PNGs of about 270 KB (checked 2026-12-06; an unknown ID gets a 404). `HeadshotLoader` shrinks them to thumbnails, caches them in memory, shares in-flight downloads and remembers 404s for the rest of the run. Not used in demo mode. |
| **Play-level events** (who scored, how, sacks) | ESPN unofficial `site.api.espn.com/apis/site/v2/sports/football/nfl/scoreboard` and `/summary?event={id}` | `scoringPlays[]` gives text like "Tucker Kraft 12 Yd pass from Jordan Love (… PAT Failed)". `drives` and plays cover sacks, turnovers, etc. This API is undocumented and could break. |

**Key gap:** MFL doesn't license raw NFL play-by-play to API clients, so MFL alone can't tell you *"Josh Jacobs 1-yard TD run."* You can infer events from score and fantasy-point deltas: a +6/+7 NFL score change is a TD, +3 is an FG, and an `inRedZone` 0→1 is a red-zone entry. That covers most of the original's announcements, but not sacks or the scorer's name. A second source fills that gap: ESPN, or a paid feed (SportsDataIO, Sportradar) if you want stability.

### MFL API constraints

- **Auth:** use a per-league `APIKEY` (export-only, from Help → Developer's API) or a login cookie (`MFL_USER_ID`, via HTTPS POST to `{year}/login` with `USERNAME`, `PASSWORD` and `XML=1`). The app does the POST from Sign In, keeps the username and cookie (never the password) in one Keychain item (service `GameAnnouncer.MFL`), and sends `Cookie: MFL_USER_ID=…` with `+`, `/` and `=` escaped. `MFL_APIKEY` wins when set. MFL reports refusals inside HTTP 200 JSON, so `MFLClient` checks for them; a sign-in problem (or a 401/403) stops polling and asks you to sign in again instead of failing every 30 seconds.
- **Rate limits** are unpublished and lower during NFL games. Exceeding them returns HTTP 429. Register a client and send a fixed **User-Agent** to get about 2.5× the limit. Space requests about 1 s apart, don't retry on 429, and back off instead.
- This sets the poll budget. Per league every ~30 s: 1× `liveScoring`, plus 1× `nfl_sched` (conditional GET). Everything else gets cached.

### Findings from the first live recording (2026-11-01, week 8)

- **`nfl_sched_{W}.json` is too slow for announcements.** It showed every game as not started until at least 12 minutes after kickoff. Later it ran about 10 minutes behind ESPN: at 18:55 UTC its `lastUpdate` was 18:45:53, and it still showed the end of the first quarter while ESPN was in the second quarter. **ESPN's scoreboard has to be the main source for NFL game state** (score, clock, possession, red zone). Keep MFL's file only as a backup and to cross-check its week and game list.
- **`liveScoring` updates player points in batches.** In the 2026-W08 recordings, player scores changed only about every 200 seconds, though the file changed on every poll because of game clocks. The feed-health popover shows when MFL scores last changed.
- **Not every fantasy-point jump is a play.** At kickoff, every starting defense jumped by about 10 points, from "0 points allowed" scoring. The comparison logic must not treat fantasy-point changes alone as scoring plays. Announce from NFL events, then attach the fantasy impact.
- **ESPN posts touchdowns before the try.** The touchdown play first shows +6. A minute or two later, the same play ID is updated in place to +7 or +8. ESPN's `scoringPlays` list often keeps the old score and text, so take scores from the drives' play-by-play. `EventDiffer` announces a +6 touchdown without a score line, then follows up only on a missed try or a two-point conversion.
- **Possession blinks after scores and timeouts.** The scoreboard sends one snapshot with no possession, then the same team again with a stale red-zone flag. Treating "no possession" as "no change" removed the duplicate red-zone calls.
- **The field strip only trusts live downs.** The scoreboard's `situation` has `yardLine` (counted from the home team's goal line; true for all 1,511 snapshots with a spot in the week 8 recording), `possession`, `down`, `distance`, `downDistanceText`, `possessionText` and `lastPlay`, and each competitor's `team.color`/`alternateColor`. At halftime there's no possession and a stale yard line; right after a score the yard line is 0 or 100; on kickoffs, tries and timeouts `down` is -1 and `isRedZone` stays on. So `GameState.fieldMarkers` draws the direction, line to gain and red zone only for a down of 1 or more with a team in possession, otherwise just the spot, and nothing outside live play. On live downs, "within 20 yards of the goal" matched `isRedZone` every time. DAL, NE and SEA share a primary color (as do LV and PIT), so when two are too close the home end zone uses its alternate color.
- **Play text needs care.**
  - Names are abbreviated ("T.Parker"). Expand them through MFL's player database, which includes defensive players. Match last name, first initials and team, and ignore suffixes, since ESPN drops "Jr.".
  - Reviewed plays keep the original call followed by "…REVERSED." and the corrected call; parse only the last call.
  - "RECOVERED" is usually uppercase.
  - Strip-sacks have their own play type, "Sack Opp Fumble Recovery".
  - In summary text, a defensive or return touchdown reads "Name N Yd Interception Return". A fumble the offense recovers in its own end zone also uses that wording, so compare the scoring team with the team on offense.
- **Plays in a drive aren't in order,** and the current drive can repeat the last previous one. Sort by `sequenceNumber` and remove duplicates by ID.
- **Scope matters for noise.** Across 8 early games, "all games" gave about 60 announcements in 80 minutes. Most were red-zone entries and sacks, so the app needs per-event-type toggles.

- **Injury changes can't be found from timestamps.** ESPN re-dates old injury entries mid-game (a suspension was re-stamped during a game in the week 8 recording), so `InjuryTracker` compares designations between fetches instead. Three signals turn a name red: MFL's designation changed after the player's kickoff; ESPN's live-game list changed between two fetches of the same game; or the play-by-play says "ARZ-J.Love was injured during the play." with no later "** Injury Update: ARZ-J.Love has returned to the game." A designation disappearing is never flagged. The first fetch only sets a baseline.
- **Row order has to be stable.** Sorting players by points made rows reshuffle on every update; they're sorted by position, then name.

### Valuing a play

MFL's `liveScoring` can't say what one play was worth: its points move every few minutes and often lump plays together. So big plays are valued in Core, play by play, with the league's own rules:

1. **`PlayStats`** reads one ESPN play's text into MFL stat codes per player (`CC`/`CY`/`#C`/`RC` for a catch, `PY`/`#P`/`PS` for the pass, `RY`/`#R`/`RS` for a run, `FG` with its length, `IN`/`IC`, `SK` split in halves, kick and punt returns, laterals, fumbles and who recovered them, two-point tries and the extra point) and per team unit for defenses. It uses `rawText` (the drive's play text; ESPN swaps in summary text on scoring plays), only the last call after "REVERSED.", and drops plays that end in "No Play" or "NULLIFIED". Offense and defense come from `start.team.id` and the team codes in the text (`BLT`, `CLV`, `ARZ`, `HST` included).
2. **`ScoringRules`** scores those stats for a position. Length events add their rule when the length is in range; counted stats use per-unit rules whose range starts at 0 or 1. Flat rules on counts (bonuses such as "300+ passing yards") and game-total tiers (`TPA`, `DIF`, yardage-allowed) depend on the whole game and are skipped.
3. **`PlayValuer`** matches the text's names ("T.Higgins", "Bri.Thomas", "A.St. Brown") to the starters in my matchup through `PlayerNames` and returns a `FantasyImpact` for each starter worth more than the threshold (strictly; losses never count), biggest first, mine first on a tie.
4. **`EventDiffer`**, given a valuer, attaches the impacts to the play's own event (so a big touchdown is still one call) or emits `.bigPlay` for an otherwise silent play. Freshness and dedupe are unchanged, and with no valuer nothing changes.

Checked against MFL with `gameannouncer-replay --all-starters --big-only`: in the week 8 recording 16 of 24 big-play estimates equalled the next MFL score change exactly; every other one was explained by MFL folding another play into the same batch (a two-point catch, a short run) or by a recording gap. In week 13 one estimate was 0.5 high because ESPN later cut a catch from 42 to 37 yards; the estimate is the play as first described.

### Dev tools

- `gameannouncer-record`: saves live responses to `Fixtures/` (ignored by git).
- `gameannouncer-replay <week dir> --franchise <franchise ID> [--scope all|myGames|myPlayers] [--speak] [--from 13:00 --to 14:00]`: replays recordings through `EventDiffer` and prints or speaks the announcements. With the league's rules (`--rules FILE`, or `rules-<league>.json` in the week dir) it also values big plays (`--threshold`, default 5), and after each estimate prints the first change in that player's MFL score at least 45 s after the play. `--all-starters` values plays for every starter in the league; `--big-only` prints only big plays.
- `GameAnnouncer` (SwiftUI app): `swift run GameAnnouncer -leagueID <league ID> -franchiseID <franchise ID>`. With no arguments it shows a league setup screen, and choices persist in UserDefaults. Add `-muted YES` for silent testing. `-demo YES` shows a fictional league (`DemoData.swift`) with no network access and saves no settings. `-snapshotDir <folder> [-snapshotAppearance light|dark]` sizes the window, captures each tab with `screencapture` once data has loaded, and quits. That's how the README screenshots in `docs/screenshots/` are made, and it needs Screen Recording permission for the launching terminal. `-snapshotSettings YES` also captures the Settings window.
  - Built with SwiftPM and Xcode's toolchain. Binaries land in `swift build --show-bin-path` (`.build/out/Products/Debug`). The Command Line Tools alone can't build the app: in this SDK `@State` is a macro whose plugin ships only with Xcode.
  - Tabs follow the original's documented views: Fantasy Games (the matchup list, with each matchup's starters side by side), NFL Games (score, clock, possession, red zone, and your and your opponents' starters in each game), and Touchdowns & Plays (the event log, with spoken entries marked). The status bar has the original's countdown to the next refresh. A now-speaking strip and a big-play banner sit between the toolbar and the tabs, and a Live Calls column (`TickerView`, compact `PlayRow` cards) sits beside the Fantasy and NFL tabs; it hides below about 1140pt of window width and comes back at 1180pt.
- `scripts/make-app.sh [--open | --zip]`: builds `dist/GameAnnouncer.app` (universal release build for Apple Silicon and Intel, `Support/Info.plist`, bundle ID `com.darcuri.gameannouncer`, ad-hoc signed). The icon is drawn in code (`AppIcon.swift`), rendered with `GameAnnouncer --render-icon`, and packed into `AppIcon.icns`; `swift run` builds use the same artwork as their Dock icon. The bundled app keeps settings under its bundle ID and copies them over from `swift run`'s "GameAnnouncer" defaults on first launch. `--zip` also writes `dist/GameAnnouncer-<version>.zip` and its SHA-256, taking the version from `Support/Info.plist`.
- `swift test`: runs the tests.
- `scripts/configure-github.sh`: run once right after making the repo public. It applies rulesets (no force-push or deletion of `main`; pull requests with passing CI, which admins can bypass; immutable `v*` tags), secret scanning with push protection, private vulnerability reporting, Dependabot alerts, and approval before CI runs on outside contributors' pull requests. GitHub's free plan only allows these on public repos.

## Proposed architecture

Use native **Swift + SwiftUI**, macOS 14+. The app runs as a window plus a menu-bar extra, and speech comes from `AVSpeechSynthesizer`, with no extra dependencies. (Electron or Tauri would work, but they add weight and give worse system-voice access for no gain.)

```
┌──────────────────────── Providers (actors, polling) ────────────────────────┐
│ MFLClient            NFLGameFeed (MFL nfl_sched)     PlayFeed (ESPN, opt.)    │
│  league/rosters/      ETag poll 15-30s                summary per *live* game │
│  players(cache)/      → GameState snapshots          → Play snapshots        │
│  liveScoring 30s                                                              │
└───────┬──────────────────────┬───────────────────────────────┬───────────────┘
        ▼                      ▼                               ▼
┌──────────────────────── Snapshot store (in-memory, @Observable) ─────────────┐
│ League, Franchises, Matchups, Players(id-map MFL↔ESPN), NFLGames, Plays      │
└───────┬──────────────────────────────────────────────────────────────────────┘
        ▼
┌─ EventDiffer ──────────────────────────────────────────────────────────────┐
│ prev snapshot vs new → [GameEvent]: touchdown, fieldGoal, safety, redZone,  │
│ turnover, sack, gameStart/half/final, fantasyLeadChange, bigPlayerSwing     │
│ dedupe by stable key (gameId+playId or gameId+score+clock)                  │
└───────┬────────────────────────────────────────────────────────────────────┘
        ▼
┌─ RelevanceFilter ─┐   ┌─ AnnouncementQueue ───────────────────────────────┐
│ all games / my    │──▶│ priority, coalescing, rate limit, quiet mode,     │
│ games / my players│   │ templates → AVSpeechSynthesizer + optional chime  │
│ / opponent's      │   │ + UNUserNotification banner                       │
└───────────────────┘   └───────────────────────────────────────────────────┘
        ▼
┌─ SwiftUI views ─────────────────────────────────────────────────────────────┐
│ Matchups board · Matchup detail (starters, pts, yet-to-play, pace) ·        │
│ NFL games grid (score, clock, possession, red zone) · Event ticker/log ·    │
│ Menu-bar extra (my score vs opp) · Settings                                 │
└─────────────────────────────────────────────────────────────────────────────┘
```

### Components

1. **`MFLClient` (actor).** Resolves the host, handles auth and the User-Agent, serializes requests (≥1 s apart), and backs off on 429. Its typed `Codable` models need lenient decoding, because MFL returns one-element arrays as objects and numbers as strings. Write a `@OneOrMany` property wrapper for this early.
2. **`PlayerCache`.** Store the `players` DB on disk (SQLite/GRDB or a JSON file) and refresh it daily with `SINCE`. Keep MFL→ESPN ID maps.
3. **`GameClock` / scheduler.** Poll adaptively: ~30 s (or faster for `nfl_sched` via ETag) only while a game is `INPROG`. Otherwise sleep until the next kickoff. This keeps the app quiet on Tuesdays and helps with rate limits.
4. **`EventDiffer`.** This is the core of the app and should be pure and fully unit-tested with recorded snapshots. It needs a stable dedupe key so a TD isn't announced twice, and it has to handle **score corrections and reversals**: if a TD is overturned and the score drops, emit a "correction" event or suppress it.
5. **`RelevanceFilter`.** Settings decide the scope: all games, games involving my starters, games involving my starters plus my opponent's, or my players only. It also controls which event types are spoken.
6. **`Announcer`.** A queue with priority, so your player's TD beats a random FG. It coalesces simultaneous events ("Touchdowns in Buffalo and Detroit"), uses templates, offers voice choice (`AVSpeechSynthesisVoice.speechVoices()`, including Siri/Premium voices), and can play an optional NFL-team chime. Its "Quiet" toggle lives in the menu-bar extra. Possible later addition: a fantasy context line ("…that's 9.4 points for your team, now up by 3"). Commentators (`Persona` in Core) bundle a voice locale with preferred voice names, rate, pitch and an `AnnouncementStyle`; the voice is resolved at speak time (Premium > Enhanced > Standard), and the persona ID is saved rather than a voice ID, which changes when a better voice is downloaded.
7. **Persistence.** Keep settings in `UserDefaults`, secrets in Keychain, and an event log for the current week so you can see what you missed.

### Announcement fidelity tiers

| Tier | Data | Example |
|---|---|---|
| A — MFL only | `nfl_sched` + `liveScoring` deltas | "Touchdown, Green Bay. Packers lead 14–10." / "Buffalo in the red zone." / "Your player Josh Jacobs +7.2 points." |
| B — + ESPN | `summary.scoringPlays`, drives | "Touchdown Green Bay: Matthew Golden 24-yard pass from Jordan Love." / sacks / interceptions |

Ship Tier A first, then add B behind a `PlayFeed` protocol so ESPN can be swapped for a paid feed.

### Risks

- **Undocumented endpoints.** Neither the ESPN API nor MFL's `fflnetdynamic` files are formal contracts. Isolate each behind a protocol and record fixtures.
- **Latency.** MFL live data lags real TV by roughly 30–90 s. Announcements will come after the broadcast; this was also true of the original.
- **Rate limits during games.** Register the client and use adaptive polling.
- **Custom scoring.** `liveScoring` already applies league rules, so totals always come from MFL. The one exception is valuing a single play for big plays (see "Valuing a play"), which reads the league's rules export; anything it can't value per play is skipped rather than guessed.
- **Multiple matchups per week.** Some leagues play two games a week, so the same franchise appears in two `liveScoring` matchups. Model matchups as a list per franchise, never as "my opponent".

## Suggested build order

1. CLI spike: fetch `mfl_status`, `league`, `liveScoring`, `nfl_sched_W` and record JSON fixtures during a live Sunday.
2. `EventDiffer` + tests against fixtures.
3. `Announcer` with `AVSpeechSynthesizer`, plus settings.
4. SwiftUI matchups and NFL games views, plus the menu-bar extra.
5. ESPN `PlayFeed` (Tier B) and ID mapping.
6. Polish: notifications, event log, voices, team chimes.
