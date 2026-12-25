import SwiftUI
import GameCore
import Simulation

enum SettingsPage: String, Hashable, Identifiable {
    case account, notifications, spending, privacy, help

    var id: String { rawValue }

    var title: String {
        switch self {
        case .account: return "Account"
        case .notifications: return "Notifications"
        case .spending: return "Ask before spending"
        case .privacy: return "Privacy and data"
        case .help: return "Help and support"
        }
    }
}

struct SettingsPageScreen: View {
    let page: SettingsPage
    @Environment(GameStore.self) private var store

    var body: some View {
        if page == .help { HelpScreen(showsTutorial: store.engine != nil) } else { screen }
    }

    private var screen: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: MB.Space.xl) {
                HStack(spacing: MB.Space.s) {
                    MBAppBack(color: MB.brass)
                    SettingsTitle(title: page.title)
                    MBAppTools(place: "Settings")
                }
                .mbHeaderRow(inset: 0)
                SettingsPageContent(page: page, embedded: false)
            }
            .padding(.horizontal, MB.Space.page)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .contentMargins(.bottom, MB.Space.l, for: .scrollContent)
        .mbAppPage()
        .mbPhoneStyle(PhoneApp.settings.look)
    }
}

struct SettingsPageContent: View {
    let page: SettingsPage
    let embedded: Bool
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online

    var body: some View {
        switch page {
        case .account: SettingsAccountPage(embedded: embedded)
        case .notifications: SettingsAlerts()
        case .spending: SettingsSpending()
        case .privacy: SettingsPrivacyPage()
        case .help: SettingsHelp(showsTutorial: store.engine != nil)
        }
    }
}

struct SettingsAccountPage: View {
    let embedded: Bool
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online
    @State private var pending: PendingAction?

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.xl) {
            if store.engine != nil && !embedded {
                SettingsGroup {
                    SettingsLinkRow(icon: .person, tint: MBSettingsTint.motion, title: "Profile", detail: "Look, friend code and privacy",
                                    identifier: "settings-profile", action: { store.openProfile() })
                }
            }
            AccountSettingsGroup()
            if store.engine != nil || online.isSignedIn { savedGame }
        }
        .mbConfirm($pending)
    }

    private var savedGame: some View {
        VStack(alignment: .leading, spacing: MB.Space.snug) {
            SettingsGroup(title: "Saved game", inset: 0) {
                Button { askLeave() } label: {
                    SettingsRow(title: leaveTitle, detail: store.engine != nil ? "Your game is saved first." : "", chevron: true) { EmptyView() }
                        .accessibilityElement(children: .combine)
                }
                .buttonStyle(MBRowButtonStyle())
                .accessibilityIdentifier("settings-sign-out")
            }
        }
    }

    private var leaveTitle: String {
        if !online.isSignedIn { return "Back to the start menu" }
        return store.engine != nil ? "Sign out and back to the start menu" : "Sign out"
    }

    private func askLeave() {
        let signedIn: Bool = online.isSignedIn
        let inGame: Bool = store.engine != nil
        if !signedIn { Task { await store.quitToMenu() }; return }
        pending = PendingAction.online(title: "Sign out?",
                                       effect: inGame ? "you become a guest on this device and return to the start menu. Your game is saved first and stays on this device."
                                                      : "you become a guest on this device. Your game stays; your profile and progress wait for you to sign in again.",
                                       button: "Sign out", tone: .info, icon: "rectangle.portrait.and.arrow.right") {
            Task {
                await online.signOut()
                if inGame { await store.quitToMenu() }
            }
        }
    }
}

struct SettingsPrivacyPage: View {
    @Environment(\.openURL) private var openURL
    @State private var sharesUse: Bool = Analytics.shared.sharing

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.xl) {
            SettingsGroup {
                SettingsLinkRow(icon: .lock, tint: MBSettingsTint.privacy, title: "Privacy", detail: "What is stored and why.",
                                identifier: "settings-privacy", action: { openURL(LedgerLinks.privacy) })
                SettingsLinkRow(icon: .document, tint: MBSettingsTint.spending, title: "Terms", detail: "The rules for playing.",
                                identifier: "settings-terms", action: { openURL(LedgerLinks.terms) })
                SettingsRow(icon: .info, tint: MBSettingsTint.privacy, title: "Share how you play", detail: "Which screens are used, to fix and improve the game.") {
                    SettingsSwitch(isOn: $sharesUse, label: "Share how you play")
                        .accessibilityIdentifier("settings-share-use")
                }
            }
            DeleteAccountGroup()
        }
        .onChange(of: sharesUse) { _, on in Analytics.shared.sharing = on }
    }
}
