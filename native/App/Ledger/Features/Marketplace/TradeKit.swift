import Countries
import SwiftUI
import GameCore
import PlayerMarket
import Simulation

enum TradeSellTarget: Hashable, Identifiable {
    case good(String)
    case machine(AssetRef)
    case property(AssetRef)
    case place(AssetRef)
    case business(Int)

    var id: String {
        switch self {
        case .good(let id): return "good." + id
        case .machine(let ref): return "machine.\(ref.id)"
        case .property(let ref): return "property.\(ref.id)"
        case .place(let ref): return "place.\(ref.id)"
        case .business(let id): return "business.\(id)"
        }
    }
}

enum TradeSheet: Hashable, Identifiable {
    case sell(TradeSellTarget)
    case picker
    case country

    var id: String {
        switch self {
        case .sell(let target): return "sell." + target.id
        case .picker: return "picker"
        case .country: return "country"
        }
    }
}

enum TradeWords {
    static func arrival(days: Int) -> String {
        switch days {
        case ...0: return "Handed over at once"
        default: return "Arrives " + GameDaysWords.after(days)
        }
    }

    static func daysLeft(_ days: Int) -> String { GameDaysWords.count(days) + " left" }

    static func listingLife(days: Int, realDays: Int?, onServer: Bool) -> (mark: ClockMark, text: String) {
        if let realDays { return (.real, RealTimeWords.daysLeft(realDays)) }
        if onServer { return (.real, "Up for \(RealTimeWords.days(MarketCalendar.listingDurationDays)) from listing") }
        return (.game, daysLeft(days))
    }

    static func listed(daysAgo: Int, real: Bool) -> String {
        if daysAgo <= 0 { return "Just listed" }
        return "Listed " + (real ? RealTimeWords.days(daysAgo) : GameDaysWords.count(daysAgo)) + " ago"
    }

    static func age(_ years: Int) -> String {
        switch years {
        case ...0: return "New"
        case 1: return "1 year old"
        default: return "\(Figures.counted(years, "year", "years")) old"
        }
    }

    static func share(_ percent: Int) -> String { Figures.percentPoints(Double(percent), decimals: 0) }

    static func months(_ n: Int) -> String { n == 1 ? "1 month" : "\(n) months" }

    static func quantity(_ n: Int, unit: String) -> String { unit.isEmpty ? n.formatted() : "\(n.formatted()) \(unit)" }

    static func title(of kind: ListingKind) -> String {
        switch kind {
        case .goods: return "Goods"
        case .equipmentOrVehicle: return "Machine or vehicle"
        case .buildingForSale: return "Building for sale"
        case .buildingForRent: return "Building for rent"
        case .plot: return "Plot"
        case .plotForRent: return "Land to rent"
        case .wholeBusiness: return "Business"
        case .businessShare: return "Share of a business"
        }
    }
}

enum TradePicture {
    static func source(_ row: MarketListingRow) -> ArtSource? {
        switch row.kind {
        case .equipmentOrVehicle:
            let parts: [String] = (row.good?.rawValue ?? "").split(separator: ".", maxSplits: 2).map(String.init)
            let family: String = parts.count == 3 ? parts[2] : (parts.count == 2 ? parts[1] : row.title)
            return MarketPhoto.engineEquipment(family: family, trade: parts.count == 3 ? parts[1] : "", isVehicle: row.assets.first?.kind == .vehicle, seed: String(row.id))
        case .buildingForSale, .buildingForRent, .plot, .plotForRent:
            return premises(title: row.title, seed: String(row.id))
        case .goods:
            return MarketPhoto.source(listing: MarketListing(row))
        case .wholeBusiness, .businessShare:
            return MarketPhoto.business(seed: String(row.id))
        }
    }

    static func icon(_ kind: ListingKind) -> MBIcon {
        switch kind {
        case .equipmentOrVehicle, .goods: return .cart
        case .wholeBusiness, .businessShare: return .storefront
        default: return .building
        }
    }

    static func premises(title: String, seed: String) -> ArtSource? {
        let variant: Int = 1 + Int(ArtLibrary.stableHash(seed) % 12)
        return ArtLibrary.premisesSource(ArtLibrary.premisesKey(kind: premisesKind(title), squareMetres: nil, variant: variant))
    }

