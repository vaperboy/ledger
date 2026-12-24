import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

struct CarSheetID: Identifiable, Hashable { var id: Int }

struct CarDealerSummary {
    struct Entry: Identifiable {
        var row: CarDealerRow
        var id: Int { row.id }
        var photo: String
        var detail: String
        var statusText: String
        var statusState: MBStatusPill.State
    }

    var currency: Currency
    var entries: [Entry]
    var used: Int
    var total: Int
    var supplier: String
    var hasBuyer: Bool
    var offers: [CarDealerOffer]
    var margin: String
    var hasContract: Bool
    var priceStep: Double

    static func make(_ e: GameEngine, _ co: Company) -> CarDealerSummary {
        let cur: Currency = e.currency(for: co)
        let rows: [CarDealerRow] = e.carDealerRows(companyID: co.id)
        let sp = e.carDealerSpaces(companyID: co.id)
        let con = e.carBrandContract(companyID: co.id)
        let entries: [Entry] = rows.map { (r: CarDealerRow) -> Entry in
            let word: String
            let state: MBStatusPill.State
            switch r.status {
            case .inStock: word = "In stock"; state = .ok
            case .reserved: word = "Reserved"; state = .live
            case .onOrder: word = "On order"; state = .closed
            }
            let figure: String = r.status == .inStock
                ? cur.compact(r.askingPrice) + " \u{00B7} " + (r.profit >= 0 ? "+" : "-") + usedCarMoney(r.profit, cur)
                : "List " + cur.compact(r.listPrice)
            return Entry(row: r, photo: UsedCarPhotos.name(family: r.body, title: r.title),
                         detail: word + " \u{00B7} " + (r.body.isEmpty ? "car" : r.body) + "\n" + figure, statusText: word, statusState: state)
        }
        return CarDealerSummary(currency: cur, entries: entries, used: sp.used, total: sp.total,
                                supplier: e.carDealerSupplier(companyID: co.id), hasBuyer: e.carDealerHasBuyer(companyID: co.id),
                                offers: e.carDealerOffers(companyID: co.id),
                                margin: Figures.percent(con?.margin ?? CarBrands.distributorMargin, decimals: 1),
                                hasContract: con != nil, priceStep: max(1, cur.scaledPrice(50)))
    }
}

struct CarDealerSection: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var company: Company
    @State private var carSheet: CarSheetID?
    @State private var ordering = false
    @State private var brandScreen = false

    var body: some View {
        let s: CarDealerSummary = store.memo("cardealer-\(company.id)") { (e: GameEngine) -> CarDealerSummary in CarDealerSummary.make(e, company) }
            ?? CarDealerSummary.make(engine, company)
        VStack(alignment: .leading, spacing: MB.Space.xl) {
            showroom(s)
            supplierBlock(s)
        }
        .mbSheet(item: $carSheet, title: { _ in "Car" }, detent: .fit) { (c: CarSheetID) in
            if let entry = s.entries.first(where: { $0.id == c.id && $0.row.status == .inStock }) {
                CarPriceSheet(companyID: company.id, car: entry.row, currency: s.currency, step: s.priceStep).environment(store)
            } else {
                Text("This car has been sold.").mbText(.body, color: MB.inkSoft)
            }
        }
        .mbSheet(isPresented: $ordering, title: "Order cars", detent: .half) {
            CarOrderSheet(companyID: company.id, offers: s.offers, supplier: s.supplier, free: max(0, s.total - s.used), currency: s.currency).environment(store)
        }
        .mbSheet(isPresented: $brandScreen, title: "Brand contract", detent: .full, bleed: true) { CarBrandScreen(companyID: company.id).environment(store) }
    }

    private func showroom(_ s: CarDealerSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            HStack {
                Text("Showroom and orders").mbText(.cardTitle)
                Spacer(minLength: MB.Space.s)
                Text("\(s.used) of \(s.total) spaces").mbText(.caption, color: MB.inkFaint)
            }
            if s.entries.isEmpty {
                MBEmptyState(drawing: .emptyShowroom, title: "The showroom is empty. Order cars and they arrive on the lot.", actionTitle: "Order cars", action: { ordering = true })
                    .mbCard()
                    .accessibilityIdentifier("empty-showroom")
            } else {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: MB.Space.gutter), GridItem(.flexible())], spacing: MB.Space.gutter) {
                    ForEach(s.entries) { (entry: Entry) in
                        card(entry)
                    }
                }
                Button { ordering = true } label: { Text("Order cars").frame(maxWidth: .infinity) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                    .accessibilityIdentifier("dealer-order-cars")
            }
        }
    }

    private typealias Entry = CarDealerSummary.Entry

    private func card(_ entry: Entry) -> some View {
        let tappable: Bool = entry.row.status == .inStock
        let open: (() -> Void)? = tappable ? { carSheet = CarSheetID(id: entry.id) } : nil
        return MBObjectCard(picture: .file(entry.photo), name: entry.row.title, detail: entry.detail, gauge: nil,
                            statusText: entry.statusText, statusState: entry.statusState, action: open)
            .accessibilityIdentifier("dealer-car-\(entry.id)")
    }

    private func supplierBlock(_ s: CarDealerSummary) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Supplier").mbText(.cardTitle).padding(.bottom, MB.Space.s)
            Button { brandScreen = true } label: {
                MBRow(title: s.supplier, subtitle: s.hasContract ? "Brand contract" : "Distributor", chevron: true,
                      leading: { MBIconView(.team, size: 20, color: MB.inkSoft) },
                      trailing: { Text(s.margin + " margin").mbText(.rowFigure) })
            }
            .buttonStyle(MBPressStyle())
            .accessibilityIdentifier("dealer-brand")
            MBRow(title: s.hasBuyer ? "A buyer or manager orders" : "You order by hand",
                  subtitle: s.hasBuyer ? nil : "Hire a buyer to keep the showroom stocked",
                  leading: { MBIconView(.team, size: 20, color: s.hasBuyer ? MB.inkSoft : MB.caution) })
        }
    }
}

