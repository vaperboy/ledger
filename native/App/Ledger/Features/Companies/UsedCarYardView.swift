import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

enum UsedCarPhotos {
    static func name(family: String, title: String) -> String {
        let direct: String = TechPhotos.vehicle(model: family)
        if !direct.isEmpty { return direct }
        let f: String = (family + " " + title).lowercased()
        func has(_ words: [String]) -> Bool { words.contains { (w: String) -> Bool in f.contains(w) } }
        if has(["pickup"]) { return "techpro-pickup" }
        if has(["van", "truck", "bus", "trailer", "tractor", "ambulance"]) { return "techpro-van" }
        if has(["lux", "premium", "limousine", "coupe", "sport"]) { return "techpro-premium" }
        return "techpro-car"
    }
}

struct UsedCarPhoto: View {
    var family: String
    var title: String
    var size: CGFloat = 42
    var square = false

    var body: some View {
        let name: String = UsedCarPhotos.name(family: family, title: title)
        return slot(name).frame(width: size, height: size).accessibilityHidden(true)
    }

    @ViewBuilder private func slot(_ name: String) -> some View {
        #if canImport(UIKit)
        ArtLoaded(source: ArtAsset.source(name), size: CGSize(width: size, height: size)) { phase in
            switch phase {
            case .image(let img):
                if square {
                    let box = RoundedRectangle(cornerRadius: max(6, size * 0.22), style: .continuous)
                    img.resizable().scaledToFill().frame(width: size, height: size).clipped().clipShape(box).overlay(box.strokeBorder(Theme.borderStrong, lineWidth: 1))
                } else {
                    img.resizable().scaledToFill().frame(width: size, height: size).clipped().clipShape(Circle()).overlay(Circle().strokeBorder(Theme.borderStrong, lineWidth: 1))
                }
            case .loading:
                ArtPlaceholder(shape: square ? .rounded(0.22) : .round).frame(width: size, height: size)
            case .missing:
                IconCircle(glyph: Glyph.vehicle, size: size, tint: Theme.gold)
            }
        }
        #else
        IconCircle(glyph: Glyph.vehicle, size: size, tint: Theme.gold)
        #endif
    }
}

func usedCarMoney(_ v: Double, _ cur: Currency) -> String {
    let a: Double = abs(v)
    return a / cur.rate >= 100 ? cur.tidyShort(a) : itemAmount(a, cur)
}

func usedCarProfitReading(_ q: UsedCarQuote, _ cur: Currency) -> (text: String, tint: Color) {
    if abs(q.profit) / cur.rate < 0.005 { return ("Break-even", MB.inkSoft) }
    return (q.verdict + " " + usedCarMoney(q.profit, cur), q.isProfit ? MB.gain : MB.loss)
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
        var family: String
        var askingText: String
        var profitText: String
        var profitTint: Color
        var statusText: String
        var statusState: MBStatusPill.State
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
        var note: String
        var reading: String
        var tint: Color
    }

    var cars: [Car]
    var stockText: String
    var spaces: Int
    var used: Int
    var free: Int
    var autoRepair: Bool
    var buyers: [Buyer]
    var sales: [Sale]

    var fill: Double { spaces > 0 ? Double(used) / Double(spaces) : 0 }

    static func make(engine e: GameEngine, company: Company) -> UsedCarYardSummary {
        let cur: Currency = e.currency(for: company)
        let stock: [UsedCarStockItem] = e.usedCarStock(companyID: company.id)
        let lot: UsedCarLot? = e.usedCarLot(companyID: company.id)
        let value: Double = stock.reduce(0) { (a: Double, c: UsedCarStockItem) -> Double in a + c.purchasePrice + c.repairs }
        let noun: String = stock.count == 1 ? "car" : "cars"
        let cars: [Car] = stock.map { (c: UsedCarStockItem) -> Car in
            let q: UsedCarQuote? = e.usedCarQuote(companyID: company.id, carID: c.id, price: c.askingPrice)
            var reading: (text: String, tint: Color) = ("", MB.inkSoft)
            if let q { reading = q.repairsKnown ? usedCarProfitReading(q, cur) : ("Not inspected", MB.inkFaint) }
            var state: MBStatusPill.State = .ok
            var text: String = usedCarStatusText(c)
            switch c.status {
            case "repair": state = .tight
            case "quoted", "new": state = .live
            default: break
            }
            if c.stuck { state = .bad; text = "Stuck" } else if c.reserved { state = .live; text = "Reserved" }
            return Car(id: c.id, title: c.title, family: c.family, askingText: cur.tidyShort(c.askingPrice), profitText: reading.text,
                       profitTint: reading.tint, statusText: text, statusState: state, atGarage: c.status == "repair")
        }
        let buyers: [Buyer] = e.usedCarBuyers(companyID: company.id).map { (r: UsedCarBuyerRecord) -> Buyer in
            Buyer(id: r.id, title: r.name + " (" + roleWord(r.role) + ")", subtitle: track(r), rating: Words.level(r.rating, scale: .quality))
        }
        let sold: [UsedCarSale] = Array(e.usedCarSales(companyID: company.id).suffix(6).reversed())
        let sales: [Sale] = sold.enumerated().map { (i: Int, s: UsedCarSale) -> Sale in
            let r: (text: String, tint: Color) = saleReading(s, cur)
            return Sale(id: i, title: s.title, note: saleNote(s), reading: r.text, tint: r.tint)
        }
        return UsedCarYardSummary(cars: cars, stockText: "\(stock.count) \(noun), \(cur.tidyShort(value)) in stock", spaces: lot?.spaces ?? 0,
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
        let pct: String = String(format: "%.1f", abs(r.averageDiscount * 100))
        let how: String = r.averageDiscount >= 0 ? "under" : "over"
        return "\(r.deals) \(r.deals == 1 ? "deal" : "deals"), \(pct) percent \(how) fair value on average"
    }

    private static func saleReading(_ s: UsedCarSale, _ cur: Currency) -> (text: String, tint: Color) {
        if abs(s.profit) / cur.rate < 0.005 { return ("Break-even", MB.inkSoft) }
        let word: String = s.profit >= 0 ? "Profit " : "Loss "
        return (word + usedCarMoney(s.profit, cur), s.profit >= 0 ? MB.gain : MB.loss)
    }

    private static func saleNote(_ s: UsedCarSale) -> String {
        switch s.forced {
        case "": return "Sold"
        case "wholesaler": return "Sold to a wholesaler"
        default: return "Forced sale"
        }
    }
}

