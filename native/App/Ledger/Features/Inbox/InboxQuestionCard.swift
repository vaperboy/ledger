import SwiftUI

struct InboxQuestionCard: View {
    let summary: DecisionCardSummary
    let daysLeft: Int?
    let onAnswer: () -> Void
    @Environment(\.mbPalette) private var palette

    private var accent: Color { palette.look.accent }

    private var who: String {
        summary.role.isEmpty || summary.role == summary.sender ? summary.sender : summary.sender + ", " + summary.role
    }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            HStack(spacing: MB.Space.m) {
                SenderMark(face: summary.face, crest: summary.crest, name: summary.sender) {
                    InboxGlyphDisc(icon: .inbox)
                }
                .frame(width: InboxMetrics.disc, height: InboxMetrics.disc)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(who).mbText(.name, color: MB.ink)
                    if let daysLeft {
                        HStack(spacing: MB.Space.xs) {
                            MBIconView(.calendar, size: MB.Icon.s, color: accent)
                            Text(InboxWords.due(daysLeft)).mbText(.caption, color: accent)
                        }
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            Text(summary.question).mbText(.body, color: MB.ink).fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("inbox-question-text")
            if !summary.facts.isEmpty {
                Text(summary.facts).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("inbox-question-facts")
            }
            Button {
                MBHaptics.play(.press)
                onAnswer()
            } label: {
                Text("Answer").frame(maxWidth: .infinity)
            }
            .buttonStyle(MBPrimaryButtonStyle(size: .regular))
            .accessibilityLabel("Answer " + summary.sender)
            .accessibilityIdentifier("inbox-question-answer")
        }
        .padding(MB.Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).fill(accent.opacity(0.07)))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("inbox-question")
    }
}
