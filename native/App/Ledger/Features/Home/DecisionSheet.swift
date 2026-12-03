import SwiftUI
import GameCore
import Events
import Simulation
import Countries

struct DecisionSheetSummary: Equatable {
    var id: Int
    var mood: MBManagerMood
    var role: String
    var title: String
    var caption: String
    var body: String
    var options: [MBChatOption]
    var open: Bool

    @MainActor
    static func make(_ m: Message, in e: GameEngine) -> DecisionSheetSummary {
        let look: MBDecisionLook = MBDecisionEvents.decisionLook(m, e) ?? .plain
        let company: String = m.companyID != 0 ? (e.state.company(m.companyID)?.name ?? "") : ""
        let text: (String) -> String = { (s: String) -> String in e.displayText(s, companyID: m.companyID) }
        return DecisionSheetSummary(
            id: m.id, mood: m.managerMood, role: company.isEmpty ? MBManager.role : company,
            title: text(m.title), caption: look.caption ?? "", body: text(look.intro ?? m.body),
            options: MBTalkRouter.decisionOptions(for: m, in: e), open: m.status == "open")
    }
}

struct DecisionOutcome: Equatable {
    var good: Bool
    var line: String
    var cash: Double?
    var link: NavRoute?
    var mood: MBManagerMood

    static func unapplied() -> DecisionOutcome {
        DecisionOutcome(good: false, line: "That answer could not be applied: the message is no longer open.", cash: nil, link: nil, mood: .worried)
    }
}

struct DecisionSheet: View {
    let id: Int
    let close: () -> Void

    @Environment(GameStore.self) private var store
    @State private var summary: DecisionSheetSummary?
    @State private var outcome: DecisionOutcome?
    @State private var holding: String?
    @State private var chosen: String?

    private let board = DecisionBoard.shared

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            if let summary {
                header(summary)
                question(summary)
                if let outcome {
                    result(outcome)
                } else if summary.open {
                    choices(summary)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onAppear(perform: build)
    }

    private func build() {
        guard summary == nil, let e = store.engine, let m = e.state.inbox.first(where: { (x: Message) -> Bool in x.id == id }) else { return }
        let made: DecisionSheetSummary = DecisionSheetSummary.make(m, in: e)
        summary = made
        if !made.open, let line = e.answeredOutcome(m) {
            outcome = DecisionOutcome(good: made.mood != .worried, line: e.displayText(line, companyID: m.companyID), cash: nil, link: nil, mood: made.mood)
        }
        store.markRead(id)
    }

    private func header(_ s: DecisionSheetSummary) -> some View {
        HStack(spacing: MB.Space.m) {
            MBPortrait(manager: outcome?.mood ?? s.mood, size: .m)
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(MBManager.name).mbText(.name, color: MB.ink)
                Text(s.role).mbText(.caption, color: MB.inkSoft).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("decision-manager")
    }

    private func question(_ s: DecisionSheetSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text(s.title).mbText(.cardTitle, color: MB.ink).fixedSize(horizontal: false, vertical: true)
            if !s.caption.isEmpty { Text(s.caption).mbText(.caption, color: MB.inkFaint) }
            if !s.body.isEmpty { Text(s.body).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true) }
        }
    }

    private func choices(_ s: DecisionSheetSummary) -> some View {
        VStack(spacing: MB.Space.s) {
            ForEach(s.options) { (o: MBChatOption) in choice(o) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("decision-options")
    }

    @ViewBuilder private func choice(_ o: MBChatOption) -> some View {
        if holding == o.id {
            MBHoldButton(title: "Hold to confirm", doneTitle: "Done", tone: o.role == .refusal ? .danger : .gold, identifier: "decision-hold-\(o.id)") {
                holding = nil
                pick(o)
            }
        } else {
            Button { tap(o) } label: { face(o) }
                .buttonStyle(MBPressStyle())
                .opacity(chosen != nil && chosen != o.id ? 0.4 : 1)
                .animation(MBMotion.fade, value: chosen)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(o.consequence.isEmpty ? o.title : "\(o.title). \(o.consequence)")
                .accessibilityAddTraits(.isButton)
                .accessibilityIdentifier("decision-option-\(o.id)")
        }
    }

    private func face(_ o: MBChatOption) -> some View {
        HStack(spacing: MB.Space.m) {
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(o.title).mbText(.bodyStrong, color: MB.ink).multilineTextAlignment(.leading)
                if !o.consequence.isEmpty {
                    Text(o.consequence).mbText(.body, color: MB.inkSoft).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: MB.Space.s)
            MBIconView(.chevron, size: MB.Icon.s, color: MB.inkFaint)
        }
        .padding(.horizontal, MB.Space.l)
        .padding(.vertical, MB.Space.m)
        .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: MB.Radius.control, style: .continuous).fill(MB.well))
        .contentShape(RoundedRectangle(cornerRadius: MB.Radius.control, style: .continuous))
    }

    private func result(_ o: DecisionOutcome) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            MBHairline()
            HStack(alignment: .firstTextBaseline, spacing: MB.Space.m) {
                Text(o.line).mbText(.bodyStrong, color: MB.inkBright).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: MB.Space.s)
                if let cash = o.cash, let currency = store.engine?.homeCurrency {
                    MBRollingFigure(value: cash, currency: currency, role: .cardFigure, kind: .change)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("decision-result")
            HStack(spacing: MB.Space.m) {
                if let link = o.link {
                    Button("Open") {
                        close()
                        store.push(link)
                    }
                    .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                }
                Button("Done", action: close)
                    .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                    .accessibilityIdentifier("decision-done")
            }
        }
        .transition(.opacity.combined(with: .scale(scale: 0.97)))
    }

    private func tap(_ o: MBChatOption) {
        guard chosen == nil, holding == nil else { return }
        if o.holds {
            MBHaptics.play(.select)
            withAnimation(MBMotion.enter) { holding = o.id }
            return
        }
        pick(o)
    }

    private func pick(_ o: MBChatOption) {
        chosen = o.id
        MBHaptics.play(.select)
        if o.role == .postpone {
            guard let m = store.engine?.state.inbox.first(where: { (x: Message) -> Bool in x.id == id }) else { return }
            store.laterDecision(m)
            close()
            return
        }
        let a: DecisionAnswer? = DecisionAnswering.applyOnCard(store, messageID: id, option: Int(o.id) ?? 0)
        guard let a, a.applied else {
            withAnimation(MBMotion.reward) { outcome = DecisionOutcome.unapplied() }
            return
        }
        let mood: MBManagerMood = MBManagerMood.forAnswer(good: a.good, cash: a.cashChange)
        let line: String = a.lines.first ?? o.title
        let cash: Double? = a.cashChange != 0 ? a.cashChange : nil
        board.resolved[id] = ResolvedLine(good: a.good, text: line, amount: cash, currencyCode: store.engine?.homeCurrency.country.currencyCode ?? "",
                                          link: a.link?.route, mood: mood)
        withAnimation(MBMotion.reward) { outcome = DecisionOutcome(good: a.good, line: line, cash: cash, link: a.link?.route, mood: mood) }
        MBHaptics.play(a.good ? .outcomeGood : .outcomeBad)
        MBSound.play(a.good ? .outcomeGood : .outcomeBad)
    }
}
