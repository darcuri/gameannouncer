# GameAnnouncer

**Live scoring and announcements for MyFantasyLeague**, on the Mac.

Live fantasy football scoring for [MyFantasyLeague](https://www.myfantasyleague.com) leagues, with spoken play-by-play announcements. It's inspired by MFL's old Windows GameDay program, which called out touchdowns, field goals, red-zone trips and sacks as they happened.

> Not affiliated with or endorsed by MyFantasyLeague, ESPN or the NFL.

## What it does

*Screenshots use a fictional demo league (`GameAnnouncer -demo YES`).*

### Fantasy Games

Every matchup in your league, with live scores. Select one to see a scoreboard card (both scores, the margin, and how many of each team's starters are live, yet to play or final), then both teams' starters side by side, with points broken down by scoring category ("235 Passing Yards 9.40"), the NFL score once their game has kicked off, and the game clock. Each player has their ESPN headshot, ringed by where their game is: a faint line before kickoff, their team's color while it's on, gold when their team has the ball, and pulsing red in the red zone (no ring once it's over). Players stay in a fixed order (position, then name), so rows don't jump around as scores change. Settings add jersey numbers and can turn headshots off, which brings back a plain row with 🏈 for the ball and red 🏈 for the red zone.

Injury badges next to a name show the designation: Q, D, O, IR, SUS and so on. The name turns red if the status changes during the player's game, or if the play-by-play says they were hurt on a play and they haven't returned. Hover a badge for the details, and click a name for the latest news on that player (team defenses have none).

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/fantasy-dark.png">
  <img alt="Fantasy Games tab: the league's matchups, with both teams' starters, live points and game status" src="docs/screenshots/fantasy-light.png">
</picture>

### NFL Games

Every game this week with score, records, clock, TV network, possession and red zone, each team shown as a monogram in its colors, plus which of your starters and your opponents' are playing in it. Live games get a field strip: the ball's spot, the down and distance, the line to gain, which way the offense is going, red-zone shading and the last play. Player rows on the Fantasy Games tab show a thin version of it while that player's side of the ball is on the field: offense when their team has the ball, defense when the other team does.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/nfl-dark.png">
  <img alt="NFL Games tab: live, final and upcoming games with red-zone badges and each game's fantasy starters" src="docs/screenshots/nfl-light.png">
</picture>

### Touchdowns & Plays

A running log of scores, turnovers, sacks and red-zone trips. Each is a card with the team's monogram, a TD, FG, INT, FUM, SACK or RZ badge, and a tag when it involves your players or your opponent's. Filter by All, Scores, Turnovers & Sacks, Red Zone or Mine; each filter shows its count. While you're on another tab, the tab titles count new plays and, for NFL Games, new scores.

The latest calls also run in a Live Calls column beside Fantasy Games and NFL Games when the window is wide enough. Click a call's speaker to hear it again, even when muted. Toggle the column from the toolbar or View › Show Live Calls (⌥⌘T).

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/plays-dark.png">
  <img alt="Touchdowns & Plays tab: a log of touchdowns, field goals, sacks, turnovers and red-zone trips" src="docs/screenshots/plays-light.png">
</picture>

### Announcements

Every play in the log is spoken with macOS's built-in voices, for example:

- "Touchdown, Seattle Seahawks Defense, Kendrick Monroe, 38 yard interception."
- "Sack, Buffalo Bills, Caleb Dunn sacked by Victor Okafor for 7 yards."

"Field goals" is its own toggle, separate from touchdowns and other scores. You can announce every NFL game, only games with your matchup's starters, or only plays by those starters. Each type of announcement can be turned off, or pick a **Preset**: Everything, Scores only, or My players only (any other mix shows as Custom).

**Big plays.** With a league, the app values each play with your league's own scoring rules (it can't wait for MFL, which updates points in batches every few minutes). A single play worth more than 5.0 points to a starter in your matchup, yours or your opponent's, is called even if its type is muted:

- "Big play! Ashton Jeanty, 45 yard catch from Kirk Cousins, worth 5.5 points for your Ashton Jeanty."
- "Touchdown, Cincinnati Bengals! Tee Higgins 17 yard pass from Joe Burrow. Worth 8.7 points for your Tee Higgins, 5.6 for their Joe Burrow."

Change the threshold in Settings › Announcements ("More than 5.0 points", 1 to 20 in half points), or turn Big plays off. Big plays get a "BIG PLAY · 5.5 PTS" banner, count as big plays for the sound, and are marked BIG in the play log. Plays that lose points never count. The estimate is the play as ESPN first describes it; if ESPN later changes the yardage, MFL's final number can differ a little. If the league's rules can't be loaded, big plays turn off and the setting says why. They aren't available in scores-only mode.

Pick a commentator in Settings or from the toolbar: six styles, from a steady American booth voice to a dry London one, each with its own pace, pitch and way of calling big plays ("TOUCHDOWN!" or a calmer read). The app uses the best installed voice for each and suggests downloading a Premium or Enhanced voice if only a standard one is available. Fine-tune adjusts speed and pitch or picks a specific system voice.

While an announcement is being spoken, a strip under the toolbar shows it, how many more are queued, and a Stop button that also clears the queue. Touchdowns, safeties, interceptions and lost fumbles in your announcement scope also get a banner for a few seconds, even when muted.

An optional sound (a whistle, horn or chime, made by the app) can play before big plays or before every call; it finishes before the voice starts. **Test Live Call** in Settings › Announcements runs a sample touchdown through the banner, strip, sound and voice, even when muted.

Scores refresh every 30 seconds while games are on. Between game windows, the app waits until shortly before the next kickoff. The status bar shows the current refresh speed and how the feeds are doing (Healthy, Degraded or Down); click it for each source's last success, success rate, and when MFL's fantasy points last changed (MFL updates them in batches every few minutes).

### Settings

Settings is split into Commentator, Announcements, League, Display and General. Display has the appearance: Automatic, Light, Dark, High Contrast Light, High Contrast Dark, or Midnight (true black). General can keep the display awake while games are live (also in the View menu).

## Requirements

- macOS 14 or later
- Xcode 26 or later to build. The Command Line Tools alone aren't enough, because SwiftUI's `@State` macro ships only with Xcode.

## Build and run

```bash
git clone https://github.com/darcuri/gameannouncer.git
cd gameannouncer
scripts/make-app.sh --open   # builds and opens dist/GameAnnouncer.app
```

Or run it straight from the source tree:

```bash
swift run GameAnnouncer
```

On first launch, enter your league ID and pick your team. You can also **Continue Without a League** to follow every NFL game's score and calls without fantasy matchups, or **Try the Demo**, which opens a separate copy of the app with a fictional league and saves nothing; Exit Demo brings you back.

### Finding your league ID

Open your league's home page on myfantasyleague.com. The league ID is the number at the end of the address, for example `https://www##.myfantasyleague.com/2026/home/12345`.

### Private leagues

Public leagues work as is. For a private league, click **Sign In…** on the setup screen or in Settings › League and use your MyFantasyLeague username and password. The password goes only to MyFantasyLeague over HTTPS; the app keeps the username and MFL's session cookie in your Keychain, never the password. Sign Out removes them.

Alternatively, get an API key from **Help → Developer's API** on your league's site and run the app with it in the `MFL_APIKEY` environment variable, which takes precedence over a sign-in:

```bash
MFL_APIKEY=your-key swift run GameAnnouncer
```

## Development

```bash
swift test                            # unit tests
swift run gameannouncer-record --league ID  # record live API responses to Fixtures/ during games
swift run gameannouncer-replay Fixtures/2026-W08 --franchise ID --speak   # replay recordings through the announcer
swift run gameannouncer-replay Fixtures/2026-W13 --all-starters --big-only  # check big-play estimates against MFL
swift run GameAnnouncer -demo YES     # fictional league; no network, saves no settings
```

To regenerate the screenshots (needs Screen Recording permission for your terminal):

```bash
for look in light dark; do
  swift run GameAnnouncer -demo YES -snapshotDir /tmp/shots -snapshotAppearance $look   # add -snapshotSettings YES for each Settings pane
done
for f in /tmp/shots/*.png; do sips -Z 1600 "$f" --out "docs/screenshots/$(basename "$f")"; done
```

[ARCHITECTURE.md](ARCHITECTURE.md) covers the data sources, the event detection and what was learned from recording live games.

## Data sources

- **MyFantasyLeague's [public API](https://api.myfantasyleague.com/2026/api_info):** league, rosters, players (including jersey numbers and ESPN IDs), the league's scoring rules, injury designations and live fantasy scoring.
- **ESPN's public scoreboard and game summary endpoints:** NFL game state, play-by-play and live injury lists. These are undocumented and may change without notice.
- **ESPN's team rosters** (`site.api.espn.com/apis/site/v2/sports/football/nfl/teams/{team}/roster`), for jersey numbers, which are more current than MFL's. Also undocumented and unofficial.
- **ESPN's player news feed** (`site.api.espn.com/apis/fantasy/v2/games/ffl/news/players`), for the news popover. Also undocumented and unofficial.
- **ESPN's image CDN** (`a.espncdn.com/i/headshots/nfl/players/full/<espn id>.png`, and team logos for defenses), for headshots. Loaded once per run and cached in memory.

## Privacy

Your league ID, team and preferences are stored only on your Mac, and an MFL sign-in only in your Keychain. The app talks only to MyFantasyLeague and ESPN, and collects nothing.

## License

[MIT](LICENSE)
