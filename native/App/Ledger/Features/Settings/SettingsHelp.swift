import SwiftUI
import Simulation

struct SettingsHelp: View {
    let showsTutorial: Bool
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online
    @Environment(\.openURL) private var openURL
    @State private var pending: PendingAction?
    @State private var feedback: FeedbackModel?
    @State private var showAcknowledgements = false
    @State private var acknowledgements = ""
    private let feedbackAccess = FeedbackAccess.shared

    var body: some View {
        SettingsGroup {
            if showsTutorial {
                SettingsLinkRow(icon: .info, tint: MBSettingsTint.motion, title: "Replay the tutorial",
                                detail: "\(Tutorial.stepCount) short steps on your own company.",
                                identifier: "settings-replay-tutorial", action: { askReplay() })
            }
            SettingsLinkRow(icon: .question, tint: MBSettingsTint.help, title: "Support", detail: "Questions, problems and account help.",
                            identifier: "settings-support", action: { openURL(LedgerLinks.support) })
            SettingsLinkRow(icon: .warning, tint: MBSettingsTint.help, title: "Report an ad", detail: "Tell us about an ad that should not be shown.",
                            identifier: "settings-report-ad", action: { openURL(LedgerLinks.support) })
            if feedbackAccess.canSend {
                SettingsLinkRow(icon: .feedback, tint: MBSettingsTint.privacy, title: "Send feedback", detail: "Report a bug or share an idea.",
                                identifier: "settings-feedback", action: { openFeedback() })
            }
            SettingsLinkRow(icon: .document, tint: MBSettingsTint.spending, title: "Acknowledgements", detail: "Fonts under the SIL Open Font License 1.1.",
                            identifier: "settings-acknowledgements", action: { showAcknowledgements = true })
        }
        .mbConfirm($pending)
        .mbSheet(item: $feedback, title: { _ in "Send feedback" }, detent: .page) { (m: FeedbackModel) in
            FeedbackSheet(model: m, onSent: { store.tell("", "Feedback sent. Thank you.", tone: "good") })
        }
        .mbSheet(isPresented: $showAcknowledgements, title: "Acknowledgements", detent: .page) {
            ScrollView { Text(acknowledgements).mbText(.body, color: MB.ink).padding(MB.Space.l) }
        }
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
}
