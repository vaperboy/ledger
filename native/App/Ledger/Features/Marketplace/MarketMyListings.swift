import SwiftUI
import GameCore
import Countries
import PlayerMarket
import Simulation

struct MarketMineSummary: ScreenSummary {
    var row: MarketListingRow?
    var canReprice = false

    static func make(_ e: GameEngine, listingID: Int) -> MarketMineSummary {
        guard let row = e.marketListingRow(listingID) else { return MarketMineSummary() }
        let local: Bool = e.serverListingID(forLocal: listingID) == nil
        let kinds: [ListingKind] = [.equipmentOrVehicle, .buildingForSale, .plot]
        return MarketMineSummary(row: row, canReprice: local && kinds.contains(row.kind))
    }
}

struct MarketMyListingsSummary: ScreenSummary {
    var items: [MarketItem] = []
    var deliveries: [MarketDeliveryRow] = []

    static func make(_ e: GameEngine) -> MarketMyListingsSummary {
        MarketMyListingsSummary(items: e.myMarketListings().map { (row: MarketListingRow) -> MarketItem in MarketBrowse.item(row, e) }, deliveries: e.marketDeliveries())
    }
}

enum MarketOwnWrite {
    @MainActor static func renew(_ store: GameStore, _ id: Int) async -> MarketActionResult {
        if store.engine?.serverListingID(forLocal: id) != nil || store.engine?.heldListingKey(forLocal: id) != nil { return await PlayerMarketGateway.shared.renew(store: store, listingID: id) }
        return store.act { (e: inout GameEngine) -> MarketActionResult in e.renewMarketListing(id) } ?? .refused("The game is not loaded.")
    }

    @MainActor static func withdraw(_ store: GameStore, _ id: Int) async -> MarketActionResult {
        if store.engine?.serverListingID(forLocal: id) != nil || store.engine?.heldListingKey(forLocal: id) != nil { return await PlayerMarketGateway.shared.withdraw(store: store, listingID: id) }
        return store.act { (e: inout GameEngine) -> MarketActionResult in e.withdrawMarketListing(id) } ?? .refused("The game is not loaded.")
    }
}

struct MarketMyListings: View {
    var open: (MarketItem) -> Void
    var sellSomething: () -> Void
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online
    @ObservedObject var model: PlayerMarketModel

    private let columns: [GridItem] = [GridItem(.flexible(), spacing: MB.Space.gutter), GridItem(.flexible(), spacing: MB.Space.gutter)]

    var body: some View {
        let summary = store.summary("mk.mine.all") { MarketMyListingsSummary.make($0) }
        let players: [MarketItem] = store.engine.map { (e: GameEngine) -> [MarketItem] in
            MarketBrowse.playerItems(model.state.listings, e, now: Date().timeIntervalSince1970)
        } ?? []
        let items: [MarketItem] = (summary?.items ?? []) + players
        MBScroll {
            Text(items.isEmpty ? "Your listings" : (items.count == 1 ? "1 listing" : "\(items.count) listings")).mbText(.screenTitle)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("mk-my-listings")
            Button("List something for sale") { sellSomething() }
                .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                .accessibilityIdentifier("trade-new-listing")
            if items.isEmpty {
                MBEmptyState.nothingYet(title: "You have nothing for sale. List a machine, a vehicle, a building, a plot or a whole business.")
            } else {
                LazyVGrid(columns: columns, spacing: MB.Space.gutter) {
                    ForEach(items) { (item: MarketItem) in
                        Button { open(item) } label: { MarketCard(item: item) }
                            .buttonStyle(MBPressStyle())
                            .mbPending(item.playerListingID.map { (id: String) -> Bool in model.sending.contains(id) } ?? false)
                            .accessibilityIdentifier("mk-mine-\(item.id)")
                    }
                }
            }
            if let deliveries = summary?.deliveries, !deliveries.isEmpty { deliveryPanel(deliveries) }
        }
        .refreshable { await model.refresh(online) }
    }

    private func deliveryPanel(_ rows: [MarketDeliveryRow]) -> some View {
        TradePanel(title: "On the way to you") {
            ForEach(rows) { (d: MarketDeliveryRow) in
                TradeFigure(label: "\(d.quantity > 1 ? "\(d.quantity) \u{00D7} " : "")\(d.title) from \(store.engine?.marketCountryName(d.fromCountryCode) ?? d.fromCountryCode)",
                            value: d.daysLeft <= 1 ? "Tomorrow" : "\(d.daysLeft) days")
            }
        }
    }
}

struct MarketMineListing: View {
    let item: MarketItem
    let listingID: Int
    @ObservedObject var model: PlayerMarketModel
    var onClose: () -> Void
    @Environment(GameStore.self) private var store
    @State private var price: Double?
    @State private var refusal: String?

