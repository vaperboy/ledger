import SwiftUI
import GameCore
import Countries
import Businesses
import Events
import Simulation

struct SellPartPage: View {
    @Environment(GameStore.self) var store
    var companyID: Int
    @State private var percent: Double = 10
    @State private var toPlayers = false
    @State private var toPublic = false
    @State private var onExchange = false

    var body: some View {
        let co: Company? = store.engine?.state.company(companyID)
        LookPage(title: "Sell a part", detail: co?.name ?? "", sky: 180) {
            if let e = store.engine, let co {
                content(e, co)
            } else {
                MBEmptyState.nothingYet(title: "This company is no longer yours.", action: nil)
            }
        }
        .navigationDestination(isPresented: $toPlayers) {
            MBTaskPage(title: "Sell to players", subtitle: co?.name ?? "") {
                TradeListingEditor(target: .business(companyID), listed: { toPlayers = false }, startShare: chosen).environment(store)
            }
        }
        .navigationDestination(isPresented: $toPublic) { GoPublicPage(companyID: companyID).environment(store) }
        .navigationDestination(isPresented: $onExchange) { PublicCompanyPage(companyID: companyID).environment(store) }
    }

    private var largest: Int {
        store.engine.map { (e: GameEngine) -> Int in CompanySale.largestShareSold(e.state, companyID: companyID) } ?? 0
    }

    private var chosen: Int { min(max(Int(percent.rounded()), 1), max(largest, 1)) }

    private func content(_ e: GameEngine, _ co: Company) -> some View {
        let cur: Currency = e.currency(for: co)
        let most: Int = largest
        let pct: Int = chosen
        let block: String? = e.businessShareBlock(companyID: companyID, percent: pct)
        let price: Double? = e.businessShareBand(companyID: companyID, percent: pct)?.referencePrice
        let gets: Double? = price.flatMap { (p: Double) -> Double? in e.businessSaleQuote(companyID: companyID, percent: pct, price: p)?.youKeepAfterTax }
        let after: Double = max(0, co.ownership - Double(pct))
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            Text(headline(after: after, gets: most > 0 ? gets : nil, cur: cur)).mbText(.pageTitle, color: MB.ink).fixedSize(horizontal: false, vertical: true)
            Text(after > PublicRules.controlAbove ? "You still decide. At \(Figures.percentPoints(PublicRules.controlAbove, decimals: 0)) or less others could outvote you." : "Others could outvote you.")
                .mbText(.body, color: after > PublicRules.controlAbove ? MB.inkSoft : MB.caution)
                .fixedSize(horizontal: false, vertical: true)
            if most > 0 {
                HStack {
                    Text("Part you sell").mbText(.name, color: MB.ink)
                    Spacer(minLength: MB.Space.s)
                    Text(Figures.percentPoints(Double(pct), decimals: 0)).mbText(.rowFigure, color: MB.inkSoft).monospacedDigit()
                }
                MBSlider(value: $percent, range: 1...Double(max(most, 2)), step: 1, marks: [], label: "Part you sell")
                    .accessibilityIdentifier("sell-part-percent")
                HStack {
                    Text(Figures.percentPoints(1, decimals: 0)).mbText(.caption, color: MB.inkSoft)
                    Spacer(minLength: MB.Space.s)
                    Text(Figures.percentPoints(Double(most), decimals: 0)).mbText(.caption, color: MB.inkSoft)
                }
                OwnershipBar(segments: segments(e, co, sold: Double(pct)), highlight: "new", labelled: true)
            }
            if let block { Text(block).mbText(.caption, color: MB.caution).fixedSize(horizontal: false, vertical: true) }
            MBRowStack {
                if e.jvCanStart(companyID: companyID) {
                    OwnerInviteRow(companyID: companyID, title: "Offer it to a friend", detail: "New shares. The company gets the money")
                }
                row(icon: .cart, title: "Sell to players", detail: "Price limits keep it fair", identifier: "sell-part-players") { toPlayers = true }
                    .disabled(block != nil)
                if e.isListed(companyID: companyID) {
                    row(icon: .chartUp, title: "On the stock exchange", detail: "Share price and results", identifier: "sell-part-exchange") { onExchange = true }
                } else {
                    row(icon: .chartUp, title: "Go public", detail: "Needs \(e.homeCurrency.compact(e.goingPublicMinimum)) value", identifier: "sell-open-public") { toPublic = true }
                }
            }
        }
    }

    private func headline(after: Double, gets: Double?, cur: Currency) -> String {
        let kept: String = "Keep \(Figures.percentPoints(after, decimals: 0))"
        guard let gets else { return kept }
        return "\(kept), get about \(cur.compact(gets))"
    }

    private func segments(_ e: GameEngine, _ co: Company, sold: Double) -> [OwnershipBar.Segment] {
        var out: [OwnershipBar.Segment] = [OwnershipBar.Segment(id: "you", label: "You", percent: max(0, co.ownership - sold), isYou: true, text: "You \(Figures.percentPoints(max(0, co.ownership - sold), decimals: 0))")]
        for h in e.owners(companyID: co.id).sorted(by: { $0.pct > $1.pct }) {
            out.append(OwnershipBar.Segment(id: h.name, label: h.name, percent: h.pct, isYou: false))
        }
        out.append(OwnershipBar.Segment(id: "new", label: "New", percent: sold, isYou: false, color: MB.gain))
        return out
    }

    private func row(icon: MBIcon, title: String, detail: String, identifier: String, action: @escaping () -> Void) -> some View {
        Button { MBHaptics.play(.tick); action() } label: {
            OwnerActionRow(icon: icon, title: title, detail: detail)
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityIdentifier(identifier)
    }
}

