import SwiftUI
import Countries
import Finance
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

struct TradeSellPicker: View {
    @Binding var tab: SellTab
    var choose: (TradeSellTarget) -> Void
    var openLeases: () -> Void
    var seeForSale: () -> Void
    @Environment(GameStore.self) private var store
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        if let e = store.engine, let summary = store.summary("trade.sell", { TradeSellSummary.make($0) }) {
            let leased: Int = MachineLeases.leased(e.state).count
            let working: MarketWorkingMachines = e.marketWorkingMachines()
            VStack(alignment: .leading, spacing: MB.Space.m) {
                if summary.machines.isEmpty && summary.properties.isEmpty && summary.businesses.isEmpty && leased == 0 && working.count == 0 {
                    MarketPageTitle(title: "You have nothing to sell yet", line: "Machines, buildings, plots and businesses show up here when you own them.")
                    Button("See what is for sale", action: seeForSale)
                        .buttonStyle(MBPrimaryButtonStyle(size: .large))
                } else {
                    MarketPageTitle(title: SellWords.free(free(summary, tab), tab), line: tab == .businesses ? "Tap one. You can sell it all, or a part." : "Tap one to set its price.")
                    MBSegmented(selection: $tab, items: SellTab.allCases, title: { (t: SellTab) -> String in "\(t.rawValue) \(free(summary, t))" }, label: "What to sell",
                                identifier: { (t: SellTab) -> String in "trade-tab-" + t.rawValue })
                    switch tab {
                    case .machines:
                        machines(e, summary.machines)
                        endRows(e, leased: leased, working: working)
                    case .places:
                        places(summary.properties)
                    case .businesses:
                        businesses(summary.businesses)
                    }
                }
            }
            .padding(.horizontal, MB.Space.page)
        }
    }

    private func free(_ s: TradeSellSummary, _ t: SellTab) -> Int {
        switch t {
        case .machines: return s.machines.filter { (m: MarketOwnedMachine) -> Bool in SellWords.block(m) == nil }.count
        case .places: return s.properties.filter { (p: MarketSellableProperty) -> Bool in p.saleBlock == nil }.count
        case .businesses: return s.businesses.filter { (b: MarketSellableBusiness) -> Bool in b.block == nil || b.largestShare > 0 }.count
        }
    }

    private func machines(_ e: GameEngine, _ all: [MarketOwnedMachine]) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: MB.Space.m, alignment: .top), count: type.isAccessibilitySize ? 1 : 2), alignment: .leading, spacing: MB.Space.m) {
            ForEach(all) { (m: MarketOwnedMachine) in
                card(source: MarketPictures.ownedMachine(m, e), icon: .wrench, ratio: 1.7, title: m.name, detail: TradeWords.age(m.ageYears),
                     value: m.band.map { (b: MarketReferenceBand) -> String in store.unitPrice(b.referencePrice) }, block: SellWords.block(m),
                     identifier: "trade-pick-machine-\(m.id)") { choose(.machine(m.ref)) }
            }
        }
    }

    private func places(_ all: [MarketSellableProperty]) -> some View {
        ForEach(all) { (p: MarketSellableProperty) in
            card(source: MarketPictures.property(p), icon: .building, ratio: 2.6, title: p.title, detail: p.usage, value: store.unitPrice(p.saleBand.referencePrice),
                 block: p.saleBlock, identifier: "trade-pick-sale-\(p.id)") { choose(.property(p.ref)) }
        }
    }

    private func businesses(_ all: [MarketSellableBusiness]) -> some View {
        ForEach(all) { (b: MarketSellableBusiness) in
            card(source: MarketPictures.business(b.companyID), icon: .storefront, ratio: 2.3, title: b.name,
                 detail: "\(Figures.counted(b.machineCount, "machine", "machines")), \(b.staffCount) staff", value: store.unitPrice(b.band.referencePrice),
                 block: b.largestShare > 0 ? nil : b.block, identifier: "trade-pick-business-\(b.id)") { choose(.business(b.companyID)) }
        }
    }

    private func card(source: ArtSource?, icon: MBIcon, ratio: CGFloat, title: String, detail: String, value: String?, block: String?, identifier: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Color.clear
                    .aspectRatio(ratio, contentMode: .fit)
                    .overlay { GeometryReader { (geo: GeometryProxy) in BrandPhoto(source: source, size: geo.size, icon: icon, iconSize: 32) } }
                    .clipShape(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous))
                    .opacity(block == nil ? 1 : 0.4)
                    .padding(.bottom, MB.Space.xxs)
                HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(title).marketType(15, 600, block == nil ? MB.ink : MB.inkSoft).lineLimit(2).multilineTextAlignment(.leading)
                        Text(block ?? detail).marketType(13, block == nil ? 400 : 600, block == nil ? MB.inkSoft : MB.caution)
                            .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    if block == nil, let value { Text(value).marketType(15, 700).lineLimit(1).minimumScaleFactor(0.6) }
                }
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .contentShape(Rectangle())
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(MBPressStyle())
        .disabled(block != nil)
        .accessibilityIdentifier(identifier)
    }

    @ViewBuilder private func endRows(_ e: GameEngine, leased: Int, working: MarketWorkingMachines) -> some View {
        MBRowStack {
            if leased > 0 {
                Button(action: openLeases) {
                    MBRow(title: "\(leased) more on a lease", subtitle: "Buy them out or give them back", chevron: true, leading: { MBIconWell(icon: .wrench) })
                }
                .buttonStyle(MBRowButtonStyle())
                .accessibilityIdentifier("mk-sell-leases")
            }
            if working.count > 0, let first = working.companyIDs.first {
                Button { store.push(.ops(first, OpsPart.equipment.rawValue), here: true) } label: {
                    MBRow(title: "\(working.count) more are at work", subtitle: SellWords.atWork(working.companyNames), chevron: true, leading: { MBIconWell(icon: .storefront) })
                }
                .buttonStyle(MBRowButtonStyle())
                .accessibilityIdentifier("mk-sell-working")
            }
        }
    }
}

struct TradeSellPickerPage<Editor: View>: View {
    var start: SellTab = .machines
    var seeForSale: () -> Void
    @ViewBuilder var editor: (TradeSellTarget) -> Editor
    @State private var tab: SellTab?
    @State private var chosen: TradeSellTarget?
    @State private var leases = false
    @Environment(GameStore.self) private var store

    var body: some View {
        MBTaskPage(title: "What do you want to sell?") {
            TradeSellPicker(tab: Binding(get: { tab ?? start }, set: { (t: SellTab) in tab = t }), choose: { (t: TradeSellTarget) in chosen = t },
                            openLeases: { leases = true }, seeForSale: seeForSale)
        }
        .navigationDestination(item: $chosen) { (t: TradeSellTarget) in editor(t) }
        .navigationDestination(isPresented: $leases) {
            MarketLeasePage()
                .environment(store)
                .marketScreen(title: "On a lease")
                .mbPhoneStyle(PhoneApp.marketplace.look)
        }
    }
}