struct UsedCarYardSection: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var company: Company
    @State private var openCar: UsedCarPick?
    @State private var showHire = false

    var body: some View {
        let summary: UsedCarYardSummary = store.memo("usedcar-yard-\(company.id)") { (e: GameEngine) -> UsedCarYardSummary in
            UsedCarYardSummary.make(engine: e, company: company)
        } ?? UsedCarYardSummary.make(engine: engine, company: company)
        return VStack(alignment: .leading, spacing: MB.Space.l) {
            lotCard(summary)
            carsBlock(summary)
            buyersBlock(summary)
            salesBlock(summary)
        }
        .navigationDestination(item: $openCar) { (p: UsedCarPick) in UsedCarPageView(companyID: company.id, carID: p.id) }
        .navigationDestination(isPresented: $showHire) { HireWorkersView(companyID: company.id, startRole: "buyer") }
    }

    private func lotCard(_ s: UsedCarYardSummary) -> some View {
        let binding: Binding<Bool> = Binding<Bool>(get: { s.autoRepair }, set: { (v: Bool) in
            let r: SettingResult? = store.act { (e: inout GameEngine) -> SettingResult in e.setUsedCarAutoRepair(companyID: company.id, on: v) }
            store.settle(r, v ? "Repairs go to the garage at once." : "You decide car by car.")
        })
        let note: String = s.spaces == 0 ? "No space for cars here" : (s.free == 0 ? "Full: sell one before buying" : "\(s.free) free \(s.free == 1 ? "space" : "spaces")")
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            HStack(spacing: MB.Space.l) {
                MBRingGauge(value: s.fill, label: "Cars on the lot", tone: s.free == 0 ? .loss : .brass, size: .s64, centreText: "\(s.used)/\(s.spaces)")
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text("Cars on the lot").mbText(.cardTitle, color: MB.ink)
                    Text(note).mbText(.caption, color: s.free == 0 ? MB.loss : MB.inkSoft)
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: MB.Space.m) {
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text("Send every repair to the garage at once").mbText(.name, color: MB.ink)
                    Text("Off: you decide car by car.").mbText(.caption, color: MB.inkSoft)
                }
                Spacer(minLength: MB.Space.s)
                MBSwitch(isOn: binding, label: "Send every repair to the garage at once")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }

    @ViewBuilder private func carsBlock(_ s: UsedCarYardSummary) -> some View {
        header("Cars", trailing: s.stockText)
        if s.cars.isEmpty {
            MBEmptyState(drawing: .nothingYet, title: "The yard is empty", actionTitle: "Buy cars in Marketplace", action: { store.openApp(.marketplace) })
                .frame(maxWidth: .infinity)
        } else {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: MB.Space.gutter), GridItem(.flexible(), spacing: MB.Space.gutter)], spacing: MB.Space.gutter) {
                ForEach(s.cars) { (c: UsedCarYardSummary.Car) in carCard(c) }
            }
        }
    }

    private func carCard(_ c: UsedCarYardSummary.Car) -> some View {
        MBObjectCard(picture: .file(UsedCarPhotos.name(family: c.family, title: c.title)), icon: .truck, name: c.title, detail: c.askingText,
                     extra: c.profitText.isEmpty ? nil : (c.profitText, c.profitTint), status: (c.statusText, c.statusState)) {
            openCar = UsedCarPick(id: c.id)
        }
        .opacity(c.atGarage ? 0.5 : 1)
        .accessibilityIdentifier("dealer-car-\(c.id)")
    }

    @ViewBuilder private func buyersBlock(_ s: UsedCarYardSummary) -> some View {
        header("Buyers", trailing: "")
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

    @ViewBuilder private func salesBlock(_ s: UsedCarYardSummary) -> some View {
        if !s.sales.isEmpty {
            header("Last sold", trailing: "")
            VStack(alignment: .leading, spacing: 0) {
                ForEach(s.sales) { (x: UsedCarYardSummary.Sale) in
                    MBRow(title: x.title, subtitle: x.note, leading: {
                        MBIconView(.tag, size: 20, color: MB.brass)
                    }, trailing: {
                        Text(x.reading).mbText(.rowFigure, color: x.tint)
                    })
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
        }
    }

    private func header(_ title: String, trailing: String) -> some View {
        HStack {
            Text(title).mbText(.overline, color: MB.inkSoft)
            Spacer(minLength: MB.Space.s)
            if !trailing.isEmpty { Text(trailing).mbText(.caption, color: MB.inkFaint) }
        }
    }
}
