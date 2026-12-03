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
    var offerStatus: String? = nil
    var fit: SupplyFit = .fine
    var company: SupplierCompany? = nil

    static func reliabilityWord(_ share: Double?) -> String {
        guard let t = share else { return "Not tested yet" }
        return t >= 0.95 ? "Dependable" : t >= 0.88 ? "Steady" : "Patchy"
    }

    @MainActor static func make(_ e: GameEngine, _ co: Company, _ subject: SupplierSubject, market: SupplyMarketStore, rows: [SupplyRow]? = nil, inputs: [SupplierInput]? = nil) -> SupplierFacts? {
        switch subject {
        case .line(let id): return line(e, co, id, market: market, rows: rows, inputs: inputs)
        }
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
        let price: String = r.weekly.map { (w: Double) -> String in cur.short(w) + " a week" } ?? "Paid per job"
        var lead: String = ""
        if let l = listing { lead = SupplyMarketWords.lead(l.leadDays) } else if let l = now?.lead, !l.isEmpty { lead = l }
        var trust: Double? = now?.trust
        if let l = listing { trust = l.record.ordersTotal == 0 ? nil : l.record.deliveredShare }
        let fee: Double? = contract == nil ? nil : e.playerSupplyCancelFee(companyID: co.id, lineID: id)
        var fit: SupplyFit = now?.fit ?? .fine
        if let l = listing { fit = e.playerSupplyFit(companyID: co.id, listing: l, today: SupplyMarketStore.today(e)) }
        var deliver: [Line] = [Line(label: "Delivers", value: r.kind), Line(label: "Price", value: price)]
        if !lead.isEmpty { deliver.append(Line(label: "Lead time", value: lead)) }
        deliver.append(Line(label: "What you need", value: "\(r.need) units a week"))
        deliver.append(Line(label: "Demand", value: r.scale))
        var terms: [Line] = []
        if let o = option, let rel = o.relationshipWord { terms.append(Line(label: "Relationship", value: rel)) }
        if let d = option?.discount, d > 0.0001 { terms.append(Line(label: "Your discount", value: NumberStyle.home.percent(d, decimals: 1))) }
        if let next = option?.nextLevel { terms.append(Line(label: "Next level", value: next)) }
        if let l = listing {
            terms.append(Line(label: "Payment", value: l.termsDays <= 0 ? "On delivery" : "\(l.termsDays) days after delivery"))
        } else if let t = input?.paymentTerms.first(where: { (p: PaymentTermChoice) -> Bool in p.isCurrent }) {
            terms.append(Line(label: "Payment", value: t.name))
        }
        if let fee { terms.append(Line(label: "Ending it", value: "about " + cur.short(fee))) }
        let canChange: Bool = r.governed == nil && (r.canSwitch || !SupplyMarketCatalogue.tradesSupplying(line: id).isEmpty)
        let waiting: [SupplyOffers.Offer] = e.supplyOffers(companyID: co.id).filter { (o: SupplyOffers.Offer) -> Bool in o.lineID == id && o.isOpen }
        let offerStatus: String? = waiting.isEmpty ? nil : waiting.contains { (o: SupplyOffers.Offer) -> Bool in o.status == .countered } ? "Counter offer waiting" : "Offer sent, waiting for an answer"
        let paying: String = input?.paymentTerms.first(where: { (p: PaymentTermChoice) -> Bool in p.isCurrent })?.name ?? ""
        let termsLine: String = listing.map { (l: SupplyListing) -> String in l.termsDays <= 0 ? "Pay on delivery" : "Pay \(l.termsDays) days after delivery" } ?? (paying.isEmpty ? r.scale : "Payment: " + paying.lowercased())
        let company: SupplierCompany? = listing.map { (l: SupplyListing) -> SupplierCompany in SupplierCompany.from(l, engine: e) } ?? now.map { (o: SupplyOfferRow) -> SupplierCompany in SupplierCompany.from(o, engine: e) }
        return SupplierFacts(subject: .line(id), what: r.title, kind: r.group, supplier: listing?.companyName ?? contract?.supplierName ?? r.current,
                             logoID: company?.logoID ?? "", ownerName: company?.owner ?? "", ownerCode: company?.ownerCode ?? "", chosen: true, price: price,
                             level: listing.map { (l: SupplyListing) -> String in SupplyMarketWords.priceLevel(l.priceFactor) } ?? (now?.priceLevel ?? ""), lead: lead, reliability: r.reliability, trust: trust,
                             late: r.note != nil, termsLine: termsLine, deliver: deliver, terms: terms, note: r.governed ?? r.note, governed: r.governed, canChange: canChange,
                             endFee: fee, offerStatus: offerStatus, fit: fit, company: company)
    }
}

struct ReliabilityMeter: View {
    var trust: Double?
    var word: String

