import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

func usedCarMoney(_ v: Double, _ cur: Currency) -> String {
    abs(v) / cur.rate >= 100 ? cur.compact(v) : itemAmount(v, cur)
}

func usedCarProfitReading(_ q: UsedCarQuote, _ cur: Currency) -> String {
    if abs(q.profit) / cur.rate < 0.005 { return "Break-even" }
    return q.verdict + " " + usedCarMoney(abs(q.profit), cur)
}

func usedCarStatusText(_ c: UsedCarStockItem) -> String {
    switch c.status {
    case "repair": return c.repairWeeksLeft > 0 ? "In repair, back in \(c.repairWeeksLeft) \(c.repairWeeksLeft == 1 ? "week" : "weeks")" : "In repair"
    case "quoted": return "Quoted"
    case "new": return "Just arrived"
    default: return "Ready"
    }
}

struct UsedCarPick: Identifiable, Hashable { var id: Int }

struct UsedCarYardSummary {
    struct Car: Identifiable {
        var id: Int
        var title: String
        var photo: MBArtKey
        var askingText: String
        var boughtText: String
        var subtitle: String
        var atGarage: Bool
    }

    struct Buyer: Identifiable {
        var id: String
        var title: String
        var subtitle: String
        var rating: String
    }

    struct Sale: Identifiable {
        var id: Int
        var title: String
        var photo: MBArtKey
        var note: String
        var reading: String
        var tint: Color
    }

    var picture: MBArtKey
    var cars: [Car]
    var facts: [MBFigureItem]
    var stockText: String
    var spaces: Int
    var used: Int
    var free: Int
    var autoRepair: Bool
    var buyers: [Buyer]
    var sales: [Sale]

    var lot: [Car] { cars.filter { (c: Car) -> Bool in !c.atGarage } }
    var garage: [Car] { cars.filter { (c: Car) -> Bool in c.atGarage } }

    var spaceNote: String {
        spaces == 0 ? "No space for cars here" : (free == 0 ? "Full: sell one before buying" : "\(used) of \(spaces) places full")
    }

    static func waitText(_ weeks: Double) -> String {
        if weeks > 52 { return "Over a year" }
        return Figures.counted(max(1, Int(saturating: weeks.rounded())), "week", "weeks")
    }

    static func make(engine e: GameEngine, company: Company) -> UsedCarYardSummary {
        let cur: Currency = e.currency(for: company)
        let stock: [UsedCarStockItem] = e.usedCarStock(companyID: company.id)
        let lot: UsedCarLot? = e.usedCarLot(companyID: company.id)
        let value: Double = stock.reduce(0) { (a: Double, c: UsedCarStockItem) -> Double in a + c.purchasePrice + c.repairs }
        let noun: String = stock.count == 1 ? "car" : "cars"
        var repairsNow: Double = 0
        var expected: Double = 0
        var waits: [Double] = []
        let cars: [Car] = stock.map { (c: UsedCarStockItem) -> Car in
            let q: UsedCarQuote? = e.usedCarQuote(companyID: company.id, carID: c.id, price: c.askingPrice)
            var reading: String = ""
            if let q { reading = q.repairsKnown ? usedCarProfitReading(q, cur) : "Not inspected" }
            var text: String = usedCarStatusText(c)
            if c.stuck { text = "Stuck" } else if c.reserved { text = "Reserved" }
            let atGarage: Bool = c.status == "repair"
            if atGarage { repairsNow += c.repairQuote }
            if let q, q.repairsKnown { expected += q.profit }
            if let q, !atGarage { waits.append(q.expectedWeeks) }
            if let q, !c.reserved { text += " \u{00B7} " + CarDealerSummary.lookingText(q.looking) }
            return Car(id: c.id, title: c.title, photo: VehiclePhotos.car(family: c.family), askingText: cur.compact(c.askingPrice),
                       boughtText: "bought " + cur.compact(c.purchasePrice), subtitle: reading.isEmpty ? text : text + " \u{00B7} " + reading, atGarage: atGarage)
        }
        let wait: String = waits.isEmpty ? "-" : waitText(waits.reduce(0, +) / Double(waits.count))
        let facts: [MBFigureItem] = [
            MBFigureItem(label: "repairs now", value: usedCarMoney(repairsNow, cur)),
            MBFigureItem(label: "expected", value: (expected >= 0 ? "+" : "-") + usedCarMoney(abs(expected), cur), tint: expected >= 0 ? MB.ink : MB.loss),
            MBFigureItem(label: "until sold", value: wait),
        ]
        let buyers: [Buyer] = e.usedCarBuyers(companyID: company.id).map { (r: UsedCarBuyerRecord) -> Buyer in
            Buyer(id: r.id, title: r.name + " (" + roleWord(r.role) + ")", subtitle: track(r), rating: Words.level(r.rating, scale: .quality))
        }
        let sold: [UsedCarSale] = Array(e.usedCarSales(companyID: company.id).suffix(6).reversed())
        let sales: [Sale] = sold.enumerated().map { (i: Int, s: UsedCarSale) -> Sale in
            let r: (text: String, tint: Color) = saleReading(s, cur)
            return Sale(id: i, title: s.title, photo: VehiclePhotos.car(family: s.family), note: saleNote(s), reading: r.text, tint: r.tint)
        }
        return UsedCarYardSummary(picture: CompanyPictures.premises(e, company), cars: cars, facts: facts, stockText: "\(stock.count) \(noun), \(cur.compact(value)) in stock", spaces: lot?.spaces ?? 0,
                                  used: lot?.used ?? 0, free: lot?.free ?? 0, autoRepair: e.usedCarAutoRepair(companyID: company.id),
                                  buyers: buyers, sales: sales)
    }