    static func premisesKind(_ title: String) -> String {
        let t: String = title.lowercased()
        let table: [(words: [String], kind: String)] = [
            (["house", "home", "flat", "apartment", "mansion"], "home"), (["hotel", "casino"], "hotel"),
            (["restaurant", "caf", "kitchen", "bakery"], "kitchen"), (["shop", "store", "retail"], "shop"),
            (["factory", "industrial", "plant"], "industrial"), (["warehouse", "storage"], "warehouse"),
            (["clinic", "surgery"], "clinic"), (["gym", "fitness"], "gym"), (["farm", "yard", "parking", "plot", "land"], "yard"),
        ]
        return table.first { (entry: (words: [String], kind: String)) -> Bool in entry.words.contains { (w: String) -> Bool in t.contains(w) } }?.kind ?? "office"
    }

    static func fairness(_ row: MarketListingRow) -> (text: String, state: MBStatusPill.State) {
        guard row.referencePrice > 0 else { return (text: "Seller's price", state: .closed) }
        let ratio: Double = row.unitPrice / row.referencePrice
        if ratio < 0.9 { return (text: "Below market price", state: .ok) }
        if ratio > 1.1 { return (text: "Above market price", state: .tight) }
        return (text: "Fair price", state: .closed)
    }
}

struct TradeFairness: View {
    var row: MarketListingRow

    var body: some View {
        let f = TradePicture.fairness(row)
        MBStatusPill(text: f.text, state: f.state)
    }
}

struct TradeFigure: View {
    var label: String
    var value: String
    var tint: Color = MB.inkBright

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label).mbText(.body, color: MB.inkSoft)
            Spacer(minLength: MB.Space.s)
            Text(value).mbText(.rowFigure, color: tint).multilineTextAlignment(.trailing)
        }
        .accessibilityElement(children: .combine)
    }
}

struct AveragePriceLine: View {
    var read: AveragePriceRead?
    var money: (Double) -> String

    var body: some View {
        if let read {
            MarketStrip(read: MarketStripRead(price: read.price, phrase: "average now",
                                              source: read.estimated ? "Estimated, there are few recent sales." : "The shared market price, moved by what players buy and sell."),
                        money: money)
        }
    }
}

struct TradeBand: View {
    var band: MarketReferenceBand
    var price: Double
    @Environment(GameStore.self) private var store

    var body: some View {
        MarketBandBar(low: band.lowestPrice, high: band.highestPrice, dayLow: band.referencePrice, dayHigh: band.referencePrice, close: min(max(price, band.lowestPrice), band.highestPrice),
                      lowText: store.unitPrice(band.lowestPrice), highText: store.unitPrice(band.highestPrice),
                      spoken: "Price \(store.unitPrice(price)). Market price \(store.unitPrice(band.referencePrice)), allowed from \(store.unitPrice(band.lowestPrice)) to \(store.unitPrice(band.highestPrice)).")
    }
}

extension GameStore {
    func unitPrice(_ v: Double) -> String { engine?.homeCurrency.unitPrice(v) ?? String(Int(saturating: v)) }

    @discardableResult
    func tradeAct(_ done: String, _ body: (inout GameEngine) -> MarketActionResult, then: (MarketActionResult) -> Void = { _ in }) -> String? {
        guard let result = act(body) else { return nil }
        return finishTrade(done, result, then: then)
    }

    func tradeActOnline(_ done: String, _ run: () async -> MarketActionResult, then: (MarketActionResult) -> Void = { _ in }) async -> String? {
        finishTrade(done, await run(), then: then)
    }

    private func finishTrade(_ done: String, _ result: MarketActionResult, then: (MarketActionResult) -> Void) -> String? {
        switch result {
        case .done:
            MBHaptics.play(.sealThud)
            show(done, tone: "good")
            then(result)
            return nil
        case .refused(let why):
            MBHaptics.play(.refuse)
            show(why, tone: "warn")
            return why
        }
    }
}

struct TradeMovesList: View {
    var moves: MarketBusinessMoves
    var forBuyer: Bool
    @Environment(GameStore.self) private var store

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text(forBuyer ? "What moves to you" : "What moves to the buyer").mbText(.overline, color: MB.inkFaint)
            group("Buildings", moves.buildings + moves.leasedPremises.map { $0 + " (lease moves too)" })
            group("Machines and vehicles", moves.machines)
            if moves.staffCount > 0 { TradeFigure(label: "Staff", value: "\(moves.staffCount)") }
            if moves.loanCount > 0 {
                Text("Loans of \(store.unitPrice(moves.loanBalance)) go with the company.").mbText(.caption, color: MB.inkSoft)
            } else {
                Text("No loans are tied to it.").mbText(.caption, color: MB.inkSoft)
            }
        }
    }

    @ViewBuilder private func group(_ title: String, _ names: [String]) -> some View {
        if !names.isEmpty {
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(title).mbText(.name)
                ForEach(names.indices, id: \.self) { (index: Int) in
                    Text(names[index]).mbText(.caption, color: MB.inkSoft)
                }
            }
        }
    }
}

