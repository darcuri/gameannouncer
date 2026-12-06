import GameAnnouncerCore
import SwiftUI

/// MyFantasyLeague sign-in, for private leagues. Shown as a sheet.
struct MFLSignInView: View {
    @Environment(LiveSession.self) private var session
    @Environment(\.dismiss) private var dismiss
    /// Why it's being asked for, e.g. an expired sign-in.
    var reason: String?
    var onSignedIn: () -> Void = {}

    @State private var username = ""
    @State private var password = ""
    @State private var busy = false
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Sign In to MyFantasyLeague")
                .font(.title2.bold())
            Text(reason ?? "Private leagues need a signed-in league member.")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Form {
                TextField("Username", text: $username)
                    .textContentType(.username)
                SecureField("Password", text: $password)
                    .textContentType(.password)
                    .onSubmit(signIn)
            }
            .disabled(busy)
            Text("Your password goes only to MyFantasyLeague, over HTTPS, and isn't saved. GameAnnouncer keeps MyFantasyLeague's sign-in cookie in your keychain.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if let error {
                Text(error)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                if busy { ProgressView().controlSize(.small) }
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Sign In", action: signIn)
                    .keyboardShortcut(.defaultAction)
                    .disabled(busy || username.trimmingCharacters(in: .whitespaces).isEmpty || password.isEmpty)
            }
        }
        .padding(24)
        .frame(width: 420)
        .onAppear { username = session.mflAccount?.username ?? username }
    }

    private func signIn() {
        guard !busy, !username.isEmpty, !password.isEmpty else { return }
        busy = true
        error = nil
        Task {
            defer { busy = false }
            do {
                try await session.signIn(username: username, password: password)
                password = ""
                dismiss()
                onSignedIn()
            } catch {
                // Network errors read best localized; the app's own errors describe themselves.
                self.error = (error as? URLError)?.localizedDescription ?? String(describing: error)
            }
        }
    }
}

/// Who's signed in to MFL, with Sign In… or Sign Out. For the setup screen and Settings.
struct MFLAccountRow: View {
    @Environment(LiveSession.self) private var session
    /// The label beside Sign In… when nobody's signed in.
    var signedOutLabel = "MyFantasyLeague"
    var onSignedIn: () -> Void = {}
    @State private var signingIn = false

    var body: some View {
        Group {
            if LiveSession.apiKey != nil {
                LabeledContent("MyFantasyLeague", value: "Using MFL_APIKEY")
                    .help("The MFL_APIKEY environment variable is set, so it's used instead of a sign-in.")
            } else if let account = session.mflAccount {
                LabeledContent("MyFantasyLeague") {
                    HStack {
                        Text("Signed in as \(account.username)")
                        Button("Sign Out") { session.signOut() }
                    }
                }
            } else {
                LabeledContent(signedOutLabel) {
                    Button("Sign In…") { signingIn = true }
                        .help("Private leagues need a signed-in league member")
                }
            }
        }
        .sheet(isPresented: $signingIn) {
            MFLSignInView(onSignedIn: onSignedIn)
        }
    }
}
