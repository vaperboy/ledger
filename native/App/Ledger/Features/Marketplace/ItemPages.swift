import SwiftUI
import GameCore
import Countries
import Businesses
import PlayerMarket
import Simulation

enum ItemWords {
    static func facts(_ i: InventoryItem, paid: String?) -> [MBFact] {
        var facts: [MBFact] = [MBFact(value: ListingFormat.condition(i.cond), label: "condition")]
        if let paid { facts.append(MBFact(value: paid, label: "you paid")) }
        if i.age > 0 { facts.append(MBFact(value: i.age == 1 ? "1 year" : "\(i.age) years", label: "old")) }
        if i.km > 0 { facts.append(MBFact(value: i.km.whole + " km", label: "driven")) }
        return facts
    }

    static func above(_ price: Double, worth: Double, money: (Double) -> String) -> String {
        let gap: Double = (price - worth).rounded()
        if abs(gap) < 1 { return "The same as it is worth. Tap to type." }
        return money(abs(gap)) + (gap > 0 ? " more" : " less") + " than it is worth. Tap to type."
    }
}

struct InventoryItemPage: View {
    @Environment(GameStore.self) var store
    @Environment(OnlineSession.self) private var online
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var model: PlayerMarketModel
    var itemID: String
    var listed: () -> Void
    var openListing: (String) -> Void

    @State private var listing = false
    @State private var repairing = false
    @State private var pending: PendingAction? = nil

