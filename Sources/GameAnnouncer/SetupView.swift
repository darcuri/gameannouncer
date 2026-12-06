import GameAnnouncerCore
import SwiftUI

/// The original's "Get League" tab: enter a league ID, pick your team. Or skip the league and
/// follow NFL scores only.
struct LeagueSetupView: View {
    @Environment(LiveSession.self) private var session
    @State private var leagueID = ""
    @State private var league: FantasyLeague?
    @State private var franchiseID = ""
    @State private var loading = false
    @State private var error: String?
    @State private var demoError: String?
    @State private var needsSignIn = false
    @State private var signingIn = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Welcome to GameAnnouncer")
                .font(.largeTitle.bold())
            Text("Live scoring and announcements for MyFantasyLeague")
                .font(.title3)
            Text("Enter your MyFantasyLeague league ID: the 5-digit number at the end of your league's home page address.")
                .foregroundStyle(.secondary)
            HStack {
                TextField("League ID", text: $leagueID)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 140)
                    .onSubmit(load)
                Button("Find League", action: load)
                    .disabled(leagueID.count < 4 || loading)
                if loading { ProgressView().controlSize(.small) }
            }
            if let league {
                Picker("Your team in \(league.name)", selection: $franchiseID) {
                    Text("Choose…").tag("")
                    ForEach(league.franchises) { Text($0.name).tag($0.id) }
                }
                .frame(maxWidth: 420)
                Button("Start") {
                    session.mode = .league(id: leagueID.trimmingCharacters(in: .whitespaces), franchiseID: franchiseID)
                    session.restart()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(franchiseID.isEmpty)
            }
            if let error {
                Text(error).foregroundStyle(.red)
            }
            if needsSignIn, !LiveSession.isDemo {
                Button("Sign In to MyFantasyLeague…") { signingIn = true }
            }
            if !LiveSession.isDemo {
                MFLAccountRow(signedOutLabel: "Private league?", onSignedIn: retryAfterSignIn)
                    .frame(maxWidth: 520, alignment: .leading)
            }

            Divider()
                .frame(maxWidth: 520)
                .padding(.vertical, 8)

            Text("No league, or just looking?")
                .font(.headline)
            Text("Follow every NFL game's score and hear touchdowns, turnovers and red-zone trips called, without fantasy matchups. You can set up a league later in Settings.")
                .foregroundStyle(.secondary)
                .frame(maxWidth: 520, alignment: .leading)
            HStack {
                Button("Continue Without a League") {
                    session.mode = .scoresOnly
                    session.restart()
                }
                if !LiveSession.isDemo {
                    Button("Try the Demo", action: tryDemo)
                        .help("A made-up league mid-Sunday, in its own window. Your settings are left alone.")
                }
            }
            if let demoError {
                Text(demoError).foregroundStyle(.red)
            }
            Spacer()
        }
        .padding(32)
        .frame(maxWidth: .infinity, alignment: .leading)
        .sheet(isPresented: $signingIn) {
            MFLSignInView(reason: error, onSignedIn: retryAfterSignIn)
        }
    }

    private func retryAfterSignIn() {
        if leagueID.trimmingCharacters(in: .whitespaces).count >= 4 { load() }
    }

    private func tryDemo() {
        demoError = nil
        Task {
            do {
                try await DemoLauncher.launch()
            } catch {
                demoError = "Couldn't start the demo: \(error.localizedDescription)"
            }
        }
    }

    private func load() {
        loading = true
        error = nil
        needsSignIn = false
        let id = leagueID.trimmingCharacters(in: .whitespaces)
        Task {
            defer { loading = false }
            do {
                let client = session.mflClient(year: Calendar.current.component(.year, from: .now), leagueID: id)
                league = try JSONDecoder().decode(FantasyLeague.self, from: try await client.league())
            } catch MFLAuthError.signInRequired {
                league = nil
                needsSignIn = LiveSession.apiKey == nil
                self.error = session.mflAccount == nil
                    ? "League \(id) is private. Sign in to MyFantasyLeague to load it."
                    : "Your sign-in doesn't cover league \(id), or it has expired. Sign in again."
            } catch {
                league = nil
                self.error = "Couldn't load league \(id). Check the ID, or sign in if the league is private."
            }
        }
    }
}

/// The League section of Settings: the league and team, or scores only, and a way to change it.
struct LeagueSettings: View {
    @Environment(LiveSession.self) private var session

    var body: some View {
        switch session.mode {
        case .scoresOnly:
            LabeledContent("League", value: "Not using a league")
            Text("Scores only: every NFL game's score and plays, and every game is announced.")
                .font(.callout)
                .foregroundStyle(.secondary)
            Button("Set Up League…") {
                session.mode = .notSet
                session.restart()
            }
        case .league, .notSet:
            LabeledContent("League", value: session.league?.name ?? session.leagueID ?? "—")
            LabeledContent("Your team", value: session.franchiseID.map(session.franchiseName) ?? "—")
            Button("Change League…") {
                session.mode = .notSet
                session.restart()
            }
            if !LiveSession.isDemo {
                MFLAccountRow()
            }
        }
    }
}
