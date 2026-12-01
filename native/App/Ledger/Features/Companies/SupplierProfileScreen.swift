import SwiftUI
import GameCore
import Countries
import Finance
import Businesses
import Simulation

struct SupplierFacts: Identifiable, Equatable {
    struct Line: Identifiable, Equatable {
        var label: String
        var value: String
        var id: String { label }
    }

    var subject: SupplierSubject
    var id: String { subject.id }
    var what: String
    var kind: String
    var supplier: String
    var logoID: String = ""
    var ownerName: String = ""
    var ownerCode: String = ""
    var chosen: Bool
    var price: String
    var level: String = ""
    var lead: String = ""
    var reliability: String
    var trust: Double? = nil
    var late: Bool = false
    var termsLine: String = ""
    var deliver: [Line] = []
    var terms: [Line] = []
    var note: String? = nil
    var governed: String? = nil
    var canChange: Bool = true
    var endFee: Double? = nil
    var negotiateInput: String? = nil
    var negotiateVendor: String? = nil
    var coolingUntil: Int? = nil
    var fit: SupplyFit = .fine
    var company: SupplierCompany? = nil

    static func reliabilityWord(_ share: Double?) -> String {
        guard let t = share else { return "Not tested yet" }
        return t >= 0.95 ? "Dependable" : t >= 0.88 ? "Steady" : "Patchy"
    }

    @MainActor static func make(_ e: GameEngine, _ co: Company, _ subject: SupplierSubject, market: SupplyMarketStore, rows: [SupplyRow]? = nil, inputs: [SupplierInput]? = nil) -> SupplierFacts? {
        switch subject {
        case .item(let id): return item(e, co, id)
        case .line(let id): return line(e, co, id, market: market, rows: rows, inputs: inputs)
        }
    }

    private static func item(_ e: GameEngine, _ co: Company, _ id: String) -> SupplierFacts? {
        guard let p = e.itemPage(companyID: co.id, itemID: id), !p.offers.isEmpty else { return nil }
        let cur: Currency = e.currency(for: co)
        let s: ItemModels.SupplyLine? = p.supply
        let units: Int = p.record?.monthlyUnits ?? 0
        let weeks: Int = e.itemRepickWeeksLeft(companyID: co.id, itemID: id)
        let hasOne: Bool = p.record?.supplierID != nil
        let fee: Double? = hasOne ? e.itemCancelFee(companyID: co.id, itemID: id) : nil
        let price: String = s.map { (x: ItemModels.SupplyLine) -> String in itemAmount(x.buyPrice, cur) + " a unit" } ?? "Not chosen"
        var level: String = ""
        if let s { level = s.discount > 0.0001 ? Currency.percent(s.discount, decimals: 0) + " below list" : "List price" }
        var deliver: [Line] = [Line(label: "Delivers", value: p.item.name), Line(label: "Price", value: price)]
        if let s, s.leadDays > 0 { deliver.append(Line(label: "Lead time", value: "\(s.leadDays) days")) }
        if let s, s.need > 0 { deliver.append(Line(label: "What it needs", value: "\(s.need) units a month")) }
        if let s { deliver.append(Line(label: "Room left with them", value: "\(s.capacityFree) units a month")) }
        var terms: [Line] = []
        if let s {
            terms.append(Line(label: "Relationship", value: s.relationshipWord))
            if s.discount > 0.0001 { terms.append(Line(label: "Your discount", value: Currency.percent(s.discount, decimals: 0))) }
        }
        if let fee { terms.append(Line(label: "Ending it", value: "about " + cur.tidyShort(fee))) }
        terms.append(Line(label: "Changing supplier", value: weeks > 0 ? "again in \(weeks.weeksText)" : "free to change"))
        var note: String?
        if weeks > 0 { note = "You changed this supplier recently. You can pick another one in \(weeks.weeksText)." }
        return SupplierFacts(subject: .item(id), what: p.item.name, kind: p.item.isService ? "Service" : "Product", supplier: s?.vendorName ?? "No supplier chosen",
                             logoID: s?.logoID ?? "", ownerName: s?.owner ?? "", ownerCode: s?.ownerCode ?? "", chosen: s != nil, price: price, level: level,
                             lead: s.map { (x: ItemModels.SupplyLine) -> String in x.leadDays > 0 ? "\(x.leadDays) days" : "" } ?? "",
                             reliability: reliabilityWord(s?.reliability), trust: s?.reliability, termsLine: units > 0 ? "\(units) units a month" : "Pick one so it can be stocked",
                             deliver: deliver, terms: terms, note: note, canChange: true, endFee: fee, fit: s?.fit ?? .fine,
                             company: s.map { (x: ItemModels.SupplyLine) -> SupplierCompany in SupplierCompany.from(x, engine: e) })
    }

