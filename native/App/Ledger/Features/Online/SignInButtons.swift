import SwiftUI
import AuthenticationServices

struct SignInButtons: View {
    @Environment(GameStore.self) var store
    @Environment(OnlineSession.self) private var online
    @State private var nonce: String = ""
    @State private var checked = false

    var body: some View {
        VStack(spacing: Theme.Space.s) {
            if !checked {
                SignInPlaceholder()
                SignInPlaceholder()
            } else {
                if online.signInOptions.contains(.apple) {
                    SignInWithAppleButton(.continue) { (request: ASAuthorizationAppleIDRequest) in
                        nonce = AppleNonce.make()
                        request.requestedScopes = [.email]
                        request.nonce = AppleNonce.hash(nonce)
                    } onCompletion: { (result: Result<ASAuthorization, Error>) in
                        finishApple(result)
                    }
                    .signInWithAppleButtonStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 48, maxHeight: 48)
                    .clipShape(Capsule())
                    .disabled(online.isLinking)
                    .transition(.mbCard)
                    .accessibilityIdentifier("sign-in-apple")
                }
                if online.signInOptions.contains(.google) {
                    Button {
                        MBHaptics.play(.tick)
                        Task { await online.connect(.google, engine: store.engine) }
                    } label: { Text("Continue with Google").frame(maxWidth: .infinity) }
                        .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                        .environment(\.mbButtonLoading, online.isLinking)
                        .disabled(online.isLinking)
                        .transition(.mbCard)
                        .accessibilityIdentifier("sign-in-google")
                }
                if online.signInOptions.isEmpty {
                    Text("Sign-in is not available right now. Your game stays on this phone.").mbText(.caption)
                        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .animation(MBMotion.enter, value: checked)
        .task {
            await online.loadSignInOptions()
            checked = true
        }
    }

    private func finishApple(_ result: Result<ASAuthorization, Error>) {
        switch result {
        case .success(let auth):
            guard let credential = auth.credential as? ASAuthorizationAppleIDCredential, let data = credential.identityToken,
                  let token = String(data: data, encoding: .utf8), !nonce.isEmpty else {
                online.problem = "Sign in with Apple did not finish. Try again."
                return
            }
            let raw: String = nonce
            // Apple's one-time code, kept until the server has exchanged it so the Apple authorisation can be revoked when the account is deleted.
            AppleAuthCode.hold(credential.authorizationCode.flatMap { (d: Data) -> String? in String(data: d, encoding: .utf8) })
            Task { await online.connect(.apple(idToken: token, nonce: raw), engine: store.engine) }
        case .failure(let error):
            if (error as? ASAuthorizationError)?.code == .canceled { return }
            online.problem = "Sign in with Apple did not finish. Try again."
        }
    }
}

private struct SignInPlaceholder: View {
    @Environment(\.mbMotion) private var motion
    @State private var lit = false

    var body: some View {
        Capsule()
            .fill(MB.well)
            .overlay(Capsule().strokeBorder(MB.hairFaint, lineWidth: MB.Stroke.hair))
            .frame(maxWidth: .infinity, minHeight: 44, maxHeight: 44)
            .opacity(lit ? 1.0 : 0.6)
            .onAppear {
                guard !motion.reduceMotion else { return }
                withAnimation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true)) { lit = true }
            }
            .accessibilityHidden(true)
    }
}

extension AccountChoice: Identifiable {
    var id: String {
        switch self {
        case .confirmSignIn(let provider): return "confirm-\(provider.title)"
        case .chooseGame(let offer): return "choose-" + offer.playerID
        }
    }
}

struct AccountChoiceHost: ViewModifier {
    @Environment(GameStore.self) var store
    @Environment(OnlineSession.self) private var online

    private var choice: Binding<AccountChoice?> {
        Binding(get: { online.accountChoice }, set: { (value: AccountChoice?) -> Void in online.accountChoice = value })
    }

    private var hasLocalGame: Bool { store.engine != nil || store.hasSavedGame }
    private let leftBehind = "The online profile made on this phone is left behind."

    func body(content: Content) -> some View {
        content.mbSheet(item: choice, title: { (_: AccountChoice) -> String in title }, detent: .fit) { (choice: AccountChoice) in
            VStack(spacing: Theme.Space.m) {
                switch choice {
                case .confirmSignIn: confirm
                case .chooseGame(let offer): chooser(offer)
                }
            }
            .padding(Theme.Space.m)
        }
    }

    private var confirm: some View {
        VStack(spacing: Theme.Space.m) {
            Text("Sign in to it to use that profile and its saved game on this phone. " + leftBehind).mbText(.body)
            Button("Sign in to that account") { Task { await online.offerSwitch(.google) } }
                .buttonStyle(MBPrimaryButtonStyle(size: .regular))
            cancel
        }
    }

    private var cancel: some View {
        Button("Cancel") { online.cancelAccountChoice() }
            .buttonStyle(MBQuietButtonStyle(role: .cancel))
    }

    @ViewBuilder private func chooser(_ offer: AccountSwitchOffer) -> some View {
        if let game = offer.savedGame {
            HStack(alignment: .top, spacing: Theme.Space.s) {
                if hasLocalGame { phoneCard }
                accountCard(game)
            }
            VStack(spacing: Theme.Space.s) {
                if hasLocalGame {
                    Button("Keep this phone's game") { Task { await online.finishSwitch(offer, loadGame: false, store: store) } }
                        .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                }
                Button("Load the account's game") { Task { await online.finishSwitch(offer, loadGame: true, store: store) } }
                    .buttonStyle(MBPrimaryButtonStyle(size: .regular))
            }
        } else {
            if hasLocalGame { phoneCard }
            Text("The account has no saved game, so this phone's game is saved to it.").mbText(.body)
            Button("Switch to this account") { Task { await online.finishSwitch(offer, loadGame: false, store: store) } }
                .buttonStyle(MBPrimaryButtonStyle(size: .regular))
        }
        Text(leftBehind).mbText(.caption)
        cancel
    }

    private var phoneCard: some View {
        let summary: SaveSummary? = store.currentSaveSummary()
        return careerCard(title: "This phone") {
            if let summary {
                Text(summary.playerName).mbText(.name)
                Text("Week \(summary.week + 1)").mbText(.caption)
                if let currency = store.engine?.homeCurrency {
                    MBMoney(amount: summary.netWorth, currency: currency, role: .rowFigure)
                }
            }
        }
    }

    private func accountCard(_ game: AccountGameInfo) -> some View {
        careerCard(title: "The account") {
            if let name = game.title { Text(name).mbText(.name) }
            if let week = game.week { Text("Week \(week)").mbText(.caption) }
            Text("Saved " + game.updatedAt.formatted(date: .abbreviated, time: .shortened)).mbText(.caption)
        }
    }

    private func careerCard<C: View>(title: String, @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.xs) {
            Text(title).mbText(.overline, color: MB.inkSoft)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Theme.Space.m)
        .mbCard(lift: .flat)
    }

    private var title: String {
        switch online.accountChoice {
        case .confirmSignIn(let provider)?: return "This \(provider.title) account already has a Ledger account"
        case .chooseGame(let offer)?: return "Switch to " + (offer.name.map { "\($0)'s account" } ?? "your account") + "?"
        case nil: return ""
        }
    }
}
