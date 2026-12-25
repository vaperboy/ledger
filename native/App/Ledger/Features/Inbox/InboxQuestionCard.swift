import SwiftUI

struct InboxQuestionCard: View {
    let summary: DecisionCardSummary
    let daysLeft: Int?
    let onAnswer: (DecisionOptionSummary) -> Void
    let onDetails: () -> Void
    @Environment(\.mbPalette) private var palette
    @Environment(\.dynamicTypeSize) private var typeSize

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
                .accessibilityIdentifier("home-decision-question")
            if !summary.facts.isEmpty {
                Text(summary.facts).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("home-decision-facts")
            }
            InboxAnswerBoxes(options: summary.options, stacked: summary.options.count != 2 || typeSize.isAccessibilitySize, onAnswer: onAnswer)
            Button {
                MBHaptics.play(.tick)
                onDetails()
            } label: {
                Text("Details").mbText(.button, color: accent)
                    .frame(maxWidth: .infinity, minHeight: MB.Space.touch)
                    .contentShape(Rectangle())
            }
            .buttonStyle(MBPressStyle())
            .accessibilityIdentifier("inbox-row")
        }
        .padding(MB.Space.l)
        .padding(.bottom, -MB.Space.s)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).fill(accent.opacity(0.07)))
        .accessibilityElement(children: .contain)
    }
}

struct InboxAnswerBoxes: View {
    let options: [DecisionOptionSummary]
    let stacked: Bool
    let onAnswer: (DecisionOptionSummary) -> Void
    @Environment(\.mbPalette) private var palette

    var body: some View {
        let layout: AnyLayout = stacked
            ? AnyLayout(VStackLayout(spacing: MB.Space.s))
            : AnyLayout(HStackLayout(alignment: .top, spacing: MB.Space.s))
        return layout {
            ForEach(options) { (o: DecisionOptionSummary) in box(o) }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func box(_ o: DecisionOptionSummary) -> some View {
        let shape = RoundedRectangle(cornerRadius: MB.Radius.control, style: .continuous)
        let detail: String = o.refusal ?? o.effect
        return Button {
            MBHaptics.play(.press)
            onAnswer(o)
        } label: {
            VStack(spacing: MB.Space.xxs) {
                Text(o.title).mbText(.name, color: o.refusal == nil ? MB.ink : MB.inkFaint)
                if !detail.isEmpty { Text(detail).mbText(.caption, color: MB.inkSoft) }
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(MB.Space.s)
            .frame(maxWidth: .infinity, minHeight: MB.Space.touch, maxHeight: .infinity)
            .background(shape.fill(palette.look.raised))
            .overlay(shape.strokeBorder(palette.look.accent.opacity(0.22), lineWidth: MB.Stroke.hair))
            .contentShape(shape)
        }
        .buttonStyle(MBPressStyle())
        .disabled(o.refusal != nil)
        .accessibilityLabel(o.refusal.map { o.title + ", not available. " + $0 } ?? (detail.isEmpty ? o.title : o.title + ", " + detail))
        .accessibilityIdentifier("home-decision-option-\(o.id)")
    }
}
