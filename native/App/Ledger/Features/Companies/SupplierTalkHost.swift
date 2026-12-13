import SwiftUI
import GameCore
import Countries
import Finance
import Businesses
import Simulation

struct SupplierTalkHost: View {
    @Environment(GameStore.self) private var store
    var companyID: Int
    var goodID: String
    var sellerID: String

    @State private var talk: MBTalk?
    @State private var choice = SupplierRules.Choice()
    @State private var acts = 0
    @State private var gone = false

    private var good: GoodID { GoodID(rawValue: goodID) }
    private var talkID: String { "supplier.\(companyID).\(goodID).\(sellerID)" }

    var body: some View {
        Group {
            if let talk {
                MBChatScreen(talk: talk, onAnswer: { (o: MBChatOption) -> MBTalkStep? in answer(o) }, onSend: nil)
            } else if gone {
                MBEmptyState.nothingFound(title: "This supplier is not selling this good any more.", action: nil).mbScreen(title: "Supplier")
            } else {
                Color.clear
            }
        }
        .onAppear(perform: build)
    }

    private struct Read {
        var view: SupplierTalkView
        var offer: SupplierOffer
        var cur: Currency
        var goodName: String
        var day: Int
    }

    private func read() -> Read? {
        guard let e = store.engine, let co = e.state.company(companyID),
              let view = e.supplierTalkView(companyID: companyID, good: good, sellerID: sellerID, choice: choice),
              let offer = e.supplierOffers(companyID: companyID, good: good).first(where: { (o: SupplierOffer) -> Bool in o.sellerID == sellerID }) else { return nil }
        let name: String = e.supplierGoods(companyID: companyID).first { (r: SupplierGoodRow) -> Bool in r.good == good }?.name ?? goodID
        return Read(view: view, offer: offer, cur: e.currency(for: co), goodName: name, day: e.state.day)
    }

    private func party(_ r: Read) -> MBTalkParty { MBTalkParty(name: r.view.sellerName, role: "Supplier", icon: .truck) }

    private func pack(_ r: Read, _ unit: Double) -> String { SupplierWords.perPack(unit, packUnits: r.offer.packUnits, packName: r.offer.packName, r.cur) }

    private func build() {
        guard talk == nil else { return }
        guard let r = read() else {
            gone = true
            return
        }
        let who = party(r)
        var messages: [MBChatMessage] = [
            MBChatMessage(id: "\(talkID).hello", kind: .theirs, sender: who, text: "I can supply \(r.goodName.lowercased()) to \(store.engine?.state.company(companyID)?.name ?? "your business"). What terms do you want?", day: r.day),
            figures(r, "\(talkID).figures"),
        ]
        if r.view.groupRate > 0 {
            messages.append(MBChatMessage(id: "\(talkID).group", kind: .system, text: "Group discount of \(Int((r.view.groupRate * 100).rounded())) percent comes off the price.", day: r.day))
        }
        let t = MBTalk(id: talkID, kind: .supplier, party: who, title: r.view.sellerName, status: .needsAnswer, messages: messages, options: mainOptions(r))
        talk = t
        store.talks.upsert(t)
    }

    private func figures(_ r: Read, _ id: String) -> MBChatMessage {
        let symbol: String = r.cur.country.currencySymbol
        let packs: Double = Double(max(1, r.offer.packUnits))
        let list: [MBChatFigure] = [
            MBChatFigure(label: "They ask per \(r.offer.packName)", value: r.view.askingAfterGroup * packs / r.cur.rate, currency: symbol),
            MBChatFigure(label: "Market price", value: r.offer.referencePrice * packs / r.cur.rate, currency: symbol),
        ]
        return MBChatMessage(id: id, kind: .figures, figures: list, day: r.day)
    }

    private func termsLine() -> String {
        let lead: String = SupplierRules.lead(choice.leadID)?.name ?? choice.leadID
        return "\(lead) delivery, \(choice.lengthWeeks) weeks, \(choice.generosity.title.lowercased()) order size"
    }