struct CarPriceSheet: View {
    @Environment(GameStore.self) var store
    @Environment(\.popupClose) private var popupClose
    var companyID: Int
    var car: CarDealerRow
    var currency: Currency
    var step: Double
    @State private var price = 0.0
    @State private var text = ""
    @State private var loaded = false

    private var range: ClosedRange<Double> { car.cost...max(car.listPrice * 1.2, car.cost + step) }

    private func local(_ v: Double) -> String { String(Int((v / currency.rate).rounded())) }

    private func parsed(_ t: String) -> Double? {
        let digits: String = t.filter { $0.isNumber || $0 == "." }
        return Double(digits).map { $0 * currency.rate }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            Text(car.title).mbText(.cardTitle)
            VStack(spacing: 0) {
                MBRow(title: "You paid the supplier") { MBMoney(amount: car.cost, currency: currency, role: .rowFigure, kind: .cost) }
                MBRow(title: "List price") { MBMoney(amount: car.listPrice, currency: currency, role: .rowFigure, kind: .cost) }
                MBRow(title: "In the showroom", subtitle: car.weeks > 13 ? "Old stock loses value every week." : nil) {
                    Text("\(car.weeks) \(car.weeks == 1 ? "week" : "weeks")").mbText(.rowFigure)
                }
            }
            MBSlider(value: $price, range: range, step: step,
                     marks: [MBSliderMark(value: car.cost, label: "Cost"), MBSliderMark(value: car.listPrice, label: "List")], label: "Asking price")
            MBField(text: $text, suffix: "per car", isAmount: true)
            HStack {
                Text(price - car.cost >= 0 ? "Profit if it sells" : "Loss if it sells").mbText(.caption, color: MB.inkSoft)
                Spacer(minLength: MB.Space.s)
                MBRollingFigure(value: price - car.cost, currency: currency, role: .bigFigure, kind: .change)
            }
            Button { done() } label: { Text("Done").frame(maxWidth: .infinity) }
                .buttonStyle(MBPrimaryButtonStyle(size: .regular))
        }
        .onAppear {
            if !loaded {
                price = min(max(car.askingPrice, range.lowerBound), range.upperBound)
                text = local(price)
                loaded = true
            }
        }
        .onChange(of: text) { _, new in
            if let v = parsed(new), range.contains(v), abs(v - price) >= currency.rate * 0.5 { price = v }
        }
        .onChange(of: price) { _, new in
            if let v = parsed(text), abs(v - new) < currency.rate * 0.5 { return }
            text = local(new)
        }
    }

    private func done() {
        let target: Double = price
        let r = store.act { $0.carDealerSetPrice(companyID: companyID, carID: car.id, price: target) }
        switch r {
        case .applied?: store.saved("price " + currency.compact(target))
        case .refused(let why)?: MBHaptics.play(.refuse); store.show(why, tone: "warn")
        case .unchanged?, nil: break
        }
        popupClose?()
    }
}

struct CarOrderSheet: View {
    @Environment(GameStore.self) var store
    var companyID: Int
    var offers: [CarDealerOffer]
    var supplier: String
    var free: Int
    var currency: Currency
    @State private var pending: PendingAction?

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            Text("\(supplier). Paid on delivery. \(free) free \(free == 1 ? "space" : "spaces").").mbText(.caption, color: MB.inkSoft)
            VStack(spacing: 0) {
                ForEach(offers) { (o: CarDealerOffer) in
                    Button { ask(o) } label: { offerRow(o) }
                        .buttonStyle(MBPressStyle())
                        .accessibilityIdentifier("dealer-offer-\(o.id)")
                }
            }
        }
        .mbConfirm($pending)
    }

    private func offerRow(_ o: CarDealerOffer) -> some View {
        MBRow(title: o.brandName + " " + o.modelName,
              subtitle: "\(o.body.capitalized) \u{00B7} \(o.fuel) \u{00B7} in about \(Figures.counted(o.leadWeeks, "week", "weeks"))",
              leading: {
                  MBArt(.file(UsedCarPhotos.name(family: o.body, title: o.modelName)), contentMode: .fill)
                      .clipShape(RoundedRectangle(cornerRadius: MB.Radius.slot, style: .continuous))
              },
              trailing: {
                  VStack(alignment: .trailing, spacing: MB.Space.xxs) {
                      Text(currency.compact(o.cost)).mbText(.rowFigure)
                      Text("list " + currency.compact(o.listPrice)).mbText(.caption, color: MB.inkFaint)
                  }
              })
    }

    private func ask(_ o: CarDealerOffer) {
        pending = PendingAction(title: "Order \(o.modelName)?", message: "Paid on delivery; it takes one space in the showroom", button: "Order",
                                alwaysAsk: true, amount: o.cost, currency: currency, tone: .investment, icon: "cart") { order(o) }
    }

    private func order(_ o: CarDealerOffer) {
        let r = store.act { $0.carDealerOrder(companyID: companyID, brandID: o.brandID, modelID: o.modelID) }
        switch r {
        case .applied?:
            MBHaptics.play(.sealThud)
            MBSound.play(.stamp)
            store.show("Ordered. It arrives in \(o.leadWeeks) \(o.leadWeeks == 1 ? "week" : "weeks").", tone: "good")
        case .refused(let why)?:
            MBHaptics.play(.refuse)
            store.show(why, tone: "warn")
        case .unchanged?, nil:
            break
        }
    }
}
