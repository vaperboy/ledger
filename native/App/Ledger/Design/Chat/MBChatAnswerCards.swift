import SwiftUI

struct MBChatAnswerCards: View {
    static func cap(forScreen height: CGFloat) -> CGFloat { height / 3 }

    static func scrollHeight(content: CGFloat, pinned: CGFloat, cap: CGFloat?) -> CGFloat? {
        guard let cap else { return content > 0 ? content : nil }
        let chrome: CGFloat = MB.Space.l * 2 + (pinned > 0 ? MB.Space.gutter + pinned : 0)
        let room: CGFloat = max(MB.Space.touch, cap - chrome)
        return content > 0 ? min(content, room) : room
    }

    static func pinned(_ options: [MBChatOption]) -> MBChatOption? {
        guard options.count > 2, let last = options.last, last.role == .positive else { return nil }
        return last
    }

    let options: [MBChatOption]
    var limit: Double? = nil
    var note: String? = nil
    var loading = false
    var maxHeight: CGFloat? = nil
    let onPick: (MBChatOption) -> Void

    @State private var chosen: String?
    @State private var pending: PendingAction?
    @State private var contentHeight: CGFloat = 0
    @State private var pinnedHeight: CGFloat = 0
    @Environment(\.dynamicTypeSize) private var typeSize

    private let cardHeight: CGFloat = MB.Space.touch

    private func costly(_ o: MBChatOption) -> Bool {
        if o.holds { return true }
        guard let cost = o.cost, cost > 0 else { return false }
        guard let limit else { return false }
        return limit <= 0 || cost >= limit
    }

    var body: some View {
        let pinned: MBChatOption? = Self.pinned(options)
        let listed: [MBChatOption] = options.filter { (o: MBChatOption) -> Bool in o.id != pinned?.id }
        return VStack(alignment: .leading, spacing: MB.Space.gutter) {
            ScrollView {
                VStack(alignment: .leading, spacing: MB.Space.gutter) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Choose your response").mbText(.cardTitle, color: MB.ink)
                        if let note { Text(note).mbText(.caption, color: MB.inkSoft) }
                    }
                    .accessibilityAddTraits(.isHeader)
                    VStack(spacing: MB.Space.gutter) {
                        ForEach(listed) { (o: MBChatOption) in card(o) }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .onGeometryChange(for: CGFloat.self, of: { (g: GeometryProxy) -> CGFloat in g.size.height }) { (h: CGFloat) in
                    if abs(h - contentHeight) > 0.5 { contentHeight = h }
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(height: Self.scrollHeight(content: contentHeight, pinned: pinned == nil ? 0 : pinnedHeight, cap: maxHeight))
            if let pinned {
                card(pinned)
                    .onGeometryChange(for: CGFloat.self, of: { (g: GeometryProxy) -> CGFloat in g.size.height }) { (h: CGFloat) in
                        if abs(h - pinnedHeight) > 0.5 { pinnedHeight = h }
                    }
            }
        }
        .padding(MB.Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(MB.well)
        .overlay(alignment: .top) { Rectangle().fill(MB.hair).frame(height: MB.Stroke.hair) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Choose your response")
        .mbConfirm($pending)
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
        guard chosen == nil else { return }
        if o.blockedReason != nil {
            MBHaptics.play(.refuse)
            MBSound.play(.refuse)
            return
        }
        if costly(o) {
            MBHaptics.play(.select)
            pending = PendingAction(title: o.title, message: "", button: o.role == .refusal ? "Decline" : "Confirm", destructive: o.role == .refusal, alwaysAsk: true, run: { pick(o) })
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