    private func mainOptions(_ r: Read) -> [MBChatOption] {
        let floor: Double = SupplierRules.floorPrice(listed: r.view.listedPrice)
        let middle: Double = SupplierRules.cents((r.view.asking + floor) / 2)
        var out: [MBChatOption] = [
            MBChatOption(id: "ask", title: "Agree at \(pack(r, r.view.askingAfterGroup))", consequence: termsLine(), role: .positive),
        ]
        if r.view.lastCounter > 0 {
            out.append(MBChatOption(id: "counter", title: "Take their counter \u{00B7} \(pack(r, r.view.lastCounter * (1 - r.view.groupRate)))", consequence: termsLine(), role: .positive))
        }
        out.append(MBChatOption(id: "mid", title: "Offer \(pack(r, middle * (1 - r.view.groupRate)))", consequence: "A little under their price", role: .neutral))
        out.append(MBChatOption(id: "low", title: "Offer \(pack(r, floor * (1 - r.view.groupRate)))", consequence: "The lowest they are likely to take", role: .neutral))
        out.append(MBChatOption(id: "terms", title: "Change the terms", consequence: termsLine(), role: .neutral))
        out.append(MBChatOption(id: "walk", title: "Walk away", role: .refusal))
        return out
    }

    private func groupOptions() -> [MBChatOption] {
        let lead: String = SupplierRules.lead(choice.leadID)?.name ?? choice.leadID
        return [
            MBChatOption(id: "group.lead", title: "Delivery", consequence: lead, role: .neutral),
            MBChatOption(id: "group.length", title: "Length", consequence: "\(choice.lengthWeeks) weeks", role: .neutral),
            MBChatOption(id: "group.size", title: "Order size", consequence: choice.generosity.title, role: .neutral),
            MBChatOption(id: "back", title: "Back to the offer", role: .postpone),
        ]
    }

    private func choiceOptions(_ group: String, _ e: GameEngine) -> [MBChatOption] {
        var out: [MBChatOption] = []
        switch group {
        case "lead":
            out = e.supplierLeadChoices.map { (l: SupplierRules.Lead) -> MBChatOption in
                MBChatOption(id: "set.lead.\(l.id)", title: l.name, consequence: l.id == choice.leadID ? "Current choice" : "", role: .neutral)
            }
        case "length":
            out = e.supplierLengthChoices.map { (l: SupplierRules.Length) -> MBChatOption in
                MBChatOption(id: "set.length.\(l.weeks)", title: l.name, consequence: l.weeks == choice.lengthWeeks ? "Current choice" : "", role: .neutral)
            }
        default:
            out = SupplyGenerosity.allCases.map { (g: SupplyGenerosity) -> MBChatOption in
                MBChatOption(id: "set.size.\(g.rawValue)", title: g.title, consequence: g == choice.generosity ? "Current choice" : "", role: .neutral)
            }
        }
        out.append(MBChatOption(id: "terms", title: "Back to the terms", role: .postpone))
        return out
    }

    private func settle(_ step: MBTalkStep) -> MBTalkStep {
        if var t = talk {
            t.messages += step.messages
            t.options = step.options
            t.status = step.status
            talk = t
            store.talks.upsert(t)
        }
        return step
    }

    private func mainStep(_ messages: [MBChatMessage]) -> MBTalkStep {
        guard let r = read() else { return MBTalkStep(messages: messages, options: [], status: .closed) }
        return MBTalkStep(messages: messages, options: mainOptions(r), status: .needsAnswer)
    }