    @MainActor private static func line(_ e: GameEngine, _ co: Company, _ id: String, market: SupplyMarketStore, rows: [SupplyRow]?, inputs: [SupplierInput]?) -> SupplierFacts? {
        let all: [SupplyRow] = rows ?? e.supplyLines(companyID: co.id).flatMap { (g: SupplyGroup) -> [SupplyRow] in g.rows }
        guard let r = all.first(where: { (x: SupplyRow) -> Bool in x.id == id }) else { return nil }
        let cur: Currency = e.currency(for: co)
        let contract: SupplyContract? = market.service.contract(buyerCompanyID: co.id, lineID: id)
        let listing: SupplyListing? = contract.flatMap { (c: SupplyContract) -> SupplyListing? in market.service.listing(c.listingID) }
        let now: SupplyOfferRow? = r.now
        let inputID: String = r.input ?? id
        let input: SupplierInput? = (inputs ?? e.supplierInputs(companyID: co.id)).first(where: { (i: SupplierInput) -> Bool in i.id == inputID })
        let option: SupplierOption? = input?.current
        let price: String = r.weekly.map { (w: Double) -> String in cur.tidyShort(w) + " a week" } ?? "Paid per job"
        var lead: String = ""
        if let l = listing { lead = SupplyMarketWords.lead(l.leadDays) } else if let l = now?.lead, !l.isEmpty { lead = l }
        var trust: Double? = now?.trust
        if let l = listing { trust = l.record.ordersTotal == 0 ? nil : l.record.deliveredShare }
        let fee: Double? = contract == nil ? nil : e.playerSupplyCancelFee(companyID: co.id, lineID: id)
        var fit: SupplyFit = now?.fit ?? .fine
        if let l = listing { fit = e.playerSupplyFit(companyID: co.id, listing: l, today: SupplyMarketStore.today(e)) }
        var deliver: [Line] = [Line(label: "Delivers", value: r.kind), Line(label: "Price", value: price)]
        if !lead.isEmpty { deliver.append(Line(label: "Lead time", value: lead)) }
        deliver.append(Line(label: "Quality", value: listing.map { (l: SupplyListing) -> String in SupplyMarketWords.quality(l.qualityTier) } ?? r.quality))
        deliver.append(Line(label: "What you need", value: "\(r.need) units a week"))
        if let f = now?.free, listing == nil { deliver.append(Line(label: "Room left with them", value: "\(f) units a week")) }
        deliver.append(Line(label: "Demand", value: r.scale))
        var terms: [Line] = []
        if let o = option, let rel = o.relationshipWord { terms.append(Line(label: "Relationship", value: rel)) }
        if let d = option?.discount, d > 0.0001 { terms.append(Line(label: "Your discount", value: Currency.percent(d, decimals: 1))) }
        if let x = option?.dealExtra, x > 0.0001 { terms.append(Line(label: "Special deal", value: Currency.percent(x, decimals: 1) + " extra off")) }
        if let next = option?.nextLevel { terms.append(Line(label: "Next level", value: next)) }
        if let l = listing {
            terms.append(Line(label: "Payment", value: l.termsDays <= 0 ? "On delivery" : "\(l.termsDays) days after delivery"))
        } else if let t = input?.paymentTerms.first(where: { (p: PaymentTermChoice) -> Bool in p.isCurrent }) {
            terms.append(Line(label: "Payment", value: t.name))
        }
        if let fee { terms.append(Line(label: "Ending it", value: "about " + cur.tidyShort(fee))) }
        let canChange: Bool = r.governed == nil && (r.canSwitch || !SupplyMarketCatalogue.tradesSupplying(line: id).isEmpty)
        var negotiateInput: String?
        var negotiateVendor: String?
        if let inp = input, inp.governedBy == nil, let o = option, o.negotiable, let v = o.vendorID { negotiateInput = inp.id; negotiateVendor = v }
        let paying: String = input?.paymentTerms.first(where: { (p: PaymentTermChoice) -> Bool in p.isCurrent })?.name ?? ""
        let termsLine: String = listing.map { (l: SupplyListing) -> String in l.termsDays <= 0 ? "Pay on delivery" : "Pay \(l.termsDays) days after delivery" } ?? (paying.isEmpty ? r.scale : "Payment: " + paying.lowercased())
        let company: SupplierCompany? = listing.map { (l: SupplyListing) -> SupplierCompany in SupplierCompany.from(l, engine: e) } ?? now.map { (o: SupplyOfferRow) -> SupplierCompany in SupplierCompany.from(o, engine: e) }
        return SupplierFacts(subject: .line(id), what: r.title, kind: r.group, supplier: listing?.companyName ?? contract?.supplierName ?? r.current,
                             logoID: company?.logoID ?? "", ownerName: company?.owner ?? "", ownerCode: company?.ownerCode ?? "", chosen: true, price: price,
                             level: listing.map { (l: SupplyListing) -> String in SupplyMarketWords.price(l.priceTier) } ?? (now?.priceLevel ?? ""), lead: lead, reliability: r.reliability, trust: trust,
                             late: r.note != nil, termsLine: termsLine, deliver: deliver, terms: terms, note: r.governed ?? r.note, governed: r.governed, canChange: canChange,
                             endFee: fee, negotiateInput: negotiateInput, negotiateVendor: negotiateVendor,
                             coolingUntil: negotiateVendor == nil ? nil : option?.coolingUntil, fit: fit, company: company)
    }
}