    var body: some View {
        if let t = trust {
            let share: Double = min(1, max(0, t))
            MBRingGauge(value: share, label: "Delivered on time", tone: share >= 0.95 ? .gain : share >= 0.88 ? .brass : .caution, size: .s64,
                        centre: "\(Int(saturating: (share * 100).rounded()))%")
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
            MBRow(title: facts.what, subtitle: facts.supplier, chevron: true, leading: {
                SupplierLogo(logoID: facts.logoID, name: facts.chosen ? facts.supplier : facts.what)
            }, trailing: {
                VStack(alignment: .trailing, spacing: MB.Space.xs) {
                    Text(facts.price).mbText(.rowFigure, color: MB.ink).lineLimit(1)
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
        .mbIdentifier(identifier)
    }

    @ViewBuilder private var status: some View {
        if let waiting = facts.offerStatus {
            MBStatusPill(text: waiting.hasPrefix("Counter") ? "Counter offer" : "Offer sent", state: .live)
        } else if !facts.chosen {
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

    var body: some View {
        if let e = store.engine, let co = e.state.company(companyID), let f = SupplierFacts.make(e, co, subject, market: market) {
            content(e, co, f)
        } else {
            MBEmptyState.nothingFound(title: "This supplier is gone.", actionTitle: "Back", action: { dismiss() })
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .mbScreen(title: "Supplier", showsBack: true)
        }
    }

    private func content(_ e: GameEngine, _ co: Company, _ f: SupplierFacts) -> some View {
        MBScroll {
            if let c = f.company {
                SupplierCompanyCard(company: c, onOpenOwner: { store.push(.supplierOwner(c.ownerRef)) }).mbCard()
            } else {
                MBRow(title: f.supplier, leading: { SupplierLogo(logoID: f.logoID, name: f.chosen ? f.supplier : f.what) }).mbCard()
            }
            HStack(spacing: MB.Space.gutter) {
                VStack(alignment: .leading, spacing: MB.Space.s) {
                    Text("Delivery").mbText(.caption, color: MB.inkSoft)
                    ReliabilityMeter(trust: f.trust, word: f.reliability)
                    if !f.lead.isEmpty { Text(f.lead).mbText(.caption, color: MB.inkSoft) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .mbCard(lift: .flat)
                VStack(alignment: .leading, spacing: MB.Space.s) {
                    Text(f.level.isEmpty ? "Price" : f.level).mbText(.caption, color: MB.inkSoft)
                    Text(f.price).mbText(.cardFigure, color: MB.inkBright).lineLimit(2).minimumScaleFactor(0.7)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .mbCard(lift: .flat)
            }
            facts("What they deliver to you", f.deliver)
            if !f.terms.isEmpty { facts("Terms", f.terms) }
            if let status = f.offerStatus {
                Text(status).mbText(.caption, color: MB.ink).frame(maxWidth: .infinity, alignment: .leading)
            }
            if let note = f.note {
                Text(note).mbText(.caption, color: MB.caution).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            }
            actions(e, co, f)
        }
        .mbSheet(item: $choosing) { (s: SupplierSubject) in
            SupplierPopup(companyID: companyID, subject: s, onClose: { choosing = nil }, onOpenOwner: { (ref: SupplierOwnerRef) in
                choosing = nil
                store.push(.supplierOwner(ref))
            }).environment(store)
        }
        .task { market.sync(store) }
        .accessibilityIdentifier("supplier-profile")
        .mbScreen(title: f.supplier, subtitle: f.what, showsBack: true)
    }

    private func facts(_ title: String, _ lines: [SupplierFacts.Line]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).mbText(.cardTitle, color: MB.ink).padding(.bottom, MB.Space.s)
            ForEach(lines) { (l: SupplierFacts.Line) in
                MBRow(title: l.label, trailing: {
                    Text(l.value).mbText(.rowFigure, color: MB.ink).multilineTextAlignment(.trailing).lineLimit(2)
                })
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }

    @ViewBuilder private func actions(_ e: GameEngine, _ co: Company, _ f: SupplierFacts) -> some View {
        VStack(spacing: MB.Space.s) {
            if f.canChange {
                Button(f.company?.isNone == false ? "Change supplier" : "Find a supplier") { choosing = f.subject }
                    .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                    .accessibilityIdentifier("supplier-change")
            }
            if let fee = f.endFee {
                Text("Ending it costs about " + e.currency(for: co).short(fee) + ".").mbText(.caption, color: MB.inkSoft)
                MBHoldButton(title: "Hold to end", doneTitle: "Ended", tone: .danger, identifier: "supplier-end") { end(f) }
            }
            if !f.canChange, let why = f.governed {
                Text(why).mbText(.caption, color: MB.inkFaint).fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func end(_ f: SupplierFacts) {
        let cid: Int = companyID
        var why: String?
        switch f.subject {
        case .line(let line):
            why = market.end(store, companyID: cid, lineID: line)
        }
        if let why {
            MBHaptics.play(.refuse)
            store.show(why, tone: "warn")
            return
        }
        store.show("\(f.what) supply ended.", tone: "n")
    }
}
