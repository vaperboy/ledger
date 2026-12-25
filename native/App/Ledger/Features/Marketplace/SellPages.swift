import SwiftUI
import GameCore
import Countries
import Finance
import Businesses
import PlayerMarket
import Simulation

enum SellTab: String, CaseIterable, Hashable {
    case machines = "Machines", places = "Places", businesses = "Businesses"
}

enum SellWords {
    static func headline(_ n: Int) -> String {
        n == 0 ? "Nothing to sell yet" : "You can sell " + (n == 1 ? "1 thing" : "\(n.whole) things")
    }

    static func free(_ n: Int, _ tab: SellTab) -> String {
        let word: String
        switch tab {
        case .machines: word = n == 1 ? "machine is" : "machines are"
        case .places: word = n == 1 ? "place is" : "places are"
        case .businesses: word = n == 1 ? "business is" : "businesses are"
        }
        return n == 0 ? "Nothing here is free to sell" : "\(n.whole) \(word) free to sell"
    }

    static func places(buildings: Int, plots: Int) -> String {
        var parts: [String] = []
        if buildings > 0 { parts.append(Figures.counted(buildings, "building", "buildings")) }
        if plots > 0 { parts.append(Figures.counted(plots, "plot", "plots")) }
        return parts.joined(separator: " and ")
    }

    static func atWork(_ names: [String]) -> String {
        "In " + (names.count < 3 ? names.joined(separator: " and ") : "\(names.count) companies")
    }

    static func block(_ machine: MarketOwnedMachine) -> String? {
        if case .inTransit = machine.state { return "It has not arrived yet" }
        return machine.block ?? (machine.band == nil ? "It cannot be priced." : nil)
    }
}

private struct SellGroupRow: View {
    var source: ArtSource?
    var icon: MBIcon
    let title: String
    let detail: String
    var count: Int? = nil
    var identifier: String
    let action: () -> Void

    var body: some View {
        Button {
            MBHaptics.play(.tick)
            action()
        } label: {
            MBRow(title: title, subtitle: detail.isEmpty ? nil : detail, chevron: true, leading: { MarketThumb(source: source, icon: icon, width: 52, height: 42) }) {
                if let count { Text(count.whole).mbText(.rowFigure) }
            }
            .leadingPicture(width: 52, height: 42)
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityIdentifier(identifier)
    }
}

struct MarketSellView: View {
    @Environment(GameStore.self) var store
    @Environment(OnlineSession.self) private var online
    @Environment(\.mbPalette) private var palette
    @ObservedObject var model: PlayerMarketModel
    var onSell: (TradeSheet) -> Void
    var open: (MarketplaceRoute) -> Void
    var seeForSale: () -> Void
    private let looks = LookMarketModel.shared

    @State private var refusal: String?

