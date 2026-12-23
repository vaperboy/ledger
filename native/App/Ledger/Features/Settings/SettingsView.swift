import SwiftUI
import GameCore
import Simulation

struct SettingsView: View {
    var embedded = false
    @Environment(GameStore.self) var store
    @Environment(OnlineSession.self) private var online
    @ObservedObject private var local = ProfileLocal.shared
    @State private var pending: PendingAction?
    @State private var showAdmin = false
    @State private var feedback: FeedbackModel?
    private let feedbackAccess = FeedbackAccess.shared
    @State private var showAcknowledgements = false
    @State private var acknowledgements = ""
    @State private var showWhatsNew = false

    var body: some View {
        Group {
            if embedded {
                MBScroll { cards }
            } else {
                MBScroll { cards }
                    .mbScreen(title: "Settings", accent: PhoneApp.settings.mbAccent, showsBack: true)
            }
        }
        .mbConfirm($pending)
        .navigationDestination(isPresented: $showAdmin) { AdminAccessView() }
        .mbSheet(item: $feedback, title: { _ in "Send feedback" }, detent: .full) { (m: FeedbackModel) in
            FeedbackSheet(model: m, onSent: { store.tell("", "Feedback sent. Thank you.", tone: "good") })
        }
        .mbSheet(isPresented: $showAcknowledgements, title: "Acknowledgements", detent: .full) {
            ScrollView { Text(acknowledgements).mbText(.body, color: MB.ink).padding(MB.Space.l) }
        }
        .mbSheet(isPresented: $showWhatsNew, title: "What's new", detent: .full) { WhatsNewHistory() }
        .task(id: online.isSignedIn) {
            if online.isSignedIn { await feedbackAccess.refresh(using: online.service) } else { feedbackAccess.reset() }
        }
        .task {
            acknowledgements = Self.fontLicences()
        }
    }

    private static func fontLicences() -> String {
        let all: [URL] = Bundle.main.urls(forResourcesWithExtension: "txt", subdirectory: nil) ?? []
        let licences: [URL] = all.filter { (u: URL) -> Bool in u.lastPathComponent.hasPrefix("OFL-") }
            .sorted { (a: URL, b: URL) -> Bool in a.lastPathComponent < b.lastPathComponent }
        return licences.compactMap { (u: URL) -> String? in try? String(contentsOf: u, encoding: .utf8) }.joined(separator: "\n\n")
    }

    @ViewBuilder private var cards: some View {
        let hasGame: Bool = store.engine != nil
        AccountSettingsGroup().mbStagger(0)
        if hasGame && !embedded { profileCard.mbStagger(1) }
        if hasGame { SettingsSpending().mbStagger(2) }
        SettingsAlerts().mbStagger(3)
        SettingsSoundMotion().mbStagger(4)
        SettingsPlanCard().mbStagger(5)
        SettingsHelp(showsTutorial: hasGame, showsFeedback: feedbackAccess.canSend,
                     replayTutorial: { askReplay() }, sendFeedback: { openFeedback() },
                     showWhatsNew: { showWhatsNew = true }, showAcknowledgements: { showAcknowledgements = true })
            .mbStagger(6)
        gameCard.mbStagger(7)
        DeleteAccountGroup().mbStagger(8)
    }

    private var profileCard: some View {
        Button { store.openProfile() } label: {
            MBRow(title: playerName, subtitle: "Look, friend code and privacy", chevron: true,
                  leading: { AvatarHead(look: local.avatar, size: MBRowMetrics.slot) })
                .mbCard(lift: .flat)
                .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier("settings-profile")
    }

    private var playerName: String {
        local.shown(store.engine?.state.player.name ?? "")
    }

    private func openFeedback() {
        feedback = FeedbackModel(service: online.service, device: FeedbackDevice.current(), screenshot: FeedbackScreenMemory.shared.take())
    }

    private func askReplay() {
        pending = PendingAction(title: "Replay the tutorial?", message: "The steps start again from the first one. Nothing in your game changes.",
                                button: "Replay") {
            store.tutorialReplay()
            store.show("The tutorial starts again.", tone: "good")
        }
    }

    private var gameCard: some View {
        VStack(spacing: MB.Space.gutter) {
            if store.engine != nil || online.isSignedIn {
                MBCardSection("Saved game") {
                    if store.engine != nil {
                        Text("Your game is saved first.").mbText(.caption, color: MB.inkSoft)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Button(leaveTitle) { askLeave() }
                        .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                        .accessibilityIdentifier("settings-sign-out")
                }
            }
            Text(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0")
                .mbText(.micro, color: MB.inkFaint)
                .frame(maxWidth: .infinity, minHeight: MB.Space.touch)
                .contentShape(Rectangle())
                .onTapGesture(count: 5) { if TestHooks.galleryAllowed && !embedded { MBHaptics.play(.tick); store.push(.gallery) } }
                .onLongPressGesture(minimumDuration: 1.5) { if !embedded { MBHaptics.play(.tick); showAdmin = true } }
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