    private func answer(_ o: MBChatOption) -> MBTalkStep? {
        guard let r = read() else {
            store.show("This supplier is not selling this good any more.", tone: "warn")
            return settle(MBTalkStep(messages: [], options: [], status: .closed))
        }
        let base: String = "\(talkID).r\(acts)"
        let who = party(r)
        switch o.id {
        case "walk":
            let said = MBChatMessage(id: "\(base).t", kind: .theirs, sender: who, text: "Understood. Come back when you need goods.", day: r.day)
            return settle(MBTalkStep(messages: [said], options: [], status: .closed))
        case "terms":
            return settle(MBTalkStep(messages: [], options: groupOptions(), status: .needsAnswer))
        case "back":
            return settle(mainStep([]))
        default:
            break
        }
        if o.id.hasPrefix("group."), let e = store.engine {
            return settle(MBTalkStep(messages: [], options: choiceOptions(String(o.id.dropFirst(6)), e), status: .needsAnswer))
        }
        if o.id.hasPrefix("set.") {
            let parts: [String] = o.id.split(separator: ".", maxSplits: 2).map(String.init)
            guard parts.count == 3 else { return settle(mainStep([])) }
            switch parts[1] {
            case "lead": choice.leadID = parts[2]
            case "length": choice.lengthWeeks = Int(parts[2]) ?? choice.lengthWeeks
            default: choice.generosity = SupplyGenerosity.of(parts[2])
            }
            acts += 1
            let line = MBChatMessage(id: "\(base).s", kind: .system, text: "Terms: \(termsLine())", day: r.day)
            guard let fresh = read() else { return settle(mainStep([line])) }
            return settle(MBTalkStep(messages: [line, figures(fresh, "\(base).f")], options: mainOptions(fresh), status: .needsAnswer))
        }
        let floor: Double = SupplierRules.floorPrice(listed: r.view.listedPrice)
        var price: Double = r.view.asking
        if o.id == "mid" { price = SupplierRules.cents((r.view.asking + floor) / 2) }
        if o.id == "low" { price = floor }
        if o.id == "counter" { price = r.view.lastCounter }
        return settle(send(price, r, base, who))
    }

    private func send(_ price: Double, _ r: Read, _ base: String, _ who: MBTalkParty) -> MBTalkStep {
        let id: Int = companyID
        let g: GoodID = good
        let seller: String = sellerID
        let terms: SupplierRules.Choice = choice
        let reply: SupplierReply? = store.act { (e: inout GameEngine) -> SupplierReply in e.supplierOffer(companyID: id, good: g, sellerID: seller, choice: terms, price: price) }
        acts += 1
        guard let reply else {
            store.show("No game is loaded.", tone: "warn")
            return mainStep([])
        }
        func said(_ text: String) -> MBChatMessage { MBChatMessage(id: "\(base).t", kind: .theirs, sender: who, text: text, day: r.day) }
        switch reply {
        case .signed(let row):
            MBHaptics.play(.sealThud)
            MBSound.play(.stamp)
            let line = MBChatMessage(id: "\(base).s", kind: .system, text: "Supply agreed at \(pack(r, row.priceAfterGroup))", day: r.day)
            return MBTalkStep(messages: [said("Agreed. The first delivery is on the way."), line], options: [], status: .resolved)
        case .counter(let counter, let final):
            let packs: Double = Double(max(1, r.offer.packUnits))
            let text: String = final ? "My last price is \(r.cur.short(counter * packs)) per \(r.offer.packName)." : "I can do \(r.cur.short(counter * packs)) per \(r.offer.packName)."
            guard let fresh = read() else { return MBTalkStep(messages: [said(text)], options: [], status: .closed) }
            return MBTalkStep(messages: [said(text)], options: mainOptions(fresh), status: .needsAnswer)
        case .refused:
            MBHaptics.play(.outcomeBad)
            let line = MBChatMessage(id: "\(base).s", kind: .system, text: "They turned the offer down", day: r.day)
            return mainStep([said("That is too low for me."), line])
        case .walkedAway:
            MBHaptics.play(.outcomeBad)
            let line = MBChatMessage(id: "\(base).s", kind: .system, text: "\(r.view.sellerName) ended the talk", day: r.day)
            return MBTalkStep(messages: [said("We are done here."), line], options: [], status: .closed)
        case .blocked(let text):
            return mainStep([MBChatMessage(id: "\(base).s", kind: .system, text: text, day: r.day)])
        }
    }
}
