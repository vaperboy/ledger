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
            MarketPageTitle(title: MarketMineOrder.headline(items.count), line: items.first { (i: MarketItem) -> Bool in i.daysListed == 0 }.map { (i: MarketItem) -> String in i.title + " was listed just now." } ?? "")
            listingsList(items, deliveries: deliveries)
            heldGoodsCard
            MarketHomeListings(open: openHome)
            LookMineSection()
        }
        .refreshable { await model.refresh(online) }
        .marketBottom {
            Button("List something") { sellSomething() }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .accessibilityIdentifier("trade-new-listing")
        }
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
            MBRow(title: "On the way to you", subtitle: MarketMineOrder.deliveriesNext(count: rows.count, when: GameDaysWords.after(max(1, next))), chevron: true,
                  leading: { MBIconWell(icon: .truck) }) {
                Text(rows.count.whole).mbText(.rowFigure)
            }
            .subtitleClock(.game)
            .leadingPicture()
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityLabel(MarketMineOrder.deliveriesTitle(rows.count))
        .accessibilityIdentifier("mk-deliveries")
    }

    private func listingsList(_ items: [MarketItem], deliveries: [MarketDeliveryRow]) -> some View {
        MBRowStack(inset: 56 + MB.Space.m) {
            ForEach(items) { (item: MarketItem) in listingRow(item) }
            if !deliveries.isEmpty { deliveriesRow(deliveries) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("mk-my-listings")
    }

    private func listingRow(_ item: MarketItem) -> some View {
        let life = item.daysLeft > 0 ? TradeWords.listingLife(days: item.daysLeft, realDays: item.realDaysLeft, onServer: item.onServer) : nil
        let posted: Double? = item.playerListingID.flatMap { (id: String) -> Double? in model.state.listings.first { (l: PlayerListing) -> Bool in l.id == id }?.postedAt }
        let playerLeft: String? = posted.map { (at: Double) -> String in RealTimeWords.daysLeft(PlayerDealClock.listingDaysLeft(postedAt: at, now: Date().timeIntervalSince1970)) }
        let fresh: Bool = MarketMineOrder.isNew(daysListed: item.daysListed)
        return Button { open(item) } label: {
            MBRow(title: item.title, subtitle: life?.text ?? playerLeft ?? item.chip, chevron: true, isNew: fresh,
                  leading: {
                      ArtImage(source: item.photo, size: CGSize(width: 56, height: 44), shape: .rounded(0.22)) {
                          MBIconWell(icon: MarketCard.icon(item.category))
                      }
                  }) {
                Text(store.unitPrice(item.amount)).mbText(.rowFigure)
            }
            .subtitleClock(life?.mark ?? playerLeft.map { (_: String) -> ClockMark in .real })
            .leadingPicture()
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityValue(fresh ? "New" : "")
        .mbPending(item.playerListingID.map { (id: String) -> Bool in model.sending.contains(id) } ?? false)
        .accessibilityIdentifier("mk-mine-\(item.id)")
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
        return from + ", 1 \(d.originCurrency) = \(rate.threeSignificant) \(d.homeCurrency)"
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
            VStack(alignment: .leading, spacing: MB.Space.l) {
                MarketThingHead(source: item.photo, icon: MarketCard.icon(item.category), title: item.title)
                MarketPageTitle(title: "This listing is gone", line: "It was sold, withdrawn, or its days ran out.")
                Button("Back to My listings", action: onClose)
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                Spacer(minLength: 0)
            }
            .padding(.horizontal, MB.Space.page)
        }
    }

    private var lifeLine: String {
        let listed: String = TradeWords.listed(daysAgo: item.daysListed, real: item.realDaysLeft != nil)
        guard item.daysLeft > 0 else { return listed }
        return listed + ", " + TradeWords.listingLife(days: item.daysLeft, realDays: item.realDaysLeft, onServer: item.onServer).text
    }

    private var lifeMark: ClockMark {
        TradeWords.listingLife(days: item.daysLeft, realDays: item.realDaysLeft, onServer: item.onServer).mark
    }

    private func bounds(_ row: MarketListingRow) -> ClosedRange<Double> {
        let low: Double = (row.lowestPrice * 100).rounded(.up) / 100
        let high: Double = max(low, (row.highestPrice * 100).rounded(.down) / 100)
        return low...high
    }

    private func standing(_ row: MarketListingRow, _ each: Double) -> (text: String, good: Bool) {
        let span: String = "You can ask " + store.unitPrice(row.lowestPrice) + " to " + store.unitPrice(row.highestPrice) + "."
        guard row.referencePrice > 0 else { return ("Your price. " + span, true) }
        let ratio: Double = each / row.referencePrice
        if ratio > 1.1 { return ("Above the market price. " + span, false) }
        if ratio < 0.9 { return ("Below the market price. " + span, true) }
        return ("A fair price. " + span, true)
    }

    private func content(_ row: MarketListingRow, _ canReprice: Bool) -> some View {
        let range: ClosedRange<Double> = bounds(row)
        let each: Double = min(max(price ?? row.unitPrice, range.lowerBound), range.upperBound)
        let step: Double = max(0.01, (row.referencePrice * 0.01).rounded())
        let state = standing(row, each)
        let count: Int = max(1, item.groupIDs.count)
        let held: String? = store.engine?.heldListingKey(forLocal: listingID)
        let code: String = store.engine?.homeCurrencyCode ?? ""
        return MBScroll {
            MarketThingHead(source: item.photo, icon: MarketCard.icon(item.category), place: item.place, title: row.title, lines: ["You ask " + store.unitPrice(row.unitPrice) + " now"])
            MarketPageTitle(title: canReprice && item.daysLeft > 0 ? "For sale, " + TradeWords.listingLife(days: item.daysLeft, realDays: item.realDaysLeft, onServer: item.onServer).text
                                : "For sale at " + store.unitPrice(row.unitPrice),
                            line: lifeLine, mark: lifeMark)
                .accessibilityIdentifier("mk-life")
            if let held {
                CompanyBidsView(key: held)
            } else if canReprice {
                MarketPriceStepper(text: store.unitPrice(each), typed: String(Int(saturating: (store.engine?.serverAmount(each, currency: code) ?? each).rounded())),
                                   lower: { price = min(max(each - step, range.lowerBound), range.upperBound) },
                                   raise: { price = min(max(each + step, range.lowerBound), range.upperBound) },
                                   enter: { (v: Double) in price = min(max(store.engine?.internalAmount(v, currency: code) ?? v, range.lowerBound), range.upperBound) })
                Text(state.text).marketType(13, 700, state.good ? MB.gain : MB.caution).multilineTextAlignment(.center).frame(maxWidth: .infinity)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Save price") { savePrice(each) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .disabled(abs(each - row.unitPrice) < 0.005)
                    .accessibilityIdentifier("mk-save-price")
            } else {
                Text("To change the price, withdraw this listing and list it again.").marketType(14, 400, MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
            if let refusal { Text(refusal).mbText(.caption, color: MB.caution).accessibilityIdentifier("mk-refusal") }
            if held == nil {
                MarketLines {
                    MarketLine(label: "Market price", value: store.unitPrice(row.referencePrice))
                    MarketLine(label: "You get after the " + Figures.percent(store.engine?.marketFeeRate ?? 0, decimals: 0) + " fee",
                               value: store.unitPrice(each - (store.engine?.marketSaleFee(on: each) ?? 0)), tint: MB.gain)
                    if row.kind == .equipmentOrVehicle { MarketLine(label: "Age", value: TradeWords.age(row.ageYears)) }
                    MarketLine(label: "For sale", value: count > 1 ? "\(count), each " + store.unitPrice(row.unitPrice) : "1")
                }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("mk-prices")
            }
        }
        .marketBottom {
            HStack(spacing: MB.Space.s) {
                MBConfirmButton(title: "Renew for " + (item.realDaysLeft != nil || item.onServer ? RealTimeWords.days(store.engine?.marketListingDays ?? 28) : GameDaysWords.count(store.engine?.marketListingDays ?? 28)), doneTitle: "Renewed", identifier: "mk-renew", awaits: true, action: { await renew() })
                MBConfirmButton(title: "Withdraw listing", doneTitle: "Withdrawn", tone: .danger, identifier: "mk-withdraw", awaits: true, action: { await withdraw() })
            }
        }
        .accessibilityElement(children: .contain)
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