    var body: some View {
        if let e = store.engine {
            let summary: TradeSellSummary = store.summary("trade.sell") { TradeSellSummary.make($0) } ?? TradeSellSummary()
            let leased: Int = MachineLeases.leased(e.state).count
            let working: MarketWorkingMachines = e.marketWorkingMachines()
            let machines: [MarketOwnedMachine] = summary.machines.filter { (m: MarketOwnedMachine) -> Bool in SellWords.block(m) == nil }
            let places: [MarketSellableProperty] = summary.properties.filter { (p: MarketSellableProperty) -> Bool in p.saleBlock == nil }
            let businesses: [MarketSellableBusiness] = summary.businesses.filter { (b: MarketSellableBusiness) -> Bool in b.block == nil || b.largestShare > 0 }
            let items: [InventoryItem] = e.inventoryItems
            let pieces: [Luxury.Piece] = OwnedThings.pieces(e)
            let sellableLooks: [LookOwned] = looks.sellable.filter { (l: LookOwned) -> Bool in LookMarketWords.block(l) == nil }
            let total: Int = machines.count + places.count + businesses.count + items.count + pieces.count + sellableLooks.count
            let nothing: Bool = summary.machines.isEmpty && summary.properties.isEmpty && summary.businesses.isEmpty && items.isEmpty && pieces.isEmpty && looks.sellable.isEmpty && leased == 0 && working.count == 0
            let spare: MarketOwnedMachine? = machines.filter { (m: MarketOwnedMachine) -> Bool in m.state == .idle }
                .max { (a: MarketOwnedMachine, b: MarketOwnedMachine) -> Bool in (a.band?.referencePrice ?? 0) < (b.band?.referencePrice ?? 0) }
            MBScroll {
                if nothing {
                    VStack(alignment: .leading, spacing: MB.Space.m) {
                        MarketPageTitle(title: "Nothing to sell yet", line: "Buy something here, or move a vehicle or machine in from a company.")
                        Button("See what is for sale", action: seeForSale)
                            .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    }
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("empty-marketplace")
                } else {
                    MarketPageTitle(title: SellWords.headline(total), line: spare == nil ? "" : "Start with something you do not use.")
                        .accessibilityIdentifier("mk-sell")
                    if let spare { spareCard(e, spare) }
                    MBRowStack(inset: 52 + MB.Space.m) {
                        if !summary.machines.isEmpty || leased > 0 || working.count > 0 {
                            SellGroupRow(source: summary.machines.first.flatMap { MarketPictures.ownedMachine($0, e) }, icon: .wrench, title: "Machines",
                                         detail: leased > 0 ? "And \(leased) more on a lease" : (working.count > 0 ? "\(working.count) more are at work" : ""),
                                         count: machines.count, identifier: "mk-sell-machines") { open(.sellPicker(.machines)) }
                        }
                        if !summary.properties.isEmpty {
                            SellGroupRow(source: summary.properties.first.flatMap { MarketPictures.property($0) }, icon: .building, title: "Buildings and plots",
                                         detail: SellWords.places(buildings: places.filter { !$0.isPlot }.count, plots: places.filter(\.isPlot).count),
                                         count: places.count, identifier: "mk-sell-places") { open(.sellPicker(.places)) }
                        }
                        if !summary.businesses.isEmpty {
                            SellGroupRow(source: summary.businesses.first.flatMap { MarketPictures.business($0.companyID) }, icon: .storefront, title: "Whole businesses",
                                         detail: "Or a part of one", count: businesses.count, identifier: "mk-sell-businesses") { open(.sellPicker(.businesses)) }
                        }
                        if !items.isEmpty || !pieces.isEmpty {
                            SellGroupRow(source: items.first.flatMap { OwnedThings.picture($0) } ?? pieces.first.flatMap { ArtLibrary.luxurySource(itemID: $0.item.id) }, icon: .cart,
                                         title: "Things you own", detail: (items.map(\.title) + pieces.map(\.item.name)).prefix(4).joined(separator: ", "),
                                         count: items.count + pieces.count, identifier: "mk-sell-owned") { open(.owned) }
                        }
                        if !looks.sellable.isEmpty {
                            SellGroupRow(source: nil, icon: .tag, title: "Looks", detail: "Clothes and more, sold for gold",
                                         count: sellableLooks.count, identifier: "mk-sell-looks") { open(.looksToSell) }
                        }
                    }
                }
            }
            .refreshable { await model.refresh(online) }
            .mbLive(topics: [.market], screen: .marketOrExchange) { await model.refresh(online) }
            .task { await looks.refresh() }
        }
    }

