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
        var photo: MBArtKey
        var subtitle: String
        var value: String
        var note: String
    }

    struct Sold: Identifiable {
        var id: Int
        var title: String
        var photo: MBArtKey
        var subtitle: String
        var value: String
        var note: String
        var profit: Double
    }

    var currency: Currency
    var picture: MBArtKey
    var entries: [Entry]
    var sold: [Sold]
    var facts: [MBFigureItem]
    var used: Int
    var total: Int
    var headline: String
    var supplier: String
    var hasBuyer: Bool
    var offers: [CarDealerOffer]
    var margin: String
    var hasContract: Bool
    var priceStep: Double

    static func held(_ r: CarDealerRow) -> String {
        switch r.status {
        case .inStock: return r.weeks == 0 ? "Arrived this week" : Figures.counted(r.weeks, "week", "weeks") + " here"
        case .reserved: return "Reserved, arrives in " + Figures.counted(r.weeks, "week", "weeks")
        case .onOrder: return "On order, arrives in " + Figures.counted(r.weeks, "week", "weeks")
        }
    }

    static func lookingText(_ v: Double) -> String {
        if v >= 0.5 { return "\(Int(saturating: v.rounded())) looking" }
        return v > 0 ? "Few looking" : "Nobody looking"
    }

    static func soldWhen(weeksAgo: Int) -> String {
        weeksAgo <= 1 ? "Sold this week" : "Sold \(weeksAgo) weeks ago"
    }

    static func make(_ e: GameEngine, _ co: Company) -> CarDealerSummary {
        let cur: Currency = e.currency(for: co)
        let rows: [CarDealerRow] = e.carDealerRows(companyID: co.id)
        let sp = e.carDealerSpaces(companyID: co.id)
        let con = e.carBrandContract(companyID: co.id)
        let month: CarDealerMonth = e.carDealerMonth(companyID: co.id)
        let looking: [Int: Double] = e.carDealerLooking(companyID: co.id)
        let entries: [Entry] = rows.map { (r: CarDealerRow) -> Entry in
            let interest: String = r.status == .reserved ? "" : " \u{00B7} " + lookingText(looking[r.id] ?? 0)
            return Entry(row: r, photo: VehiclePhotos.car(family: r.body), subtitle: held(r) + interest,
                  value: cur.compact(r.status == .inStock ? r.askingPrice : r.listPrice), note: "cost " + cur.compact(r.cost))
        }
        let sold: [Sold] = month.recent.enumerated().map { (i: Int, c: CarDealerSale) -> Sold in
            Sold(id: i, title: c.title, photo: VehiclePhotos.car(family: c.body), subtitle: soldWhen(weeksAgo: e.state.week - c.week),
                 value: (c.profit >= 0 ? "+" : "-") + usedCarMoney(c.profit, cur), note: c.profit >= 0 ? "you keep" : "you lose", profit: c.profit)
        }
        let people: Int = Int(saturating: e.carDealerShoppers(companyID: co.id).rounded())
        let facts: [MBFigureItem] = [
            MBFigureItem(label: "sold this month", value: "\(month.sold)"),
            MBFigureItem(label: "people looking", value: "\(people)"),
            MBFigureItem(label: month.profit >= 0 ? "profit" : "loss", value: usedCarMoney(month.profit, cur), tint: month.profit >= 0 ? MB.ink : MB.loss),
        ]
        return CarDealerSummary(currency: cur, picture: CompanyPictures.premises(e, co), entries: entries, sold: sold, facts: facts, used: sp.used, total: sp.total,
                                headline: "\(sp.used) of \(sp.total) places full", supplier: e.carDealerSupplier(companyID: co.id),
                                hasBuyer: e.carDealerHasBuyer(companyID: co.id), offers: e.carDealerOffers(companyID: co.id),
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
        VStack(alignment: .leading, spacing: MB.Space.l) {
            showroom(s)
            supplierBlock(s)
        }
        .mbSheet(item: $carSheet, title: { _ in "Car" }, detent: .page) { (c: CarSheetID) in
            if let entry = s.entries.first(where: { $0.id == c.id && $0.row.status == .inStock }) {
                CarPriceSheet(companyID: company.id, car: entry.row, currency: s.currency, step: s.priceStep).environment(store)
            } else {
                Text("This car has been sold.").mbText(.body, color: MB.inkSoft)
            }
        }
        .navigationDestination(isPresented: $ordering) {
            MBTaskPage(title: "Order cars", subtitle: company.name) { CarOrderPage(companyID: company.id) }
                .modifier(CompanyColours(companyID: company.id))
        }
        .navigationDestination(isPresented: $brandScreen) {
            CarBrandScreen(companyID: company.id).environment(store)
                .modifier(CompanyColours(companyID: company.id))
        }
    }

    private func showroom(_ s: CarDealerSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            if s.entries.isEmpty {
                CompanyPageArt(height: 240) { MBArt(s.picture) }
            } else {
                CompanyTradeScene(tradeID: "cardealer", fallback: s.picture)
            }
            Text(s.headline).mbText(.pageTitle, color: MB.ink).accessibilityAddTraits(.isHeader)
            if s.entries.isEmpty {
                MBEmptyState(drawing: .emptyShowroom, title: "The showroom is empty. Order cars and they arrive on the lot.", actionTitle: "Order cars", action: { ordering = true })
                    .mbCard()
                    .accessibilityIdentifier("empty-showroom")
            }
            if !s.entries.isEmpty || !s.sold.isEmpty {
                LazyVStack(spacing: 0) {
                    ForEach(s.entries) { (entry: CarDealerSummary.Entry) in
                        MBHairline()
                        carRow(entry)
                    }
                    ForEach(s.sold) { (x: CarDealerSummary.Sold) in
                        MBHairline()
                        PictureRow(art: x.photo, title: x.title, subtitle: x.subtitle, value: x.value, note: x.note, tint: x.profit >= 0 ? MB.gain : MB.loss)
                    }
                }
            }
            FactBox(items: s.facts)
            HStack(spacing: MB.Space.m) {
                Button { MBHaptics.play(.tick); store.push(.dealerAddons(company.id)) } label: { Text("Sale extras").frame(maxWidth: .infinity) }
                    .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                    .accessibilityIdentifier("sales-addons")
                if !s.entries.isEmpty {
                    Button { ordering = true } label: { Text("Order cars").frame(maxWidth: .infinity) }
                        .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                        .accessibilityIdentifier("dealer-order-cars")
                }
            }
        }
    }

    @ViewBuilder private func carRow(_ entry: CarDealerSummary.Entry) -> some View {
        let row = PictureRow(art: entry.photo, title: entry.row.title, subtitle: entry.subtitle, value: entry.value, note: entry.note)
        if entry.row.status == .inStock {
            Button { carSheet = CarSheetID(id: entry.id) } label: { row }
                .buttonStyle(MBRowButtonStyle())
                .accessibilityIdentifier("dealer-car-\(entry.id)")
        } else {
            row.accessibilityIdentifier("dealer-car-\(entry.id)")
        }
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
            MBHairline()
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

struct CarOrderPage: View {
    @Environment(GameStore.self) var store
    var companyID: Int
    @State private var pending: PendingAction?

    var body: some View {
        let summary: CarDealerSummary? = store.memo("cardealer-order-\(companyID)") { (e: GameEngine) -> CarDealerSummary? in
            e.state.company(companyID).map { (co: Company) -> CarDealerSummary in CarDealerSummary.make(e, co) }
        } ?? nil
        VStack(alignment: .leading, spacing: MB.Space.m) {
            if let s = summary {
                let free: Int = max(0, s.total - s.used)
                Text("\(s.supplier). Paid on delivery. \(free) free \(free == 1 ? "space" : "spaces").").mbText(.caption, color: MB.inkSoft)
                LazyVStack(spacing: 0) {
                    ForEach(s.offers) { (o: CarDealerOffer) in
                        MBHairline()
                        Button { ask(o, s.currency) } label: { offerRow(o, s.currency) }
                            .buttonStyle(MBRowButtonStyle())
                            .accessibilityIdentifier("dealer-offer-\(o.id)")
                    }
                }
            }
        }
        .mbConfirm($pending)
    }

    private func offerRow(_ o: CarDealerOffer, _ cur: Currency) -> some View {
        PictureRow(art: VehiclePhotos.car(family: o.body), title: o.brandName + " " + o.modelName,
                   subtitle: "\(o.body.capitalized) \u{00B7} \(o.fuel) \u{00B7} in about \(Figures.counted(o.leadWeeks, "week", "weeks"))",
                   value: cur.compact(o.cost), note: "list " + cur.compact(o.listPrice))
    }

    private func ask(_ o: CarDealerOffer, _ cur: Currency) {
        pending = PendingAction(title: "Order \(o.modelName)?", message: "Paid on delivery; it takes one space in the showroom", button: "Order",
                                alwaysAsk: true, amount: o.cost, currency: cur, tone: .investment, icon: "cart") { order(o) }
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
