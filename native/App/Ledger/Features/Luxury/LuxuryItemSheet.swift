import SwiftUI
import GameCore
import Businesses
import Simulation
import Countries

struct LuxuryItemSummary: ScreenSummary {
    struct Spec: Equatable, Sendable, Identifiable {
        let label: String
        let value: String
        var id: String { label }
    }

    struct Finance: Equatable, Sendable {
        let down: Double
        let loan: Double
        let fee: Double
        let yearlyRate: Double
        let termMonths: Int
        let monthlyPayment: Double
    }

    let itemID: String
    let name: String
    let category: String
    let photo: ArtSource?
    let specs: [Spec]
    let price: Double
    let upkeep: Double
    let growth: Double
    let percent: String
    let finance: Finance?
    let due: Double
    let owned: Bool
    let open: Bool
    let threshold: Double
    let cash: Double
    let cashText: String
    let refusal: String?
    let week: Int
    let day: Int

    static func make(_ e: GameEngine, item it: Luxury.Item, financed: Bool) -> LuxuryItemSummary {
        var specs: [Spec] = [Spec(label: "Category", value: LuxuryFacts.categoryName(it)), Spec(label: "About", value: it.detail), Spec(label: "Outlook", value: it.trend)]
        if let est = Luxury.estateInfo(it.id) {
            specs.append(Spec(label: "Earns from", value: est.what))
        } else {
            specs.append(Spec(label: "Selling costs", value: "\(Figures.percent(Luxury.sellFee, decimals: 0)) of the value"))
        }
        let q = e.luxuryFinanceQuote(itemID: it.id)
        let fin: Finance? = financed ? q.map { Finance(down: $0.down, loan: $0.loan, fee: $0.fee, yearlyRate: $0.yearlyRate, termMonths: $0.termMonths, monthlyPayment: $0.monthlyPayment) } : nil
        let price: Double = e.luxuryPrice(itemID: it.id)
        let due: Double = financed ? (q?.dueAtClosing ?? price) : price
        let cash: Double = max(0, e.state.cash)
        return LuxuryItemSummary(
            itemID: it.id, name: it.name, category: LuxuryFacts.categoryName(it), photo: ArtLibrary.luxurySource(itemID: it.id), specs: specs,
            price: price, upkeep: it.monthlyUpkeep, growth: it.growth, percent: LuxuryFacts.percent(it.growth), finance: fin, due: due,
            owned: e.luxuryPieces.contains { $0.item.id == it.id }, open: e.luxuryOpen, threshold: e.luxuryGateThreshold, cash: cash, cashText: e.homeCurrency.compact(cash),
            refusal: financed ? q?.refusal : nil, week: e.state.week, day: e.state.day)
    }
}

struct LuxuryItemSheet: View {
    enum Settlement: Hashable { case cash, financed }

    @Environment(GameStore.self) var store
    var itemID: String
    var onBought: () -> Void
    @State private var settlement: Settlement = .cash

    var body: some View {
        if let e = store.engine, let item = Luxury.item(itemID), let s = store.summary("luxury.item." + itemID + (settlement == .financed ? ".fin" : ".cash"), { (e: GameEngine) -> LuxuryItemSummary in
            LuxuryItemSummary.make(e, item: item, financed: settlement == .financed)
        }) {
            let note: String? = LuxuryBuyNote.text(open: s.open, threshold: e.homeCurrency.compact(s.threshold), cashText: s.cashText,
                                                   shortBy: s.cash < s.due ? e.homeCurrency.compact(s.due - s.cash) : nil, refusal: s.refusal)
            VStack(alignment: .leading, spacing: MB.Space.l) {
                LuxuryPhotoHeader(source: s.photo)
                VStack(alignment: .leading, spacing: MB.Space.l) {
                    LuxuryPieceTitle(category: s.category, name: s.name)
                    MBFigureGrid(items: figures(s, e))
                    if let a = e.averagePrice(luxury: s.itemID) { MarketStrip(read: MarketStripRead(average: a), money: { (v: Double) -> String in e.homeCurrency.compact(v) }) }
                    LuxuryRuled(title: "About") {
                        MBRowStack(inset: 0) {
                            ForEach(s.specs.filter { $0.label != "Category" }) { (spec: LuxuryItemSummary.Spec) in
                                MBRow(title: spec.label) { Text(spec.value).mbText(.body).multilineTextAlignment(.trailing) }
                            }
                            MBRow(title: "Value change a year") { MBPill(text: s.percent, direction: s.growth >= 0 ? .up : .down) }
                        }
                    }
                    settlementBlock(s, e)
                }
                .padding(.horizontal, MB.Space.page)
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("luxury-item-sheet")
            .mbSheetFooter {
                if let note {
                    Text(note).mbText(.caption, color: MB.caution)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, MB.Space.page)
                        .accessibilityIdentifier("luxury-buy-note")
                }
                BrandPayBar(total: s.due, currencyCode: e.homeCurrencyCode, caption: "Due at closing",
                            holdTitle: (s.owned ? "Buy another, pay " : "Pay ") + e.homeCurrency.compact(s.due),
                            blockedReason: note,
                            identifier: "luxury-confirm", pay: { buy(s, e) })
            }
        }
    }

