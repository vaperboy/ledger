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
    let member: Bool
    let cash: Double
    let cashText: String
    let askBelow: Double
    let refusal: String?
    let week: Int
    let day: Int

    static func make(_ e: GameEngine, item it: Luxury.Item, financed: Bool) -> LuxuryItemSummary {
        var specs: [Spec] = [Spec(label: "Category", value: LuxuryFacts.categoryName(it)), Spec(label: "About", value: it.detail), Spec(label: "Outlook", value: it.trend)]
        if let est = Luxury.estateInfo(it.id) {
            specs.append(Spec(label: "Earns from", value: est.what))
        } else {
            specs.append(Spec(label: "Selling costs", value: "\(Int(saturating: (Luxury.sellFee * 100).rounded()))% of the value"))
        }
        let q = e.luxuryFinanceQuote(itemID: it.id)
        let fin: Finance? = financed ? q.map { Finance(down: $0.down, loan: $0.loan, fee: $0.fee, yearlyRate: $0.yearlyRate, termMonths: $0.termMonths, monthlyPayment: $0.monthlyPayment) } : nil
        let due: Double = financed ? (q?.dueAtClosing ?? it.price) : it.price
        let cash: Double = max(0, e.state.cash)
        return LuxuryItemSummary(
            itemID: it.id, name: it.name, category: LuxuryFacts.categoryName(it), photo: ArtLibrary.luxurySource(itemID: it.id), specs: specs,
            price: it.price, upkeep: it.monthlyUpkeep, growth: it.growth, percent: LuxuryFacts.percent(it.growth), finance: fin, due: due,
            owned: e.luxuryPieces.contains { $0.item.id == it.id }, member: e.luxuryGate == .accepted, cash: cash, cashText: e.homeCurrency.short(cash),
            askBelow: ConfirmThreshold.limit(step: ConfirmThreshold.step, currency: e.homeCurrency),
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
            ScrollView {
                VStack(alignment: .leading, spacing: MB.Space.l) {
                    LuxuryPicture(source: s.photo)
                        .aspectRatio(1 / 0.62, contentMode: .fit)
                        .clipShape(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous))
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text(s.category).mbText(.caption, color: MB.inkSoft)
                        Text(s.name).mbText(.screenTitle).accessibilityAddTraits(.isHeader)
                    }
                    MBRowStack {
                        ForEach(s.specs) { (spec: LuxuryItemSummary.Spec) in
                            MBRow(title: spec.label) { Text(spec.value).mbText(.body).multilineTextAlignment(.trailing) }
                        }
                    }
                    MBRowStack {
                        MBRow(title: "Acquisition price") { MBMoney(amount: s.price, currency: e.homeCurrency, role: .rowFigure) }
                        MBRow(title: "Monthly upkeep") { MBMoney(amount: s.upkeep, currency: e.homeCurrency, role: .rowFigure, kind: .cost).foregroundStyle(MB.loss) }
                        MBRow(title: "Value change a year") { MBPill(text: s.percent, direction: s.growth >= 0 ? .up : .down) }
                    }
                    settlementBlock(s, e)
                }
                .padding(.horizontal, MB.Space.page)
                .padding(.bottom, MB.Space.l)
            }
            .scrollIndicators(.hidden)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                BrandPayBar(total: s.due, currencyCode: e.homeCurrencyCode, caption: "Due at closing",
                            holdTitle: s.owned ? "Hold to buy another" : "Hold to buy",
                            blockedReason: !s.member ? "Apply for access to buy." : (s.cash < s.due ? "Your cash is \(s.cashText)." : s.refusal),
                            askBelow: s.askBelow, identifier: "luxury-confirm", pay: { buy(s, e) })
            }
            .accessibilityIdentifier("luxury-item-sheet")
        }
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
                    MBRow(title: "Interest a year") { Text(NumberStyle.home.percentPoints(f.yearlyRate * 100, decimals: 2)).mbText(.rowFigure) }.mbStagger(3)
                    MBRow(title: "Repayment a month, \(f.termMonths) months") { MBMoney(amount: f.monthlyPayment, currency: e.homeCurrency, role: .rowFigure) }.mbStagger(4)
                }
            }
            if let r = s.refusal { Text(r).mbText(.caption, color: MB.caution) }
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
        let lines: [MBReceiptLine] = financed
            ? [MBReceiptLine(id: "down", name: s.name + ", down payment", amount: s.finance?.down ?? s.due), MBReceiptLine(id: "fee", name: "Bank fee", amount: s.finance?.fee ?? 0)]
            : [MBReceiptLine(id: "price", name: s.name, amount: s.price)]
        let date: String = BrandMoney.dateText(week: s.week, day: s.day)
        let reference: String = "LX-" + s.itemID.uppercased()
        let caption: String = financed ? "Paid now \u{00B7} loan of " + e.homeCurrency.short(s.finance?.loan ?? 0) + " for the rest" : "Paid now"
        return .paid(MBReceiptSummary(id: reference + date, app: .luxury, brand: "Luxury", lines: lines, total: s.due, totalCaption: caption,
                                      currencyCode: e.homeCurrencyCode, dateText: date, reference: reference, targetID: "luxury-tab-vault"))
    }
}
