import SwiftUI
import GameCore
import Events
import Simulation

struct DecisionChatHost: View {
    let id: Int

    @Environment(GameStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var talk: MBTalk?
    @State private var seen = 0

    private let board = DecisionBoard.shared

    var body: some View {
        Group {
            if let talk {
                MBChatScreen(talk: talk, seen: seen, onAnswer: { (o: MBChatOption) -> MBTalkStep? in answer(o, in: talk) }, onSend: nil)
            } else {
                Color.clear
            }
        }
        .safeAreaPadding(.bottom, MB.Space.tabBarClearance)
        .onAppear(perform: build)
    }

    static func unappliedStep(in base: MBTalk) -> MBTalkStep {
        let line = MBChatMessage(id: "\(base.id).x\(base.messages.count)", kind: .system,
                                 text: "That answer could not be applied: the message is no longer open.", day: base.messages.last?.day ?? 0)
        return MBTalkStep(messages: [line], options: base.options, status: .needsAnswer)
    }

    private func build() {
        guard talk == nil else { return }
        if let stored = store.talks.talk(id: "decision.\(id)") {
            seen = stored.messages.count
            talk = stored
        } else if let e = store.engine, let m = e.state.inbox.first(where: { (x: Message) -> Bool in x.id == id }) {
            let built: MBTalk = MBTalkRouter.talk(for: m, in: e)
            seen = built.messages.count
            talk = built
        }
    }

    private func answer(_ option: MBChatOption, in base: MBTalk) -> MBTalkStep? {
        guard let m = store.engine?.state.inbox.first(where: { (x: Message) -> Bool in x.id == id }) else { return Self.unappliedStep(in: base) }
        if option.role == .postpone {
            store.laterDecision(m)
            dismiss()
            return nil
        }
        let a: DecisionAnswer? = DecisionAnswering.applyOnCard(store, messageID: id, option: Int(option.id) ?? 0)
        guard let a, a.applied else { return Self.unappliedStep(in: base) }
        let step: MBTalkStep = MBTalkRouter.step(for: a, in: base)
        var stored: MBTalk = base
        stored.messages += step.messages
        stored.options = step.options
        stored.status = step.status
        store.talks.upsert(stored)
        board.resolved[id] = ResolvedLine(good: a.good, text: (a.lines.first ?? ""), amount: a.cashChange != 0 ? a.cashChange : nil,
                                          currencyCode: store.engine?.homeCurrency.country.currencyCode ?? "", link: a.link?.route)
        return step
    }
}