    private static func roleWord(_ role: String) -> String {
        switch role {
        case "buyer": return "buyer"
        case "manager": return "manager"
        default: return "you"
        }
    }

    private static func track(_ r: UsedCarBuyerRecord) -> String {
        if r.deals == 0 { return "No deals yet" }
        let pct: String = Figures.percent(abs(r.averageDiscount), decimals: 1)
        let how: String = r.averageDiscount >= 0 ? "under" : "over"
        return "\(r.deals) \(r.deals == 1 ? "deal" : "deals"), \(pct) \(how) fair value on average"
    }

    private static func saleReading(_ s: UsedCarSale, _ cur: Currency) -> (text: String, tint: Color) {
        if abs(s.profit) / cur.rate < 0.005 { return ("Break-even", MB.inkSoft) }
        let word: String = s.profit >= 0 ? "Profit " : "Loss "
        return (word + usedCarMoney(abs(s.profit), cur), s.profit >= 0 ? MB.gain : MB.loss)
    }

    private static func saleNote(_ s: UsedCarSale) -> String {
        switch s.forced {
        case "": return "Sold"
        case "wholesaler": return "Sold to a wholesaler"
        default: return "Forced sale"
        }
    }
}

enum UsedCarYardTab: String, CaseIterable, Hashable {
    case lot = "On the lot"
    case garage = "In the garage"
    case sold = "Sold"
}