struct ReliabilityMeter: View {
    var trust: Double?
    var word: String

    var body: some View {
        if let t = trust {
            let share: Double = min(1, max(0, t))
            MBRingGauge(value: share, label: "Delivered on time", tone: share >= 0.95 ? .gain : share >= 0.88 ? .brass : .caution, size: .s64,
                        centreText: "\(Int(saturating: (share * 100).rounded()))%")
        } else {
            Text(word).mbText(.caption, color: MB.inkSoft)
        }
    }
}

struct SupplierListRow: View {
    var facts: SupplierFacts
    var identifier: String = ""
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            MBRow(title: facts.what.tidyText, subtitle: facts.supplier.tidyText, chevron: true, leading: {
                SupplierLogo(logoID: facts.logoID, name: facts.chosen ? facts.supplier : facts.what)
            }, trailing: {
                VStack(alignment: .trailing, spacing: MB.Space.xs) {
                    Text(facts.price.tidyText).mbText(.rowFigure, color: MB.ink).lineLimit(1)
                        .contentTransition(.numericText())
                        .animation(MBMotion.roll, value: facts.price)
                    HStack(spacing: MB.Space.xs) {
                        if facts.company?.isOwn == true { YoursMark() }
                        status
                    }
                }
            })
        }
        .buttonStyle(MBPressStyle())
        .accessibilityHint("Opens the supplier")
        .modifier(OptionalIdentifier(identifier: identifier))
    }

    @ViewBuilder private var status: some View {
        if !facts.chosen {
            MBStatusPill(text: "Pick one", state: .bad)
        } else if facts.late || (facts.trust ?? 1) < 0.88 {
            MBStatusPill(text: "Late", state: .tight)
        } else if facts.fit != .fine {
            FitMark(fit: facts.fit)
        } else if (facts.trust ?? 0) >= 0.95 || facts.reliability == "Reliable" {
            MBStatusPill(text: "On time", state: .ok)
        } else {
            FitMark(fit: facts.fit, showsFits: true)
        }
    }
}

