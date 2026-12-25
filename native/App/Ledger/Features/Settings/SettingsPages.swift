import SwiftUI
import GameCore
import Simulation

enum SettingsPage: String, Hashable, Identifiable {
    case account, notifications, spending, colours, textSize, privacy, help

    var id: String { rawValue }

    var title: String {
        switch self {
        case .account: return "Account"
        case .notifications: return "Notifications"
        case .spending: return "Ask before spending"
        case .colours: return "Colours and motion"
        case .textSize: return "Text size"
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
        VStack(spacing: 0) {
        HStack(spacing: MB.Space.s) {
            MBAppBack(color: MB.brass)
            SettingsTitle(title: page.title)
            MBAppTools(place: "Settings")
        }
        .mbHeaderRow()
        ScrollView {
            VStack(alignment: .leading, spacing: MB.Space.xl) {
                SettingsPageContent(page: page, embedded: false)
            }
            .padding(.horizontal, MB.Space.page)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .contentMargins(.bottom, MB.Space.l, for: .scrollContent)
        }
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
        case .colours: SettingsColoursPage()
        case .textSize: SettingsTextSizePage()
        case .privacy: SettingsPrivacyPage()
        case .help: SettingsHelp(showsTutorial: store.engine != nil)
        }
    }
}

struct SettingsAccountPage: View {
    let embedded: Bool
    @State private var privacyShown = false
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
            if online.isSignedIn && !embedded {
                SettingsGroup {
                    SettingsLinkRow(icon: .warning, tint: MBSettingsTint.privacy, title: "Delete account", detail: "In Privacy and data",
                                    identifier: "settings-delete-link", action: { privacyShown = true })
                }
            }
        }
        .mbConfirm($pending)
        .navigationDestination(isPresented: $privacyShown) { SettingsPageScreen(page: .privacy) }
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

enum TextSizeWords {
    static func name(_ size: DynamicTypeSize) -> String {
        if size.isAccessibilitySize { return "Accessibility" }
        switch size {
        case .xSmall: return "Extra small"
        case .small: return "Small"
        case .medium: return "Medium"
        case .large: return "Standard"
        case .xLarge: return "Large"
        case .xxLarge: return "Extra large"
        default: return "Largest"
        }
    }
}

struct SettingsColoursPage: View {
    @Environment(\.ledgerSystemReduceMotion) private var systemMotion
    @Environment(\.colorSchemeContrast) private var contrast
    @AppStorage(ReduceMotionSource.chosenKey) private var chosenMotion = false

    var body: some View {
        SettingsGroup {
            SettingsRow(icon: .eye, tint: MBSettingsTint.motion, title: "Reduce Motion",
                        detail: systemMotion ? "Turned on in iOS Settings, under Accessibility." : "Fades in place of movement.") {
                SettingsSwitch(isOn: Binding(get: { systemMotion || chosenMotion }, set: { chosenMotion = $0 }), label: "Reduce Motion")
                    .disabled(systemMotion)
                    .accessibilityIdentifier("settings-motion")
            }
            SettingsRow(icon: .info, tint: MBSettingsTint.privacy, title: "Increase Contrast", detail: "Set in iOS Settings, Accessibility, Display & Text Size.") {
                Text(contrast == .increased ? "On" : "Off").mbText(.body, color: MB.inkSoft)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("settings-contrast")
        }
    }
}

struct SettingsTextSizePage: View {
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        SettingsGroup {
            SettingsRow(icon: .document, tint: MBSettingsTint.spending, title: "Text size", detail: "Set in iOS Settings, Accessibility, Display & Text Size.") {
                Text(TextSizeWords.name(type)).mbText(.body, color: MB.inkSoft)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("settings-text-size-now")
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