    var body: some View {
        let id: Int = listingID
        let summary = store.summary("mk.mine.\(id)") { MarketMineSummary.make($0, listingID: id) }
        if let summary, let row = summary.row {
            content(row, summary.canReprice)
        } else {
            MBEmptyState.nothingFound(title: "This listing is gone.", actionTitle: "Back", action: onClose)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func bounds(_ row: MarketListingRow) -> ClosedRange<Double> {
        let low: Double = (row.lowestPrice * 100).rounded(.up) / 100
        let high: Double = max(low, (row.highestPrice * 100).rounded(.down) / 100)
        return low...high
    }

    private func standing(_ row: MarketListingRow, _ each: Double) -> (text: String, good: Bool) {
        guard row.referencePrice > 0 else { return ("Seller's price", true) }
        let ratio: Double = each / row.referencePrice
        if ratio > 1.1 { return ("Above the market price. Market range " + store.unitPrice(row.lowestPrice) + " to " + store.unitPrice(row.highestPrice), false) }
        if ratio < 0.9 { return ("Below the market price. Market range " + store.unitPrice(row.lowestPrice) + " to " + store.unitPrice(row.highestPrice), true) }
        return ("Fair: market range " + store.unitPrice(row.lowestPrice) + " to " + store.unitPrice(row.highestPrice), true)
    }

    private func content(_ row: MarketListingRow, _ canReprice: Bool) -> some View {
        let range: ClosedRange<Double> = bounds(row)
        let each: Double = min(max(price ?? row.unitPrice, range.lowerBound), range.upperBound)
        let step: Double = max(0.01, (row.referencePrice * 0.01).rounded())
        let state = standing(row, each)
        let count: Int = max(1, item.groupIDs.count)
        return MBScroll {
            BrandHero(source: item.photo, fallbackIcon: MarketCard.icon(item.category))
                .overlay(alignment: .topLeading) { MarketYourListingTag().padding(MB.Space.m) }
            VStack(alignment: .leading, spacing: MB.Space.l) {
                VStack(alignment: .leading, spacing: MB.Space.xs) {
                    Text(row.title).mbText(.screenTitle).lineLimit(3).fixedSize(horizontal: false, vertical: true)
                    Text("Listed \(item.daysListed == 0 ? "today" : "\(item.daysListed) days ago") \u{00B7} " + TradeWords.daysLeft(row.daysLeft)).mbText(.caption, color: MB.inkSoft)
                }
                if canReprice {
                    HStack(spacing: MB.Space.m) {
                        MBRoundButton(icon: .minus, label: "Lower price", size: 48) { price = min(max(each - step, range.lowerBound), range.upperBound) }
                            .accessibilityIdentifier("mk-price-down")
                        Text(store.unitPrice(each)).mbText(.displayFigure, color: MB.inkBright).frame(maxWidth: .infinity).minimumScaleFactor(0.6)
                        MBRoundButton(icon: .plus, label: "Raise price", size: 48) { price = min(max(each + step, range.lowerBound), range.upperBound) }
                            .accessibilityIdentifier("mk-price-up")
                    }
                    Text(state.text).mbText(.caption, color: state.good ? MB.gain : MB.caution).multilineTextAlignment(.center).frame(maxWidth: .infinity)
                    Button("Save price") { savePrice(each) }
                        .buttonStyle(MBPrimaryButtonStyle(size: .large))
                        .disabled(abs(each - row.unitPrice) < 0.005)
                        .accessibilityIdentifier("mk-save-price")
                } else {
                    Text(store.unitPrice(row.unitPrice)).mbText(.displayFigure, color: MB.inkBright)
                    Text("To change the price, withdraw this listing and list it again.").mbText(.caption, color: MB.inkSoft)
                }
                if let refusal { Text(refusal).mbText(.caption, color: MB.caution).accessibilityIdentifier("mk-refusal") }
                MBConfirmButton(title: "Renew for \(store.engine?.marketListingDays ?? 28) days", doneTitle: "Renewed", identifier: "mk-renew", awaits: true, action: { await renew() })
                MBConfirmButton(title: "Withdraw listing", doneTitle: "Withdrawn", tone: .danger, identifier: "mk-withdraw", awaits: true, action: { await withdraw() })
                VStack(spacing: MB.Space.xs) {
                    MBRow(title: "Listed") { Text(count > 1 ? "\(count), each " + store.unitPrice(row.unitPrice) : "1") .mbText(.rowFigure) }
                    if row.kind == .equipmentOrVehicle { MBRow(title: "Condition") { Text(TradeWords.age(row.ageYears)).mbText(.rowFigure) } }
                    MBRow(title: "Market price") { Text(store.unitPrice(row.referencePrice)).mbText(.rowFigure) }
                    MBRow(title: "You get after the " + Figures.percent(store.engine?.marketFeeRate ?? 0, decimals: 0) + " fee") {
                        Text(store.unitPrice(each - (store.engine?.marketSaleFee(on: each) ?? 0))).mbText(.rowFigure, color: MB.gain)
                    }
                }
                .padding(.vertical, MB.Space.s)
                .mbCard()
                .accessibilityIdentifier("mk-prices")
            }
            .padding(.horizontal, MB.Space.page)
        }
        .accessibilityIdentifier("mk-mine")
    }

    private func savePrice(_ value: Double) {
        let ids: [Int] = item.groupIDs.isEmpty ? [listingID] : item.groupIDs
        refusal = store.tradeAct("Price saved.", { (e: inout GameEngine) -> MarketActionResult in
            for id in ids {
                let result: MarketActionResult = e.repriceMarketListing(id, unitPrice: value)
                if result.isRefused { return result }
            }
            return .done(listingID: ids.first)
        }, then: { (_: MarketActionResult) in price = nil })
    }

    @MainActor private func renew() async -> Bool {
        let ids: [Int] = item.groupIDs.isEmpty ? [listingID] : item.groupIDs
        for id in ids {
            let result: MarketActionResult = await MarketOwnWrite.renew(store, id)
            if case .refused(let why) = result {
                MBHaptics.play(.refuse)
                refusal = why
                return false
            }
        }
        MBHaptics.play(.sealThud)
        store.show("Renewed.", tone: "good")
        return true
    }

    @MainActor private func withdraw() async -> Bool {
        let ids: [Int] = item.groupIDs.isEmpty ? [listingID] : item.groupIDs
        for id in ids {
            let result: MarketActionResult = await MarketOwnWrite.withdraw(store, id)
            if case .refused(let why) = result {
                MBHaptics.play(.refuse)
                refusal = why
                return false
            }
        }
        MBHaptics.play(.sealThud)
        store.show("Withdrawn.", tone: "good")
        onClose()
        return true
    }
}