    private func figures(_ s: LuxuryItemSummary, _ e: GameEngine) -> [MBFigureItem] {
        let after: Double = s.cash - s.due
        return [MBFigureItem(label: "Price", value: e.homeCurrency.compact(s.price), tint: MB.brass),
                MBFigureItem(label: "Upkeep a month", value: e.homeCurrency.compact(s.upkeep)),
                MBFigureItem(label: "Balance after", value: after < 0 ? "Not enough" : e.homeCurrency.compact(after),
                             note: s.finance == nil ? "" : "with 20% down", tint: after < 0 ? MB.loss : MB.ink)]
    }

    private func settlementBlock(_ s: LuxuryItemSummary, _ e: GameEngine) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Settlement").mbText(.caption, color: MB.inkSoft)
            MBSegmented(selection: $settlement, items: [Settlement.cash, .financed],
                        title: { (t: Settlement) -> String in t == .cash ? "Cash" : "Financed" }, style: .tabs, label: "Settlement")
                .accessibilityIdentifier("luxury-settle")
            Text(settlement == .cash ? "Paid in full from your cash." : "20% down; the bank lends the rest.").mbText(.caption, color: MB.inkSoft)
            if let f = s.finance {
                MBRowStack {
                    MBRow(title: "Down payment (20%)") { MBMoney(amount: f.down, currency: e.homeCurrency, role: .rowFigure) }.mbStagger(0)
                    MBRow(title: "Bank loan") { MBMoney(amount: f.loan, currency: e.homeCurrency, role: .rowFigure) }.mbStagger(1)
                    MBRow(title: "Bank fee") { MBMoney(amount: f.fee, currency: e.homeCurrency, role: .rowFigure) }.mbStagger(2)
                    MBRow(title: "Interest a year") { Text(Figures.percent(f.yearlyRate, decimals: 2)).mbText(.rowFigure) }.mbStagger(3)
                    MBRow(title: "Repayment a month, \(f.termMonths) months") { MBMoney(amount: f.monthlyPayment, currency: e.homeCurrency, role: .rowFigure) }.mbStagger(4)
                }
            }
        }
    }

    private func buy(_ s: LuxuryItemSummary, _ e: GameEngine) -> BrandPayResult {
        let financed: Bool = settlement == .financed
        if financed {
            switch store.act({ $0.buyLuxuryFinanced(itemID: s.itemID) }) {
            case .ok?: break
            case .notEnoughCash?: return .refused("Not enough cash for the down payment and the bank fee.")
            case .refused(let why)?: return .refused(why)
            default: return .refused("This purchase is not possible.")
            }
        } else {
            switch store.act({ $0.buyLuxury(itemID: s.itemID) }) {
            case .ok?: break
            case .notEnoughCash?: return .refused("Not enough cash for this purchase.")
            default: return .refused("This purchase is not possible.")
            }
        }
        onBought()
        store.postSource(.luxury(name: s.name, price: e.homeCurrency.amount(s.price), itemID: s.itemID))
        let lines: [MBReceiptLine] = financed
            ? [MBReceiptLine(id: "down", name: s.name + ", down payment", amount: s.finance?.down ?? s.due), MBReceiptLine(id: "fee", name: "Bank fee", amount: s.finance?.fee ?? 0)]
            : [MBReceiptLine(id: "price", name: s.name, amount: s.price)]
        let date: String = BrandMoney.dateText(week: s.week, day: s.day)
        let reference: String = "LX-" + s.itemID.uppercased()
        let caption: String = financed ? "Paid now \u{00B7} loan of " + e.homeCurrency.compact(s.finance?.loan ?? 0) + " for the rest" : "Paid now"
        return .paid(MBReceiptSummary(id: reference + date, app: .luxury, brand: "Luxury", lines: lines, total: s.due, totalCaption: caption,
                                      currencyCode: e.homeCurrencyCode, dateText: date, reference: reference, targetID: "luxury-tab-vault"))
    }
}
