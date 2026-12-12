import SwiftUI
import GameCore
import PlayerMarket
import Simulation

enum TradeTab: String, CaseIterable, Hashable {
    case goods = "Goods"
    case machines = "Machines & vehicles"
    case buildings = "Buildings"
    case plots = "Plots"
    case businesses = "Businesses"
    case mine = "My listings"

    var slug: String {
        switch self {
        case .goods: return "goods"
        case .machines: return "machines"
        case .buildings: return "buildings"
        case .plots: return "plots"
        case .businesses: return "businesses"
        case .mine: return "mine"
        }
    }
}

enum TradeBuildingMode: String, CaseIterable, Hashable {
    case sale = "For sale"
    case rent = "For rent"

    var kind: ListingKind { self == .sale ? .buildingForSale : .buildingForRent }
}

enum TradeSellTarget: Hashable, Identifiable {
    case good(String)
    case machine(AssetRef)
    case property(AssetRef, rent: Bool)
    case business(Int)

    var id: String {
        switch self {
        case .good(let id): return "good." + id
        case .machine(let ref): return "machine.\(ref.id)"
        case .property(let ref, let rent): return "property.\(ref.id).\(rent)"
        case .business(let id): return "business.\(id)"
        }
    }
}

enum TradeSheet: Hashable, Identifiable {
    case buy(Int)
    case sell(TradeSellTarget)
    case picker
    case country

    var id: String {
        switch self {
        case .buy(let id): return "buy.\(id)"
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
        case 1: return "Arrives tomorrow"
        default: return "Arrives in \(days) days"
        }
    }

    static func daysLeft(_ days: Int) -> String {
        days == 1 ? "1 day left" : "\(days) days left"
    }

    static func age(_ years: Int) -> String {
        switch years {
        case ...0: return "New"
        case 1: return "1 year old"
        default: return "\(years) years old"
        }
    }

    static func months(_ n: Int) -> String { n == 1 ? "1 month" : "\(n) months" }

    static func quantity(_ n: Int, unit: String) -> String { unit.isEmpty ? n.formatted() : "\(n.formatted()) \(unit)" }

    static func title(of kind: ListingKind) -> String {
        switch kind {
        case .goods: return "Goods"
        case .equipmentOrVehicle: return "Machine or vehicle"
        case .buildingForSale: return "Building for sale"
        case .buildingForRent: return "Building for rent"
        case .plot: return "Plot"
        case .wholeBusiness: return "Business"
        }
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

struct TradePanel<Content: View>: View {
    var title: String
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text(title).mbText(.overline, color: MB.inkFaint).padding(.horizontal, MB.Space.xxs)
            VStack(alignment: .leading, spacing: MB.Space.s) { content() }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(MB.Space.l)
                .mbGlassPanel(radius: MB.Radius.card)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct TradeBand: View {
    var band: MarketReferenceBand
    var price: Double
    @Environment(GameStore.self) private var store

    var body: some View {
        MarketBandBar(low: band.lowestPrice, high: band.highestPrice, dayLow: band.referencePrice, dayHigh: band.referencePrice, close: min(max(price, band.lowestPrice), band.highestPrice),
                      lowText: store.priced(band.lowestPrice), highText: store.priced(band.highestPrice),
                      spoken: "Price \(store.priced(price)). Market price \(store.priced(band.referencePrice)), allowed from \(store.priced(band.lowestPrice)) to \(store.priced(band.highestPrice)).")
    }
}

extension GameStore {
    func priced(_ v: Double) -> String { engine?.homeCurrency.priced(v) ?? String(Int(saturating: v)) }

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
