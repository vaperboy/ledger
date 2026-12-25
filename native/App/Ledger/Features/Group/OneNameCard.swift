import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

struct OneNameSummary: ScreenSummary {
    var state: OneName.State
    var cost: Double
    var undoCosts: [Int: Double]
    var currency: Currency
    var short: String

    var helps: Bool { (state.offer?.awarenessAfter ?? 0) > (state.offer?.awarenessNow ?? 0) }

    static func short(trade: String, company: String) -> String {
        let plain: String = trade.split(separator: "(").first.map { (s: Substring) -> String in s.trimmingCharacters(in: .whitespaces) } ?? trade
        return plain.isEmpty || plain.count > 14 ? company : "the " + plain.lowercased()
    }

    static func make(_ e: GameEngine) -> OneNameSummary? {
        guard let state = e.oneName() else { return nil }
        let co: Company? = state.offer.flatMap { (o: OneName.Offer) -> Company? in e.state.company(o.companyID) }
        var undo: [Int: Double] = [:]
        for m in state.members { undo[m.id] = e.renameCost(companyID: m.id) }
        return OneNameSummary(state: state, cost: co.map { (c: Company) -> Double in e.renameCost(companyID: c.id) } ?? 0, undoCosts: undo,
                              currency: co.map { (c: Company) -> Currency in e.currency(for: c) } ?? e.homeCurrency,
                              short: short(trade: state.offer?.tradeName ?? "", company: state.offer?.companyName ?? ""))
    }
}

struct OneNameCard: View {
    @Environment(GameStore.self) private var store
    @State private var folded = false
    @State private var pending: PendingAction?

    var body: some View {
        let made: OneNameSummary?? = store.summary("oneName") { (e: GameEngine) -> OneNameSummary? in OneNameSummary.make(e) }
        let look: PlayerLook = PlayerLook.current(store)
        if let made, let s = made {
            card(s, look)
                .padding(MB.Space.card)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous).fill(look.tile))
                .mbConfirm($pending)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("one-name")
        }
    }

    @ViewBuilder private func card(_ s: OneNameSummary, _ look: PlayerLook) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            Button { MBHaptics.play(.tick); withAnimation(MBMotion.fade) { folded.toggle() } } label: {
                Text("One name for all?").mbText(.name, color: look.ink)
                    .frame(maxWidth: .infinity, minHeight: folded ? MB.Space.touch : nil, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(MBRowButtonStyle())
            .disabled(!folded)
            .accessibilityIdentifier("one-name-open")
            if !folded {
                Text(s.state.offer == nil || s.helps ? "A strong name helps the others, but one bad week hurts them all too." : "\(s.state.leadName) is not known well enough to help the others yet.")
                    .mbText(.body, color: look.soft).fixedSize(horizontal: false, vertical: true)
            }
            ForEach(s.state.members) { (m: OneName.Member) in member(m, s, look) }
            if !folded, let offer = s.state.offer { buttons(offer, s, look) }
        }
    }

    private func member(_ m: OneName.Member, _ s: OneNameSummary, _ look: PlayerLook) -> some View {
        HStack(spacing: MB.Space.m) {
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(m.name).mbText(.name, color: look.ink)
                Text("\(Figures.percentPoints(m.awareness, decimals: 0)) know it, \(Figures.percentPoints(m.awarenessBefore, decimals: 0)) before").mbText(.caption, color: look.soft)
            }
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .combine)
            Spacer(minLength: MB.Space.s)
            Button { askUndo(m, s) } label: {
                Text("Undo").mbText(.button, color: look.ink).frame(minWidth: MB.Space.touch, minHeight: MB.Space.touch).contentShape(Rectangle())
            }
            .buttonStyle(MBPressStyle())
            .accessibilityLabel("Give \(m.name) its old name back")
            .accessibilityIdentifier("one-name-undo-\(m.id)")
        }
        .overlay(alignment: .top) { Rectangle().fill(look.line).frame(height: 1) }
    }

    private func buttons(_ offer: OneName.Offer, _ s: OneNameSummary, _ look: PlayerLook) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: MB.Space.s) { pair(offer, s, look) }
            VStack(spacing: MB.Space.s) { pair(offer, s, look) }
        }
    }

    @ViewBuilder private func pair(_ offer: OneName.Offer, _ s: OneNameSummary, _ look: PlayerLook) -> some View {
        capsule("Not now", fill: look.line, ink: look.ink, id: "one-name-not-now") { withAnimation(MBMotion.fade) { folded = true } }
        if s.helps { capsule("Try it on \(s.short)", fill: look.button, ink: look.buttonInk, id: "one-name-try") { ask(offer, s) } }
    }

    private func capsule(_ title: String, fill: Color, ink: Color, id: String, _ run: @escaping () -> Void) -> some View {
        Button { MBHaptics.play(.tick); run() } label: {
            Text(title).mbText(.button, color: ink)
                .multilineTextAlignment(.center)
                .padding(.horizontal, MB.Space.m)
                .padding(.vertical, MB.Space.s)
                .frame(maxWidth: .infinity, minHeight: MB.Space.touch)
                .background(Capsule().fill(fill))
                .contentShape(Capsule())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier(id)
    }

    private func ask(_ offer: OneName.Offer, _ s: OneNameSummary) {
        let now: String = Figures.percentPoints(offer.awarenessNow, decimals: 0)
        let after: String = Figures.percentPoints(offer.awarenessAfter, decimals: 0)
        pending = PendingAction(title: "Call it \(offer.newName)?",
                                message: "\(now) know \(offer.companyName) now. About \(after) know the new name after \(offer.weeks) weeks. New signs cost \(s.currency.compact(s.cost)).",
                                button: "Change the name", alwaysAsk: true, amount: s.cost, currency: s.currency,
                                risk: "A bad week at one company hurts every company under the name.", tone: .info) {
            finish(store.act { (e: inout GameEngine) in e.putUnderOneName(companyID: offer.companyID) }, done: "Now called \(offer.newName).")
        }
    }

    private func askUndo(_ m: OneName.Member, _ s: OneNameSummary) {
        MBHaptics.play(.tick)
        let cost: Double = s.undoCosts[m.id] ?? 0
        let cur: Currency = store.engine.flatMap { (e: GameEngine) -> Currency? in e.state.company(m.id).map { (c: Company) -> Currency in e.currency(for: c) } } ?? s.currency
        pending = PendingAction(title: "Back to \(m.oldName)?", message: "New signs cost \(cur.compact(cost)), and fewer people know the old name at first.", button: "Change it back",
                                alwaysAsk: true, amount: cost, currency: cur, tone: .info) {
            finish(store.act { (e: inout GameEngine) in e.leaveOneName(companyID: m.id) }, done: "Now called \(m.oldName).")
        }
    }

    private func finish(_ result: GameEngine.RenameResult?, done: String) {
        switch result {
        case .ok?: MBHaptics.play(.outcomeGood); store.show(done, tone: "good")
        case .notEnoughCash?: MBHaptics.play(.refuse); store.show("You do not have the cash for new signs.", tone: "warn")
        case .nameTaken?: MBHaptics.play(.refuse); store.show("Another company already has that name.", tone: "warn")
        case .cooldown?: MBHaptics.play(.refuse); store.show("This company changed its name not long ago. Try again later.", tone: "warn")
        default: MBHaptics.play(.refuse); store.show("The name cannot be changed now.", tone: "warn")
        }
    }
}