    var body: some View {
        if let e = store.engine, let i = e.inventoryItem(itemID) {
            MBScroll {
                MarketHero(source: OwnedThings.picture(i), fallbackIcon: .cart)
                title(e, i)
                if i.inRepair {
                    MBFacts(facts: ItemWords.facts(i, paid: nil))
                } else if i.isListed {
                    Button("See your listing") { openListing(i.listingID) }
                        .buttonStyle(MBPrimaryButtonStyle(size: .large))
                        .accessibilityIdentifier("mk-see-listing")
                    MBFacts(facts: ItemWords.facts(i, paid: nil))
                } else {
                    MBFacts(facts: ItemWords.facts(i, paid: i.luxury ? store.unitPrice(i.paid) : nil))
                    free(e, i)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("mk-inventory-item")
            .mbConfirm($pending)
            .marketScreen(title: i.title)
            .navigationDestination(isPresented: $listing) {
                InventoryListPage(model: model, itemID: itemID, listed: { listing = false; listed() })
                    .environment(store)
                    .environment(online)
                    .mbPhoneStyle(PhoneApp.marketplace.look)
            }
            .navigationDestination(isPresented: $repairing) {
                RepairPage(itemID: itemID, done: { repairing = false })
                    .environment(store)
                    .mbPhoneStyle(PhoneApp.marketplace.look)
            }
        } else {
            MBEmptyState.nothingFound(title: "That item is gone.", actionTitle: "Back", action: { dismiss() })
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .marketScreen(title: "Your item")
        }
    }

    @ViewBuilder private func title(_ e: GameEngine, _ i: InventoryItem) -> some View {
        if i.inRepair {
            let weeks: Int = max(1, i.repairDue - e.state.week)
            let after: Double = PlayerInventory.value(base: i.base, cond: max(i.cond, i.repairTo))
            MarketPageTitle(title: "At the garage for " + Figures.counted(weeks, "week", "weeks"), line: "You can sell it when it is back. It should then be worth " + store.unitPrice(after) + ".")
        } else if i.isListed {
            MarketPageTitle(title: "It is for sale", line: asking(i) + "Take it down first if you want to change it.")
        } else {
            MarketPageTitle(title: "Worth " + store.unitPrice(i.value) + " today", line: i.luxury ? "" : "You paid " + store.unitPrice(i.paid) + " for it.")
        }
    }

    private func asking(_ i: InventoryItem) -> String {
        guard let l = model.state.listings.first(where: { (x: PlayerListing) -> Bool in x.id == i.listingID }) else { return "" }
        return "You ask " + store.dealMoney(l.price, code: l.currency) + ". "
    }

    @ViewBuilder private func free(_ e: GameEngine, _ i: InventoryItem) -> some View {
        if i.isFree {
            Button("List for sale") {
                MBHaptics.play(.tick)
                listing = true
            }
            .buttonStyle(MBPrimaryButtonStyle(size: .large))
            .accessibilityIdentifier("mk-list-item")
            if i.luxury && e.inventoryCanKeepLuxury(itemID: i.id) {
                Button("Keep it") { askKeep(i) }
                    .buttonStyle(MBSecondaryButtonStyle(size: .large))
                MarketNote(text: "Keep it, and it goes back into your vault.")
            }
            MBRowStack(inset: 70 + MB.Space.m) {
                repairRow(e, i)
                dealerRows(e, i)
            }
        }
    }

    @ViewBuilder private func repairRow(_ e: GameEngine, _ i: InventoryItem) -> some View {
        let offers: [InventoryRepairOffer] = i.luxury ? [] : e.inventoryRepairOffers(itemID: i.id)
        if let gain = offers.map(\.valueGain).max(), let cheapest = offers.min(by: { (a: InventoryRepairOffer, b: InventoryRepairOffer) -> Bool in a.price < b.price }) {
            Button {
                MBHaptics.play(.tick)
                repairing = true
            } label: {
                MBRow(title: "Or repair it first", subtitle: "Then it is worth \(store.unitPrice(gain)) more. " + (offers.count == 1 ? cheapest.shopName + ", " : "\(offers.count) garages, from ") + store.unitPrice(cheapest.price),
                      chevron: true, leading: { MBIconWell(icon: .wrench) })
            }
            .buttonStyle(MBRowButtonStyle())
            .accessibilityIdentifier("mk-repair")
        }
    }

    @ViewBuilder private func dealerRows(_ e: GameEngine, _ i: InventoryItem) -> some View {
        let dealers: [Company] = e.state.companies.filter { (c: Company) -> Bool in c.status.isLive && c.type == UsedCarDealer.tradeID && e.inventoryStockProblem(itemID: i.id, companyID: c.id) == nil }
        if i.canMoveToCompany {
            ForEach(dealers) { (c: Company) in
                Button { askStock(i, c) } label: {
                    MBRow(title: "Or sell it to " + c.name, subtitle: "It pays you \(store.unitPrice(i.paid)). Your own dealership.", chevron: true, leading: { MBIconWell(icon: .storefront) })
                }
                .buttonStyle(MBRowButtonStyle())
                .accessibilityIdentifier("mk-stock-\(c.id)")
            }
        }
    }

    private func askStock(_ i: InventoryItem, _ c: Company) {
        pending = PendingAction(title: "Sell the \(i.title) to \(c.name)?", message: "It pays you \(store.unitPrice(i.paid)) and sells it to customers.", button: "Sell it", alwaysAsk: true) {
            let r: SettingResult? = store.act { (g: inout GameEngine) -> SettingResult in g.stockInventoryItem(itemID: i.id, companyID: c.id) }
            if let why = r?.reason { store.show(why, tone: "bad") } else { store.show("\(i.title) is on the lot at \(c.name).", tone: "good"); dismiss() }
        }
    }

    private func askKeep(_ i: InventoryItem) {
        pending = PendingAction(title: "Keep \(i.title)?", message: "It goes back into your vault.", button: "Keep it", alwaysAsk: true) {
            let r: SettingResult? = store.act { (g: inout GameEngine) -> SettingResult in g.keepInventoryLuxury(itemID: i.id) }
            if let why = r?.reason { store.show(why, tone: "bad") } else { store.show("\(i.title) is back in your vault.", tone: "good"); dismiss() }
        }
    }
}

struct RepairPage: View {
    var itemID: String
    var done: () -> Void
    @Environment(GameStore.self) private var store
    @State private var pending: PendingAction? = nil

    var body: some View {
        MBScroll {
            if let e = store.engine, let i = e.inventoryItem(itemID) {
                let offers: [InventoryRepairOffer] = i.isFree ? e.inventoryRepairOffers(itemID: i.id) : []
                let gain: Double = offers.map(\.valueGain).max() ?? 0
                MarketThingHead(source: OwnedThings.picture(i), icon: .cart, title: i.title, lines: [ListingFormat.condition(i.cond) + ", worth " + store.unitPrice(i.value)])
                if offers.isEmpty {
                    MarketPageTitle(title: "It needs no repair now")
                } else {
                    MarketPageTitle(title: "Then it is worth " + store.unitPrice(i.value + gain), line: "That is \(store.unitPrice(gain)) more. Pick a garage.")
                    MBRowStack {
                        ForEach(offers) { (o: InventoryRepairOffer) in
                            Button { ask(i, o) } label: {
                                MBRow(title: o.shopName, subtitle: (o.shopID == 0 ? "" : "Your own, ") + o.weeks.weeksText, leading: { MBIconWell(icon: .wrench) }) {
                                    MBMoney(amount: o.price, currency: e.homeCurrency, role: .rowFigure, kind: .cost)
                                }
                            }
                            .buttonStyle(MBRowButtonStyle())
                            .accessibilityIdentifier("mk-garage-\(o.shopID)")
                        }
                    }
                }
            }
        }
        .marketBottom { MarketNote(text: "You cannot sell it while it is there.") }
        .mbConfirm($pending)
        .marketScreen(title: "Repair it first")
    }

    private func ask(_ i: InventoryItem, _ o: InventoryRepairOffer) {
        pending = PendingAction(title: "Repair", message: "\(o.shopName) repairs it in \(Figures.counted(o.weeks, "week", "weeks")) for \(store.unitPrice(o.price)). It should be worth about \(store.unitPrice(o.valueGain)) more.",
                                button: "Repair", alwaysAsk: true) {
            let r: SettingResult? = store.act { (g: inout GameEngine) -> SettingResult in g.startInventoryRepair(itemID: i.id, shopID: o.shopID) }
            if let why = r?.reason {
                store.show(why, tone: "bad")
            } else {
                store.show("Off to \(o.shopName) for \(Figures.counted(o.weeks, "week", "weeks")).", tone: "good")
                done()
            }
        }
    }
}

struct InventoryListPage: View {
    @ObservedObject var model: PlayerMarketModel
    var itemID: String
    var listed: () -> Void
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online
    @State private var chosen: Double?

    var body: some View {
        MBScroll {
            if let e = store.engine, let i = e.inventoryItem(itemID) { form(e, i) }
        }
        .marketBottom {
            if let e = store.engine, let i = e.inventoryItem(itemID) { button(e, i) }
        }
        .marketScreen(title: "List for sale")
    }

    private func price(_ e: GameEngine) -> Double {
        chosen ?? e.serverAmount(e.inventorySuggestedPrice(itemID: itemID), currency: e.homeCurrencyCode).rounded()
    }

    private func amount(_ e: GameEngine) -> Double { e.internalAmount(price(e), currency: e.homeCurrencyCode) }

    @ViewBuilder private func form(_ e: GameEngine, _ i: InventoryItem) -> some View {
        let value: Double = price(e)
        let asked: Double = amount(e)
        let fee: Double = e.marketSaleFee(on: asked)
        let step: Double = max(1, e.serverAmount(i.value * 0.01, currency: e.homeCurrencyCode).rounded())
        MarketHero(source: OwnedThings.picture(i), fallbackIcon: .cart)
        MarketPageTitle(title: "It is worth " + store.unitPrice(i.value), line: average(e, i))
        MarketPriceStepper(text: store.unitPrice(asked), typed: String(Int(saturating: value.rounded())), identifier: "mk-list-price",
                           lower: { chosen = max(0, value - step) }, raise: { chosen = value + step }, enter: { (v: Double) in chosen = v })
        MarketNote(text: ItemWords.above(asked, worth: i.value, money: { (v: Double) -> String in store.unitPrice(v) }))
        MarketLines {
            MarketLine(label: "The buyer pays", value: store.unitPrice(asked))
            MarketLine(label: "Sales fee, " + Figures.percent(e.marketFeeRate, decimals: 0), value: "\u{2212}" + store.unitPrice(fee))
            MarketLine(label: "You get", value: store.unitPrice(asked - fee), tint: MB.gain, strong: true)
        }
        RealTimeLabel("The listing stays up for \(RealTimeWords.days(PlayerDealClock.listingDays)). Take it down any time from My listings.")
    }

    private func average(_ e: GameEngine, _ i: InventoryItem) -> String {
        if let read = e.averagePrice(luxury: i.ref) { return "Others get " + store.unitPrice(read.price) + " for one like it, on average." }
        return "Buyers may offer less, so start a little higher."
    }

    private func button(_ e: GameEngine, _ i: InventoryItem) -> some View {
        let value: Double = price(e)
        return VStack(spacing: MB.Space.s) {
            if value <= 0 { MarketNote(text: "Enter a price above zero.", tone: MB.caution) }
            Button { send(i, value) } label: { MarketBusyLabel(title: "List it for " + store.unitPrice(amount(e)), busy: model.busy) }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .disabled(value <= 0 || model.busy)
                .accessibilityIdentifier("mk-list-it")
        }
    }

    private func send(_ i: InventoryItem, _ value: Double) {
        Task { @MainActor in
            switch await model.list(itemID: i.id, price: value, store: store, online: online) {
            case .refused(let why):
                MBHaptics.play(.refuse)
                store.show(why, tone: "bad")
            case .done:
                store.show("\(i.title) is for sale.", tone: "good")
                listed()
            case .answered:
                listed()
            }
        }
    }
}
