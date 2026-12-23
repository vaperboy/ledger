import SwiftUI
import Simulation

struct SettingsHelp: View {
    let showsTutorial: Bool
    let showsFeedback: Bool
    let replayTutorial: () -> Void
    let sendFeedback: () -> Void
    let showWhatsNew: () -> Void
    let showAcknowledgements: () -> Void
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(spacing: MB.Space.gutter) {
            MBCardSection("Help and feedback") {
                MBRowStack {
                    if showsTutorial {
                        SettingsLinkRow(icon: .info, title: "Replay the tutorial",
                                        detail: "\(Tutorial.stepCount) short steps on your own company.",
                                        identifier: "settings-replay-tutorial", action: replayTutorial)
                    }
                    SettingsLinkRow(icon: .question, title: "Support", detail: "Questions, problems and account help.",
                                    identifier: "settings-support", action: { openURL(LedgerLinks.support) })
                    if showsFeedback {
                        SettingsLinkRow(icon: .feedback, title: "Send feedback", detail: "Report a bug or share an idea.",
                                        identifier: "settings-feedback", action: sendFeedback)
                    }
                }
            }
            MBCardSection("About") {
                MBRowStack {
                    SettingsLinkRow(icon: .newspaper, title: "What's new", detail: "What changed in each update.",
                                    identifier: "settings-whats-new", action: showWhatsNew)
                    SettingsLinkRow(icon: .document, title: "Terms", detail: "The rules for playing.",
                                    identifier: "settings-terms", action: { openURL(LedgerLinks.terms) })
                    SettingsLinkRow(icon: .lock, title: "Privacy", detail: "What is stored and why.",
                                    identifier: "settings-privacy", action: { openURL(LedgerLinks.privacy) })
                    SettingsLinkRow(icon: .info, title: "Acknowledgements", detail: "Plus Jakarta Sans, SIL Open Font License 1.1.",
                                    identifier: "settings-acknowledgements", action: showAcknowledgements)
                }
            }
        }
    }
}