struct UsedCarYardSection: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var company: Company
    @State private var openCar: UsedCarPick?
    @State private var showHire = false
    @State private var showBuyers = false
    @State private var tab: UsedCarYardTab = .lot

    var body: some View {
        let summary: UsedCarYardSummary = store.memo("usedcar-yard-\(company.id)") { (e: GameEngine) -> UsedCarYardSummary in
            UsedCarYardSummary.make(engine: e, company: company)
        } ?? UsedCarYardSummary.make(engine: engine, company: company)
        return VStack(alignment: .leading, spacing: MB.Space.l) {
            TradeHead(height: 240) { CompanyTradeScene(tradeID: "carrepair", fallback: summary.picture) }
            MBSegmented(selection: $tab, items: UsedCarYardTab.allCases, title: { (t: UsedCarYardTab) -> String in t.rawValue }, style: .tabs, label: "Used cars")
            carsBlock(summary)
            buyersRow(summary)
            FactBox(items: summary.facts)
            Button { store.openApp(.marketplace) } label: { Text("Find cars").frame(maxWidth: .infinity) }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .accessibilityIdentifier("dealer-find-cars")
        }
        .navigationDestination(isPresented: $showBuyers) {
            MBTaskPage(title: "Buyers", subtitle: company.name) { buyersBlock(summary) }
                .navigationDestination(isPresented: $showHire) { HireWorkersView(companyID: company.id, startRole: "buyer") }
                .modifier(CompanyColours(companyID: company.id))
        }
        .navigationDestination(item: $openCar) { (p: UsedCarPick) in UsedCarPageView(companyID: company.id, carID: p.id).modifier(CompanyColours(companyID: company.id)) }
    }

    private func autoRow(_ s: UsedCarYardSummary) -> some View {
        let binding: Binding<Bool> = Binding<Bool>(get: { s.autoRepair }, set: { (v: Bool) in
            let r: SettingResult? = store.act { (e: inout GameEngine) -> SettingResult in e.setUsedCarAutoRepair(companyID: company.id, on: v) }
            store.settle(r, v ? "Repairs go to the garage at once." : "You decide car by car.")
        })
        return MBRow(title: "Send every car to the garage", subtitle: s.autoRepair ? "On: every repair goes at once" : "Off: you decide each time",
                     leading: { MBIconView(.wrench, size: MB.Icon.l, color: MB.inkSoft) },
                     trailing: { MBSwitch(isOn: binding, label: "Send every car to the garage") })
    }

    @ViewBuilder private func carsBlock(_ s: UsedCarYardSummary) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                switch tab {
                case .lot:
                    if s.cars.isEmpty {
                        Text("The yard is empty. Buy cars in Marketplace to sell them here.").mbText(.body, color: MB.inkSoft)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.vertical, MB.Space.m)
                            .accessibilityIdentifier("empty-yard")
                    } else {
                        carRows(s.lot, empty: "Every car is at the garage.")
                    }
                case .garage: carRows(s.garage, empty: "No car in the garage.")
                case .sold: soldRows(s.sales)
                }
            }
            .mbSectionSlide(tab, in: UsedCarYardTab.allCases, spacing: 0)
            if tab != .sold {
                MBHairline()
                autoRow(s)
            }
        }
    }

    @ViewBuilder private func carRows(_ cars: [UsedCarYardSummary.Car], empty: String) -> some View {
        if cars.isEmpty {
            Text(empty).mbText(.body, color: MB.inkSoft).padding(.vertical, MB.Space.m)
        } else {
            LazyVStack(spacing: 0) {
                ForEach(cars) { (c: UsedCarYardSummary.Car) in
                    MBHairline()
                    Button { openCar = UsedCarPick(id: c.id) } label: {
                        PictureRow(art: c.photo, title: c.title, subtitle: c.subtitle, value: c.askingText, note: c.boughtText)
                    }
                    .buttonStyle(MBRowButtonStyle())
                    .accessibilityIdentifier("dealer-car-\(c.id)")
                }
            }
        }
    }

    @ViewBuilder private func soldRows(_ sales: [UsedCarYardSummary.Sale]) -> some View {
        if sales.isEmpty {
            Text("Nothing sold yet.").mbText(.body, color: MB.inkSoft).padding(.vertical, MB.Space.m)
        } else {
            LazyVStack(spacing: 0) {
                ForEach(sales) { (x: UsedCarYardSummary.Sale) in
                    MBHairline()
                    PictureRow(art: x.photo, title: x.title, subtitle: x.note, value: x.reading, tint: x.tint)
                }
            }
        }
    }

    private func buyersRow(_ s: UsedCarYardSummary) -> some View {
        VStack(spacing: 0) {
            MBHairline()
            Button { showBuyers = true } label: {
                MBRow(title: "Buyers", subtitle: s.spaceNote + " \u{00B7} " + s.stockText, chevron: true,
                      leading: { MBIconView(.person, size: 20, color: MB.inkSoft) },
                      trailing: { Text(s.buyers.isEmpty ? "You buy" : "\(s.buyers.count)").mbText(.rowFigure, color: s.free == 0 && s.spaces > 0 ? MB.loss : MB.ink) })
            }
            .buttonStyle(MBPressStyle())
            .accessibilityIdentifier("dealer-buyers")
        }
    }

    private func buyersBlock(_ s: UsedCarYardSummary) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if s.buyers.isEmpty {
                Button { store.openApp(.marketplace) } label: {
                    MBRow(title: "You buy by hand", subtitle: "Open Marketplace to find cars.", chevron: true, leading: {
                        MBIconView(.cart, size: 20, color: MB.brass)
                    })
                }
                .buttonStyle(MBRowButtonStyle())
            }
            ForEach(s.buyers) { (b: UsedCarYardSummary.Buyer) in
                MBRow(title: b.title, subtitle: b.subtitle, leading: {
                    MBIconView(.person, size: 20, color: MB.brass)
                }, trailing: {
                    Text(b.rating).mbText(.caption, color: MB.inkSoft)
                })
            }
            if company.status == .open {
                Button("Hire a buyer") { showHire = true }
                    .buttonStyle(MBSecondaryButtonStyle(size: .small))
                    .padding(.top, MB.Space.s)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }
}