    private func spareCard(_ e: GameEngine, _ m: MarketOwnedMachine) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(alignment: .top, spacing: MB.Space.m) {
                MarketThumb(source: MarketPictures.ownedMachine(m, e), icon: .wrench, width: 130, height: 150)
                VStack(alignment: .leading, spacing: MB.Space.xs) {
                    Text("Stands unused").marketType(12, 400, MB.inkSoft)
                    Text(m.name).marketSerif(18).fixedSize(horizontal: false, vertical: true)
                    Text("Worth " + store.unitPrice(m.band?.referencePrice ?? 0)).marketType(13, 400, MB.inkSoft)
                    Button("Sell it") { onSell(.sell(.machine(m.ref))) }
                        .buttonStyle(MBPrimaryButtonStyle(size: .large))
                        .accessibilityIdentifier("trade-machine-sell-\(m.id)")
                    ForEach(m.attachTargets) { (t: MarketAttachTarget) in
                        Button("Use it in " + t.name) {
                            refusal = store.tradeAct("Put to work.", { (e: inout GameEngine) -> MarketActionResult in e.attachToBusiness(m.ref, companyID: t.id) })
                        }
                        .buttonStyle(MBQuietButtonStyle())
                        .frame(maxWidth: .infinity, minHeight: MB.Space.touch)
                        .accessibilityIdentifier("trade-machine-attach-\(m.id)-\(t.id)")
                    }
                }
            }
            if let refusal { Text(refusal).mbText(.caption, color: MB.caution).fixedSize(horizontal: false, vertical: true) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }
}

enum OwnedThings {
    static func pieces(_ e: GameEngine) -> [Luxury.Piece] {
        Luxury.pieces(e.state).filter { (p: Luxury.Piece) -> Bool in p.companyID == 0 && e.luxurySaleProblem(pieceID: p.id) == nil }
    }

    static func picture(_ i: InventoryItem) -> ArtSource? {
        MarketPhoto.player(kind: i.kind, family: i.family, ref: i.ref, seed: i.id, title: i.title)
    }

    static func state(_ i: InventoryItem) -> String {
        if i.isListed { return "For sale" }
        if i.inRepair { return "At the garage" }
        let condition: String = ListingFormat.condition(i.cond)
        return i.age > 0 ? condition + ", " + TradeWords.age(i.age) : condition
    }
}

struct MarketOwnedPage: View {
    var openItem: (String) -> Void
    @Environment(GameStore.self) private var store
    @State private var pending: PendingAction?

    var body: some View {
        if let e = store.engine {
            let items: [InventoryItem] = e.inventoryItems
            let pieces: [Luxury.Piece] = OwnedThings.pieces(e)
            let count: Int = items.count + pieces.count
            MBScroll {
                MarketPageTitle(title: count == 1 ? "1 thing of your own" : "\(count) things of your own", line: "Tap one to sell it or repair it.")
                MBRowStack(inset: 56 + MB.Space.m) {
                    ForEach(items) { (i: InventoryItem) in
                        row(OwnedThings.picture(i), i.title, OwnedThings.state(i), i.value, e, "mk-inv-\(i.id)") { openItem(i.id) }
                    }
                    ForEach(pieces) { (p: Luxury.Piece) in
                        row(ArtLibrary.luxurySource(itemID: p.item.id), p.item.name, "In your vault", p.value, e, "mk-vault-\(p.id)") { askMove(p) }
                    }
                }
            }
            .mbConfirm($pending)
        }
    }

    private func row(_ source: ArtSource?, _ title: String, _ detail: String, _ value: Double, _ e: GameEngine, _ identifier: String, action: @escaping () -> Void) -> some View {
        Button {
            MBHaptics.play(.tick)
            action()
        } label: {
            MBRow(title: title, subtitle: detail, chevron: true, leading: { MarketThumb(source: source, icon: .cart) }) {
                MBMoney(amount: value, currency: e.homeCurrency, role: .rowFigure, kind: .amount)
            }
            .leadingPicture()
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityIdentifier(identifier)
    }

    private func askMove(_ p: Luxury.Piece) {
        pending = PendingAction(title: "Take it out of your vault?", message: "\(p.item.name) moves to the things you own. Then you can sell it.", button: "Move it", alwaysAsk: true) {
            let before: Set<String> = Set((store.engine?.inventoryItems ?? []).map { (i: InventoryItem) -> String in i.id })
            let r: SettingResult? = store.act { (g: inout GameEngine) -> SettingResult in g.moveLuxuryToInventory(pieceID: p.id) }
            if let why = r?.reason { store.show(why, tone: "bad"); return }
            if let made = store.engine?.inventoryItems.first(where: { (i: InventoryItem) -> Bool in !before.contains(i.id) }) { openItem(made.id) }
        }
    }
}

struct MarketLooksToSellPage: View {
    var body: some View {
        MBScroll {
            MarketPageTitle(title: "Looks, sold for gold")
            LookSellSection()
        }
    }
}

struct MarketLeasePage: View {
    @Environment(GameStore.self) private var store
    @State private var pending: PendingAction?
    @State private var refusals: [Int: String] = [:]

