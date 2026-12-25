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
    var openDeliveries: () -> Void
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online
    @ObservedObject var model: PlayerMarketModel
    var openHome: (HomesRoute) -> Void = { _ in }

    var body: some View {
        let summary = store.summary("mk.mine.all") { MarketMyListingsSummary.make($0) }
        let players: [MarketItem] = store.engine.map { (e: GameEngine) -> [MarketItem] in
            MarketBrowse.playerItems(model.state.listings, e, now: Date().timeIntervalSince1970)
        } ?? []
        let items: [MarketItem] = MarketMineOrder.newestFirst((summary?.items ?? []) + players, daysListed: { (i: MarketItem) -> Int in i.daysListed }, number: { (i: MarketItem) -> Int in i.rowID ?? 0 })
        let deliveries: [MarketDeliveryRow] = summary?.deliveries ?? []
        MBScroll {
            listingsCard(items)
            heldGoodsCard
            MarketHomeListings(open: openHome)
            LookMineSection()
            if !deliveries.isEmpty { deliveriesRow(deliveries) }
            Button("List something") { sellSomething() }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .accessibilityIdentifier("trade-new-listing")
        }
        .refreshable { await model.refresh(online) }
    }

    @ViewBuilder private var heldGoodsCard: some View {
        let rows: [ListedGoodsRow] = store.engine?.listedGoodsRows ?? []
        if !rows.isEmpty {
            MBCardSection(title: "Goods for other players", trailing: {
                Text("\(rows.count)").mbText(.caption, color: MB.inkSoft)
            }) {
                Text("These are put aside for buyers. Your shop does not sell or use them.").mbText(.caption, color: MB.inkSoft)
                ForEach(rows) { (row: ListedGoodsRow) in
                    MBRow(title: "\(row.quantity) \u{00D7} " + (store.engine?.marketGoodName(row.good.rawValue) ?? row.good.rawValue),
                          subtitle: store.engine?.marketCountryName(row.countryCode) ?? row.countryCode,
                          leading: { MBIconWell(icon: .truck) }) {
                        EmptyView()
                    }
                    MBConfirmButton(title: "Take back", doneTitle: "Taken back", tone: .danger, identifier: "mk-held-back-\(row.id)", awaits: true,
                                    action: { await PlayerMarketGateway.shared.takeBackListedGoods(store: store, serverID: row.id) })
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("mk-held-goods")
        }
    }

    private func deliveriesRow(_ rows: [MarketDeliveryRow]) -> some View {
        let next: Int = rows.map { (d: MarketDeliveryRow) -> Int in d.daysLeft }.min() ?? 0
        return Button {
            MBHaptics.play(.tick)
            openDeliveries()
        } label: {
            MBRow(title: MarketMineOrder.deliveriesTitle(rows.count), subtitle: MarketMineOrder.deliveriesNext(count: rows.count, when: GameDaysWords.after(max(1, next))), chevron: true,
                  leading: { MBIconWell(icon: .truck) })
                .subtitleClock(.game)
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityIdentifier("mk-deliveries")
        .padding(.vertical, -MB.Space.xs)
        .mbCard()
    }

    private func listingsCard(_ items: [MarketItem]) -> some View {
        MBCardSection(title: "Your listings", trailing: {
            Text("\(items.count)").mbText(.caption, color: MB.inkSoft)
        }) {
            if items.isEmpty {
                MBEmptyState.nothingYet(title: "You have nothing for sale. List a machine, a vehicle, a building, a plot or a whole business.")
            } else {
                MBRowStack {
                    ForEach(items) { (item: MarketItem) in
                        Button { open(item) } label: {
                            MBRow(title: item.title, subtitle: item.daysLeft > 0 ? TradeWords.listingLife(days: item.daysLeft, realDays: item.realDaysLeft, onServer: item.onServer).text : item.chip, chevron: true, isNew: MarketMineOrder.isNew(daysListed: item.daysListed),
                                  leading: {
                                      ArtImage(source: item.photo, size: CGSize(width: 56, height: 44), shape: .rounded(0.22)) {
                                          MBIconWell(icon: MarketCard.icon(item.category))
                                      }
                                  }) {
                                Text(store.unitPrice(item.amount)).mbText(.rowFigure)
                            }
                            .subtitleClock(item.daysLeft > 0 ? TradeWords.listingLife(days: item.daysLeft, realDays: item.realDaysLeft, onServer: item.onServer).mark : nil)
                            .leadingPicture()
                        }
                        .buttonStyle(MBRowButtonStyle())
                        .accessibilityValue(MarketMineOrder.isNew(daysListed: item.daysListed) ? "New" : "")
                        .mbPending(item.playerListingID.map { (id: String) -> Bool in model.sending.contains(id) } ?? false)
                        .accessibilityIdentifier("mk-mine-\(item.id)")
                    }
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("mk-my-listings")
    }
}

struct MarketDeliveriesPage: View {
    @Environment(GameStore.self) private var store

    var body: some View {
        let rows: [MarketDeliveryRow] = store.summary("mk.mine.all") { MarketMyListingsSummary.make($0) }?.deliveries ?? []
        VStack(alignment: .leading, spacing: MB.Space.l) {
            if rows.isEmpty {
                MBEmptyState.nothingYet(title: "Nothing is on the way.")
            } else {
                onTheWay(rows)
                deliveryCard(rows)
            }
        }
    }

    private func arrival(_ days: Int) -> String { GameDaysWords.after(max(1, days)) }

    private func onTheWay(_ rows: [MarketDeliveryRow]) -> some View {
        let next: Int = rows.map { (d: MarketDeliveryRow) -> Int in d.daysLeft }.min() ?? 0
        return VStack(alignment: .leading, spacing: MB.Space.xs) {
            MarketHeadline(label: "On the way to you", figure: rows.count == 1 ? "1 delivery" : "\(rows.count) deliveries")
            GameDaysLabel("Next one arrives " + GameDaysWords.after(max(1, next)))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func deliveryCard(_ rows: [MarketDeliveryRow]) -> some View {
        MBRowStack {
            ForEach(rows) { (d: MarketDeliveryRow) in
                MBRow(title: (d.quantity > 1 ? "\(d.quantity) \u{00D7} " : "") + d.title,
                      subtitle: origin(d),
                      leading: { MBIconWell(icon: .truck) }) {
                    GameDaysLabel(arrival(d.daysLeft), role: .rowFigure, color: MB.ink)
                }
            }
        }
        .padding(.vertical, -MB.Space.xs)
        .mbCard()
    }

    private func origin(_ d: MarketDeliveryRow) -> String {
        let from: String = "From " + (store.engine?.marketCountryName(d.fromCountryCode) ?? d.fromCountryCode)
        guard let rate: Double = d.exchangeRate else { return from }
        return from + ", 1 \(d.originCurrency) = \(rate.formatted(.number.precision(.significantDigits(3)))) \(d.homeCurrency)"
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

    @ViewBuilder private var listingLife: some View {
        let life = TradeWords.listingLife(days: item.daysLeft, realDays: item.realDaysLeft, onServer: item.onServer)
        if life.mark == .real {
            RealTimeLabel(life.text, identifier: "mk-life")
        } else {
            GameDaysLabel(life.text, identifier: "mk-life")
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
            MarketHero(source: item.photo, fallbackIcon: MarketCard.icon(item.category), place: item.place)
                .overlay(alignment: .topLeading) { MBPhotoTag(text: "Your listing").padding(MB.Space.m) }
            VStack(alignment: .leading, spacing: MB.Space.l) {
                VStack(alignment: .leading, spacing: MB.Space.xs) {
                    Text(row.title).marketSerif(28).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                    Text(TradeWords.listed(daysAgo: item.daysListed, real: item.realDaysLeft != nil)).mbText(.caption, color: MB.inkSoft)
                    listingLife
                }
                if let key = store.engine?.heldListingKey(forLocal: listingID) {
                    CompanyBidsView(key: key)
                } else if canReprice {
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
                MBConfirmButton(title: "Renew for " + (item.realDaysLeft != nil || item.onServer ? RealTimeWords.days(store.engine?.marketListingDays ?? 28) : GameDaysWords.count(store.engine?.marketListingDays ?? 28)), doneTitle: "Renewed", identifier: "mk-renew", awaits: true, action: { await renew() })
                MBConfirmButton(title: "Withdraw listing", doneTitle: "Withdrawn", tone: .danger, identifier: "mk-withdraw", awaits: true, action: { await withdraw() })
                if store.engine?.heldListingKey(forLocal: listingID) == nil { VStack(spacing: MB.Space.xs) {
                    MBRow(title: "Listed") { Text(count > 1 ? "\(count), each " + store.unitPrice(row.unitPrice) : "1") .mbText(.rowFigure) }
                    if row.kind == .equipmentOrVehicle { MBRow(title: "Condition") { Text(TradeWords.age(row.ageYears)).mbText(.rowFigure) } }
                    MBRow(title: "Market price") { Text(store.unitPrice(row.referencePrice)).mbText(.rowFigure) }
                    MBRow(title: "You get after the " + Figures.percent(store.engine?.marketFeeRate ?? 0, decimals: 0) + " fee") {
                        Text(store.unitPrice(each - (store.engine?.marketSaleFee(on: each) ?? 0))).mbText(.rowFigure, color: MB.gain)
                    }
                }
                .padding(.vertical, -MB.Space.xs)
                .mbCard()
                .accessibilityIdentifier("mk-prices") }
            }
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