struct GoPublicPage: View {
    @Environment(GameStore.self) var store
    @Environment(MBEventCenter.self) private var events
    @Environment(\.dismiss) private var dismiss
    var companyID: Int
    @State private var percent = 100.0
    @State private var quote: CompanySale.PublicQuote?

    var body: some View {
        let co: Company? = store.engine?.state.company(companyID)
        LookPage(title: "Go public", detail: co?.name ?? "") {
            if let e = store.engine, let co {
                content(e, co)
            } else {
                MBEmptyState.nothingYet(title: "This company is no longer yours.", action: nil)
            }
        }
        .task(id: Int(saturating: percent.rounded())) {
            try? await Task.sleep(for: .milliseconds(50))
            guard !Task.isCancelled, let e = store.engine else { return }
            quote = e.publicQuote(companyID: companyID, percent: Int(saturating: percent.rounded()))
        }
    }

    private func content(_ e: GameEngine, _ co: Company) -> some View {
        let cur: Currency = e.currency(for: co)
        let pct: Int = Int(saturating: percent.rounded())
        let shown = Binding<Double>(get: { percent }, set: { (v: Double) in percent = (v / 5).rounded() * 5 })
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            Text("\(co.name) \u{00B7} you own \(Figures.percentPoints(co.ownership, decimals: 0))").mbText(.caption, color: MB.inkSoft)
            Text(pct >= 100 ? "All of your part" : "\(Figures.percentPoints(Double(pct), decimals: 0)) of your part").mbText(.cardTitle)
            MBSlider(value: shown, range: 10...100, step: 5, marks: [], label: "Share of your part to sell")
                .accessibilityIdentifier("sell-percent")
            OwnershipBar(segments: [
                .init(id: "kept", label: "Kept", percent: Double(100 - pct), isYou: true),
                .init(id: "sold", label: "Sold", percent: Double(pct), isYou: false),
            ])
            Text("Shares list at a small discount. You keep control.").mbText(.caption, color: MB.inkSoft).lineLimit(2).fixedSize(horizontal: false, vertical: true)
            if let q = quote {
                figures(q, cur)
                if let why = q.problem { Text(why).mbText(.caption, color: MB.loss).fixedSize(horizontal: false, vertical: true) }
                action(q, co)
            }
        }
    }

    private func line(_ label: String, _ value: Double, _ cur: Currency, prefix: String = "", strong: Bool = false) -> some View {
        HStack {
            Text(label).mbText(strong ? .bodyStrong : .body, color: strong ? MB.ink : MB.inkSoft)
            Spacer(minLength: MB.Space.s)
            if !prefix.isEmpty { Text(prefix).mbText(.rowFigure, color: strong ? MB.ink : MB.inkSoft) }
            MBRollingFigure(value: value, currency: cur, role: .rowFigure, feedback: false)
        }
    }

    private func figures(_ q: CompanySale.PublicQuote, _ cur: Currency) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            line("Expected price", q.expected, cur)
            line("Fee and tax", q.fee + q.tax, cur, prefix: "\u{2212}")
            line("You get", q.youGet, cur, strong: true)
            HStack {
                Text("You keep").mbText(.body, color: MB.inkSoft)
                Spacer(minLength: MB.Space.s)
                Text(q.ownershipAfter < 0.5 ? "Nothing: sold" : "\(Figures.percentPoints(q.ownershipAfter, decimals: 0))").mbText(.rowFigure).monospacedDigit()
            }
        }
    }

    private func action(_ q: CompanySale.PublicQuote, _ co: Company) -> some View {
        MBConfirmButton(title: "Go public", doneTitle: "Listed", tone: .danger, identifier: "sell-go") { start(q, co) }
            .disabled(q.problem != nil)
            .accessibilityHint(q.problem ?? "")
    }

    private func start(_ q: CompanySale.PublicQuote, _ co: Company) {
        let id: Int = companyID
        let pct: Int = q.pct
        let name: String = co.name
        switch store.act({ $0.goPublic(companyID: id, percent: pct) }) {
        case .started?:
            dismiss()
            if let e = store.engine {
                events.post(MBEvent(id: "listed-\(id)", level: .moment, family: .dealSigned, title: "Listed", text: "\(name) is listed on the stock exchange.",
                                    amount: q.youGet, currencyCode: e.currency(for: co).country.currencyCode, companyID: id, face: nil,
                                    crest: EmpireArt.company(id, in: e), layout: .listing, seal: "Listed", painting: "moment.listed",
                                    feel: .bell, sound: .closingBell, link: nil, choices: [], messageID: nil))
            }
        case .refused(let why)?:
            MBHaptics.play(.refuse)
            store.show(why, tone: "warn")
        case nil: break
        }
    }
}