    var body: some View {
        let summary = store.summary("trade.leased") { TradeLeasedMachinesSummary.make($0) }
        let machines: [TradeLeasedMachine] = summary?.machines ?? []
        MBScroll {
            MarketPageTitle(title: machines.isEmpty ? "You lease no machines" : "You lease " + Figures.counted(machines.count, "machine", "machines"),
                            line: machines.isEmpty ? "" : "You pay for them every month.")
            ForEach(machines) { (m: TradeLeasedMachine) in leaseCard(m) }
        }
        .mbConfirm($pending)
    }

    private func leaseCard(_ m: TradeLeasedMachine) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(spacing: MB.Space.m) {
                MarketThumb(source: store.engine.flatMap { MarketPictures.machine(m.ref, $0) }, icon: .wrench, width: 60, height: 60)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(m.name).marketType(15, 600)
                    Text(store.unitPrice(m.monthly) + " a month").marketType(13, 400, MB.inkSoft)
                    Text(HireWords.weeksText(m.weeksLeft) + " left").marketType(13, 400, MB.inkSoft)
                }
                Spacer(minLength: 0)
            }
            .accessibilityElement(children: .combine)
            HStack(spacing: MB.Space.s) {
                Button("Buy it out \u{00B7} " + store.unitPrice(m.buyout)) { confirmBuyOut(m) }
                    .buttonStyle(MBSecondaryButtonStyle(size: .small))
                    .frame(maxWidth: .infinity)
                    .accessibilityIdentifier("trade-lease-buyout-\(m.id)")
                Button("Give it back \u{00B7} " + store.unitPrice(m.returnFee)) { confirmGiveBack(m) }
                    .buttonStyle(MBSecondaryButtonStyle(size: .small))
                    .frame(maxWidth: .infinity)
                    .accessibilityIdentifier("trade-lease-return-\(m.id)")
            }
            if let why = refusals[m.id] { Text(why).mbText(.caption, color: MB.caution) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }

    private func confirmBuyOut(_ m: TradeLeasedMachine) {
        pending = PendingAction(title: "Buy out \(m.name)?", message: "You pay " + store.unitPrice(m.buyout) + " and it is yours. No more monthly fee.",
                                button: "Buy it out", alwaysAsk: true) {
            finish(m, store.act { (e: inout GameEngine) -> Bool in e.buyOutLeasedMachine(m.ref) })
        }
    }

    private func confirmGiveBack(_ m: TradeLeasedMachine) {
        pending = PendingAction(title: "Give back \(m.name)?", message: "You pay " + store.unitPrice(m.returnFee) + " to end the lease early and it leaves you.",
                                button: "Give it back", destructive: true, alwaysAsk: true) {
            finish(m, store.act { (e: inout GameEngine) -> Bool in e.giveBackLeasedMachine(m.ref) })
        }
    }

    private func finish(_ m: TradeLeasedMachine, _ done: Bool?) {
        if done == true {
            refusals[m.id] = nil
            MBHaptics.play(.outcomeGood)
        } else {
            refusals[m.id] = "You do not have the cash for this."
            MBHaptics.play(.refuse)
        }
    }
}
