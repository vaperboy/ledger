import SwiftUI

struct MBChatAnswerCards: View {
    static let visibleLimit = 4

    static func visibleCount(for options: Int) -> Int { min(options, visibleLimit) }

    static func pinned(_ options: [MBChatOption]) -> MBChatOption? {
        guard options.count > 2, let last = options.last, last.role == .positive else { return nil }
        return last
    }

    let options: [MBChatOption]
    var limit: Double? = nil
    var note: String? = nil
    var loading = false
    var plainConfirm = false
    let onPick: (MBChatOption) -> Void

    @State private var chosen: String?
    @State private var holding: String?
    @Environment(\.dynamicTypeSize) private var typeSize

    private let cardHeight: CGFloat = MB.Space.touch

    private func costly(_ o: MBChatOption) -> Bool {
        if o.holds { return true }
        guard let cost = o.cost, cost > 0 else { return false }
        guard let limit else { return false }
        return limit <= 0 || cost >= limit
    }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.gutter) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Choose your response").mbText(.cardTitle, color: MB.ink)
                if let note { Text(note).mbText(.caption, color: MB.inkSoft) }
            }
            .accessibilityAddTraits(.isHeader)
            if let held = options.first(where: { (o: MBChatOption) -> Bool in o.id == holding }) {
                holdCard(held)
            } else {
                let pinned: MBChatOption? = Self.pinned(options)
                let listed: [MBChatOption] = options.filter { (o: MBChatOption) -> Bool in o.id != pinned?.id }
                if options.count <= Self.visibleLimit {
                    VStack(spacing: MB.Space.gutter) {
                        ForEach(options) { (o: MBChatOption) in card(o) }
                    }
                } else {
                ZStack(alignment: .top) {
                    if pinned != nil {
                        VStack(spacing: MB.Space.gutter) {
                            ForEach(listed.prefix(2)) { (o: MBChatOption) in face(o) }
                        }
                        .hidden()
                        .accessibilityHidden(true)
                    }
                    ScrollView {
                        VStack(spacing: MB.Space.gutter) {
                            ForEach(listed) { (o: MBChatOption) in card(o) }
                        }
                    }
                    .scrollBounceBehavior(.basedOnSize)
                    .frame(maxHeight: (cardHeight + MB.Space.gutter) * CGFloat(Self.visibleLimit) - MB.Space.gutter)
                }
                if let pinned { card(pinned) }
                }
            }
        }
        .padding(MB.Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(MB.well)
        .overlay(alignment: .top) { Rectangle().fill(MB.hair).frame(height: MB.Stroke.hair) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Choose your response")
    }

    private func holdCard(_ o: MBChatOption) -> some View {
        VStack(spacing: MB.Space.s) {
            Text(o.title).mbText(.name, color: MB.ink).frame(maxWidth: .infinity, alignment: .leading)
            if plainConfirm {
                Button("Confirm") {
                    holding = nil
                    pick(o)
                }
                .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                .accessibilityIdentifier(o.identifier ?? "chat-confirm-\(o.id)")
            } else {
                MBHoldButton(title: "Hold to sign", doneTitle: "Signed", tone: o.role == .refusal ? .danger : .gold, identifier: o.identifier ?? "chat-hold-\(o.id)") {
                    holding = nil
                    pick(o)
                }
            }
            Button { withAnimation(MBMotion.exit) { holding = nil } } label: { Text("Back") }
                .buttonStyle(MBQuietButtonStyle())
        }
    }

    private func card(_ o: MBChatOption) -> some View {
        let blocked: Bool = o.blockedReason != nil
        let others: Bool = chosen != nil && chosen != o.id
        return Button { tap(o) } label: { face(o) }
            .buttonStyle(AnswerCardStyle())
            .overlay {
                RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous)
                    .strokeBorder(MB.brass, lineWidth: 1)
                    .opacity(chosen == o.id ? 1 : 0)
                    .allowsHitTesting(false)
            }
            .opacity(blocked ? 0.4 : others ? 0.3 : 1)
            .animation(MBMotion.fade, value: chosen)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(o.title). \(o.blockedReason ?? o.consequence)")
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier(o.identifier ?? "chat-answer-\(options.firstIndex(where: { $0.id == o.id }) ?? 0)")
    }

    private func face(_ o: MBChatOption) -> some View {
        let stacked: Bool = typeSize.isAccessibilitySize
        let layout: AnyLayout = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: MB.Space.s)) : AnyLayout(HStackLayout(spacing: MB.Space.gutter))
        return layout {
            badge(o.role)
            VStack(alignment: .leading, spacing: 2) {
                Text(o.title).mbText(.name, color: MB.ink).multilineTextAlignment(.leading)
                if let reason = o.blockedReason {
                    Text(reason).mbText(.caption, color: MB.loss).multilineTextAlignment(.leading)
                } else if !o.consequence.isEmpty {
                    Text(o.consequence).mbText(.caption, color: MB.inkSoft).multilineTextAlignment(.leading)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if loading && chosen == o.id {
                MBChatTyping().frame(width: 60)
            } else if !stacked {
                MBIconView(.chevron, size: 12, color: MB.inkFaint)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, minHeight: cardHeight, alignment: .leading)
        .contentShape(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous))
    }

    private func badge(_ role: MBChatOption.Role) -> some View {
        let icon: MBIcon
        let colour: Color
        switch role {
        case .positive: (icon, colour) = (.arrowUpRight, MB.brass)
        case .refusal: (icon, colour) = (.close, MB.loss)
        case .postpone: (icon, colour) = (.hourglass, MB.info)
        case .neutral: (icon, colour) = (.chevron, MB.ink)
        }
        return MBIconView(icon, size: MB.Icon.s, color: colour)
            .frame(width: 24, height: 24)
    }

    private func tap(_ o: MBChatOption) {
        guard chosen == nil, holding == nil else { return }
        if o.blockedReason != nil {
            MBHaptics.play(.refuse)
            MBSound.play(.refuse)
            return
        }
        if costly(o) {
            MBHaptics.play(.select)
            withAnimation(MBMotion.enter) { holding = o.id }
            return
        }
        pick(o)
    }

    private func pick(_ o: MBChatOption) {
        chosen = o.id
        MBHaptics.play(.select)
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(150))
            onPick(o)
        }
    }
}

private struct AnswerCardStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(MBCardFill(shape: RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous)))
            .overlay(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).strokeBorder(MB.cardHair, lineWidth: MB.Stroke.hair))
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(MBMotion.pressDown, value: configuration.isPressed)
    }
}
