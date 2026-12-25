import SwiftUI
import GameCore

struct TalkTray: View {
    static func cap(forScreen height: CGFloat) -> CGFloat { height / 3 }

    static func scrollsAsOnePage(hasTerms: Bool, hasComposer: Bool, hasTrack: Bool) -> Bool { !hasTerms && !hasComposer && !hasTrack }

    static func badge(for option: MBChatOption, in options: [MBChatOption]) -> MBIcon {
        switch option.role {
        case .positive: return options.first { (o: MBChatOption) -> Bool in o.role == .positive }?.id == option.id ? .arrowUpRight : .check
        case .refusal: return .close
        case .postpone: return .hourglass
        case .neutral: return .chevron
        }
    }

    static func pinned(_ options: [MBChatOption]) -> MBChatOption? {
        guard options.count > 2, let last = options.last, last.role == .positive else { return nil }
        return last
    }

    let model: TalkModel
    var limit: Double? = nil
    var optionsHeight: CGFloat? = nil
    var canWalkAway = false
    var composerText: Binding<String>? = nil
    let onFocus: (TalkTerm) -> Void
    let onChoose: (TalkTerm, TalkChoice) -> Void
    let onSend: () -> Void
    let onWalkAway: () -> Void
    let onPick: (MBChatOption) -> Void
    let onText: (String) -> Void
    let onTrack: (String, Double) -> Void

    @State private var pending: PendingAction?

    private let columns: [GridItem] = [GridItem(.flexible(), spacing: MB.Space.gutter), GridItem(.flexible(), spacing: MB.Space.gutter)]

    private func costly(_ o: MBChatOption) -> Bool {
        if o.holds { return true }
        guard let cost = o.cost, cost > 0 else { return false }
        guard let limit else { return false }
        return limit <= 0 || cost >= limit
    }

    var body: some View {
        let open: Bool = model.isOpen
        let track: MBChatMessage? = open ? model.turn.track : nil
        return VStack(alignment: .leading, spacing: MB.Space.gutter) {
            if let track, let t = track.payTrack {
                MBPayTalk(track: t) { (v: Double) -> Void in onTrack(track.id, v) }
                    .id(track.id)
            }
            if open, model.hasTerms { terms }
            if open, !model.options.isEmpty { options }
            if open, model.allowsFreeText, let text = composerText { composer(text) }
            if open, model.hasTerms { actionBar }
        }
        .padding(MB.Space.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(MBInk(MB.well))
        .overlay(alignment: .top) { Rectangle().fill(MBInk(MB.hair)).frame(height: MB.Stroke.hair) }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("talk-tray")
        .mbConfirm($pending)
    }

    private var terms: some View {
        VStack(alignment: .leading, spacing: MB.Space.gutter) {
            LazyVGrid(columns: columns, spacing: MB.Space.gutter) {
                ForEach(model.terms) { (t: TalkTerm) in
                    TalkTermBox(term: t, selected: t.id == model.activeTermID) { onFocus(t) }
                }
            }
            if let active = model.activeTerm, active.choices.count > 1 {
                TalkChipRow(term: active) { (c: TalkChoice) -> Void in onChoose(active, c) }
            }
        }
    }

    private var options: some View {
        let pinned: MBChatOption? = Self.pinned(model.options)
        let listed: [MBChatOption] = model.options.filter { (o: MBChatOption) -> Bool in o.id != pinned?.id }
        let column = VStack(spacing: MB.Space.gutter) {
            ForEach(listed) { (o: MBChatOption) in card(o) }
        }
        return VStack(alignment: .leading, spacing: MB.Space.gutter) {
            if let optionsHeight {
                TalkFit(cap: optionsHeight) {
                    ViewThatFits(in: .vertical) {
                        column
                        ScrollView { column }.scrollBounceBehavior(.basedOnSize)
                    }
                }
            } else {
                column
            }
            if let pinned { card(pinned) }
        }
    }

    private func card(_ o: MBChatOption) -> some View {
        let blocked: Bool = o.blockedReason != nil
        return Button { tap(o) } label: { face(o) }
            .buttonStyle(TalkOptionStyle(positive: o.role == .positive && !blocked))
            .opacity(blocked ? 0.5 : 1)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(o.title). \(o.blockedReason ?? o.consequence)")
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier(o.identifier ?? "chat-answer-\(model.options.firstIndex(where: { $0.id == o.id }) ?? 0)")
    }

    private func face(_ o: MBChatOption) -> some View {
        HStack(spacing: MB.Space.gutter) {
            badge(o)
            VStack(alignment: .leading, spacing: 2) {
                Text(o.title).mbText(.name, color: MB.ink).multilineTextAlignment(.leading)
                if let reason = o.blockedReason {
                    Text(reason).mbText(.caption, color: MB.loss).multilineTextAlignment(.leading)
                } else if !o.consequence.isEmpty {
                    Text(o.consequence).mbText(.caption, color: MB.inkSoft).multilineTextAlignment(.leading)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, minHeight: MB.Space.touch, alignment: .leading)
    }

    private func badge(_ o: MBChatOption) -> some View {
        let colour: Color
        switch o.role {
        case .positive: colour = MB.brass
        case .refusal: colour = MB.loss
        case .postpone: colour = MB.info
        case .neutral: colour = MB.ink
        }
        return MBIconView(Self.badge(for: o, in: model.options), size: MB.Icon.s, color: colour).frame(width: 24, height: 24)
    }

    private func tap(_ o: MBChatOption) {
        if o.blockedReason != nil {
            MBHaptics.play(.refuse)
            MBSound.play(.refuse)
            return
        }
        if costly(o) {
            MBHaptics.play(.select)
            pending = PendingAction(title: o.title, message: "", button: o.role == .refusal ? "Decline" : "Confirm", destructive: o.role == .refusal, alwaysAsk: true, run: { onPick(o) })
            return
        }
        MBHaptics.play(.select)
        onPick(o)
    }

    private func composer(_ text: Binding<String>) -> some View {
        MBChatComposer(text: text, chips: [], onSend: onText)
            .clipShape(RoundedRectangle(cornerRadius: MB.Radius.well, style: .continuous))
    }

    private var actionBar: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            if let reason = model.sendBlockedReason {
                Text(reason).mbText(.caption, color: MB.loss).accessibilityIdentifier("talk-send-reason")
            }
            HStack(spacing: MB.Space.gutter) {
                if canWalkAway {
                    Button("Walk away", action: onWalkAway)
                        .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                        .accessibilityIdentifier("talk-walk-away")
                }
                Button(model.sendTitle) { send() }
                    .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                    .opacity(model.sendBlockedReason == nil ? 1 : 0.5)
                    .accessibilityIdentifier("talk-send")
            }
        }
    }

    private func send() {
        if model.sendBlockedReason != nil {
            MBHaptics.play(.refuse)
            MBSound.play(.refuse)
            return
        }
        MBHaptics.play(.press)
        MBSound.play(.tap)
        onSend()
    }
}

struct TalkFit: Layout {
    var cap: CGFloat?

    static func height(ideal: CGFloat, cap: CGFloat?) -> CGFloat {
        cap.map { (most: CGFloat) -> CGFloat in min(ideal, most) } ?? ideal
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let content = subviews.first else { return .zero }
        let ideal: CGSize = content.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil))
        let tall: CGFloat = Self.height(ideal: ideal.height, cap: cap)
        return content.sizeThatFits(ProposedViewSize(width: proposal.width, height: tall))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(width: bounds.width, height: bounds.height))
    }
}