struct SupplierProfileScreen: View {
    @Environment(GameStore.self) var store
    @ObservedObject private var market: SupplyMarketStore = SupplyMarketStore.shared
    @Environment(\.dismiss) private var dismiss
    var companyID: Int
    var subject: SupplierSubject

    @State private var choosing: SupplierSubject?
    @State private var talk: SupplierTalk?

    var body: some View {
        if let e = store.engine, let co = e.state.company(companyID), let f = SupplierFacts.make(e, co, subject, market: market) {
            content(e, co, f)
        } else {
            MBEmptyState(drawing: .nothingFound, title: "This supplier is gone.", actionTitle: "Back", action: { dismiss() })
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .mbScreen(title: "Supplier", showsBack: true)
        }
    }

    private func content(_ e: GameEngine, _ co: Company, _ f: SupplierFacts) -> some View {
        MBScroll {
            if let c = f.company {
                SupplierCompanyCard(company: c, onOpenOwner: { store.push(.supplierOwner(c.ownerRef)) }).mbCard()
            } else {
                MBRow(title: f.supplier.tidyText, leading: { SupplierLogo(logoID: f.logoID, name: f.chosen ? f.supplier : f.what) }).mbCard()
            }
            HStack(spacing: MB.Space.gutter) {
                VStack(alignment: .leading, spacing: MB.Space.s) {
                    Text("Delivery").mbText(.caption, color: MB.inkSoft)
                    ReliabilityMeter(trust: f.trust, word: f.reliability)
                    if !f.lead.isEmpty { Text(f.lead.tidyText).mbText(.caption, color: MB.inkSoft) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .mbCard(lift: .flat)
                VStack(alignment: .leading, spacing: MB.Space.s) {
                    Text(f.level.isEmpty ? "Price" : f.level).mbText(.caption, color: MB.inkSoft)
                    Text(f.price.tidyText).mbText(.cardFigure, color: MB.inkBright).lineLimit(2).minimumScaleFactor(0.7)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .mbCard(lift: .flat)
            }
            facts("What they deliver to you", f.deliver)
            if !f.terms.isEmpty { facts("Terms", f.terms) }
            if let note = f.note {
                Text(note.tidyText).mbText(.caption, color: MB.caution).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            }
            actions(e, co, f)
        }
        .mbSheet(item: $choosing) { (s: SupplierSubject) in
            SupplierPopup(companyID: companyID, subject: s, onClose: { choosing = nil }, onOpenOwner: { (ref: SupplierOwnerRef) in
                choosing = nil
                store.push(.supplierOwner(ref))
            }).environment(store)
        }
        .fullScreenCover(item: $talk) { (t: SupplierTalk) in
            SupplierNegotiateSheet(companyID: companyID, input: t.input, vendorID: t.vendor, vendorName: f.supplier, crest: EmpireArt.logo(f.logoID), onClose: { talk = nil }).environment(store)
        }
        .task { market.sync(store) }
        .mbScreen(title: f.supplier.tidyText, subtitle: f.what.tidyText, showsBack: true)
        .accessibilityIdentifier("supplier-profile")
    }

    private func facts(_ title: String, _ lines: [SupplierFacts.Line]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).mbText(.cardTitle, color: MB.ink).padding(.bottom, MB.Space.s)
            ForEach(lines) { (l: SupplierFacts.Line) in
                MBRow(title: l.label, trailing: {
                    Text(l.value.tidyText).mbText(.rowFigure, color: MB.ink).multilineTextAlignment(.trailing).lineLimit(2)
                })
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }

    @ViewBuilder private func actions(_ e: GameEngine, _ co: Company, _ f: SupplierFacts) -> some View {
        VStack(spacing: MB.Space.s) {
            if f.canChange {
                Button(f.chosen ? "Change supplier" : "Choose a supplier") { choosing = f.subject }
                    .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                    .accessibilityIdentifier("supplier-change")
            }
            if let input = f.negotiateInput, let vendor = f.negotiateVendor {
                if let until = f.coolingUntil {
                    MBStatusPill(text: "Talks closed until week \(until)", state: .closed)
                    Button("Negotiate") {}
                        .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                        .disabled(true)
                        .accessibilityHint("They will talk again in week \(until).")
                } else {
                    Button("Negotiate") { talk = SupplierTalk(input: input, vendor: vendor) }
                        .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                        .accessibilityIdentifier("supplier-negotiate")
                }
            }
            if let fee = f.endFee {
                Text("Ending it costs about " + e.currency(for: co).tidyShort(fee) + ".").mbText(.caption, color: MB.inkSoft)
                MBHoldButton(title: "Hold to end", doneTitle: "Ended", tone: .danger, identifier: "supplier-end") { end(f) }
            }
            if !f.canChange, let why = f.governed {
                Text(why.tidyText).mbText(.caption, color: MB.inkFaint).fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func end(_ f: SupplierFacts) {
        let cid: Int = companyID
        var why: String?
        switch f.subject {
        case .item(let item):
            let r: SettingResult? = store.act { $0.cancelItemSupplier(companyID: cid, itemID: item) }
            if case .refused(let w)? = r { why = w }
        case .line(let line):
            why = market.end(store, companyID: cid, lineID: line)
        }
        if let why {
            MBHaptics.play(.refuse)
            store.show(why, tone: "warn")
            return
        }
        store.show("\(f.what.tidyText) supply ended.", tone: "n")
    }
}

struct SupplierTalk: Identifiable {
    var input: String
    var vendor: String
    var id: String { input + "|" + vendor }
}

struct SupplierTalkSummary: Equatable {
    var vendorID: String
    var vendorName: String
    var crest: MBArtKey?
    var usual: Double
    var asks: [Double]
}

extension MBTalkRouter {
    static func supplierTalk(_ s: SupplierTalkSummary) -> MBTalk {
        let party = MBTalkParty(name: s.vendorName, role: "Supplier", crest: s.crest, icon: .truck)
        let id = "supplier.\(s.vendorID)"
        let intro = MBChatMessage(id: "\(id).0", kind: .theirs, sender: party,
                                  text: "Ask for an extra discount on top of what you get now. A bold ask can make me end the talks for a while.")
        let track = MBChatMessage(id: "\(id).1", kind: .payTrack, sender: party,
                                  payTrack: MBPayTrackModel(theirAsk: s.usual, yourOffer: s.asks.first ?? s.usual, range: 0.5...6,
                                                            marks: [MBPayTrackModel.Mark(label: "Their usual", value: s.usual)]))
        var options: [MBChatOption] = s.asks.map { (a: Double) -> MBChatOption in
            MBChatOption(id: "ask:\(a)", title: "Ask for " + String(format: "%.1f%%", a), role: .positive)
        }
        options.append(MBChatOption(id: "back", title: "Back", role: .neutral))
        return MBTalk(id: id, kind: .supplier, party: party, title: s.vendorName, status: .needsAnswer, messages: [intro, track], options: options)
    }
}

struct SupplierNegotiateSheet: View {
    @Environment(GameStore.self) var store
    var companyID: Int
    var input: String
    var vendorID: String
    var vendorName: String
    var crest: MBArtKey? = nil
    var onClose: () -> Void

    @State private var asked: Double = 1
    @State private var counterAsk: Double?
    @State private var afterClose: (@MainActor (GameStore) -> Void)?

    private var summary: SupplierTalkSummary {
        SupplierTalkSummary(vendorID: vendorID, vendorName: vendorName.tidyText, crest: crest, usual: 2.5, asks: [1, 2.5, 4])
    }

    var body: some View {
        MBChatScreen(talk: MBTalkRouter.supplierTalk(summary), onAnswer: { (o: MBChatOption) -> MBTalkStep? in answer(o) }, onBack: { finish() })
            .accessibilityIdentifier("supplier-negotiate-sheet")
    }

    private func finish() {
        let pending = afterClose
        onClose()
        if let pending { pending(store) }
    }

    private func line(_ text: String, _ n: Int) -> MBChatMessage {
        MBChatMessage(id: "supplier.\(vendorID).r\(n).\(UUID().uuidString)", kind: .theirs, sender: MBTalkParty(name: vendorName.tidyText, role: "Supplier", crest: crest, icon: .truck), text: text)
    }

    private func system(_ text: String) -> MBChatMessage {
        MBChatMessage(id: "supplier.\(vendorID).s.\(UUID().uuidString)", kind: .system, text: text)
    }

    private var backOption: MBChatOption { MBChatOption(id: "back", title: "Back", role: .neutral) }

    private var askOptions: [MBChatOption] {
        summary.asks.map { (a: Double) -> MBChatOption in MBChatOption(id: "ask:\(a)", title: "Ask for " + String(format: "%.1f%%", a), role: .positive) } + [backOption]
    }

    private func answer(_ option: MBChatOption) -> MBTalkStep? {
        if option.id == "back" {
            finish()
            return nil
        }
        let share: Double
        if option.id == "take", let c = counterAsk {
            share = c
        } else if option.id.hasPrefix("ask:"), let v = Double(option.id.dropFirst(4)) {
            share = v
            asked = v
        } else {
            return nil
        }
        let id: Int = companyID
        let inputID: String = input
        let vendor: String = vendorID
        let reply: SupplyDeals.Talk? = store.act { (g: inout GameEngine) -> SupplyDeals.Talk in g.negotiateSupplier(companyID: id, input: inputID, vendorID: vendor, ask: share / 100) }
        switch reply {
        case .agreed(let extra)?:
            let text: String = String(format: "%.1f%% extra off", extra * 100)
            afterClose = { (s: GameStore) in s.saved(text) }
            return MBTalkStep(messages: [line("Agreed. \(text).", 0), system("Deal agreed")], options: [], status: .resolved)
        case .countered(let c)?:
            counterAsk = c.amount * 100
            var messages: [MBChatMessage] = [
                line("I will not go that far.", 1),
                MBChatMessage(id: "supplier.\(vendorID).f.\(UUID().uuidString)", kind: .figures,
                              figures: [MBChatFigure(label: "You asked " + String(format: "%.1f%%", asked), value: asked, tone: .neutral),
                                        MBChatFigure(label: "They give " + String(format: "%.1f%%", c.amount * 100), value: c.amount * 100, tone: .gain)])
            ]
            if c.isFinal { messages.append(system("That is their last word.")) }
            return MBTalkStep(messages: messages, options: [MBChatOption(id: "take", title: "Take it", role: .positive), backOption], status: .needsAnswer)
        case .refused?:
            return MBTalkStep(messages: [line("No. Try a smaller ask.", 2)], options: askOptions, status: .needsAnswer)
        case .walkedAway(let until)?:
            MBHaptics.play(.dealLost)
            MBSound.play(.dealLost)
            let text: String = "\(vendorName.tidyText) ended the talks until week \(until)."
            afterClose = { (s: GameStore) in s.show(text, tone: "bad") }
            return MBTalkStep(messages: [line("That is too much. We are done talking for now.", 3), system("Talks ended until week \(until)")], options: [], status: .closed)
        case .cooling(let until)?:
            return MBTalkStep(messages: [line("We will talk again in week \(until).", 4)], options: [backOption], status: .needsAnswer)
        case .notAllowed?:
            return MBTalkStep(messages: [line("This supplier is fixed by a chain rule or an agreement.", 5)], options: [backOption], status: .needsAnswer)
        case .notNeeded(let why)?:
            return MBTalkStep(messages: [line(why, 6)], options: [backOption], status: .needsAnswer)
        case nil:
            return nil
        }
    }
}
