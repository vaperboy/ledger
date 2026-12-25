import Countries
import SwiftUI
import GameCore
import Production
import Simulation

struct StockSection: View {
    var building: BuildBuildingRead
    var open: (BuildingSheet) -> Void
    @Environment(GameStore.self) private var store

    var body: some View {
        BuildSection(title: "Stock") {
            BuildFigureLine(label: "Space used", value: "\(Int(saturating: building.stockUsed.rounded())) of \(Int(saturating: building.stockCapacity.rounded()))")
            if building.stock.isEmpty {
                Text("Nothing in stock.").mbText(.body, color: MB.inkSoft)
            }
            ForEach(building.stock) { (item: BuildStockRead) in
                MBHairline()
                VStack(alignment: .leading, spacing: MB.Space.s) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(item.name).mbText(.name)
                        Spacer()
                        Text("\(item.quantity.buildQuantity) \(item.unit.title)").mbText(.rowFigure, color: MB.inkBright)
                    }
                    Text("Worth \(store.compact(item.value)). The market pays \(store.compact(item.marketPrice)) each.\(item.perishable && !building.isCold ? " Spoils without cold storage." : "")")
                        .mbText(.caption, color: item.perishable && !building.isCold ? MB.caution : MB.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: MB.Space.s) {
                        Button("Sell") { open(.sell(item.good.rawValue)) }
                            .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                            .accessibilityIdentifier("stock-sell-\(item.id)")
                        Button("Move") { open(.move(item.good.rawValue)) }
                            .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                            .accessibilityIdentifier("stock-move-\(item.id)")
                    }
                }
            }
            ForEach(store.engine?.exportsOnTheWay ?? []) { (sent: ExportShipmentRead) in
                MBHairline()
                ExportOnTheWayRow(sent: sent)
            }
            if building.isCold {
                Text("Cold storage installed. Food keeps.").mbText(.caption, color: MB.gain)
            } else {
                MBConfirmButton(title: "Add cold storage \u{00B7} \(store.compact(building.coldStorageFee))", doneTitle: "Installed") { installCold() }
                    .disabled((store.engine?.state.cash ?? 0) < building.coldStorageFee)
            }
        }
    }

    private func installCold() {
        let ref: AssetRef = building.ref
        store.buildAction("Cold storage installed.", { (e: inout GameEngine) -> Result<Double, BuildRefusal> in e.installColdStorage(building: ref) })
    }
}

struct ExportOnTheWayRow: View {
    let sent: ExportShipmentRead
    @Environment(GameStore.self) private var store

    var body: some View {
        let days: Int = sent.daysLeft(now: Date().timeIntervalSince1970)
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text("\(store.engine?.goodTitle(sent.good) ?? sent.good.rawValue) to \(sent.countryName)").mbText(.name)
                Text(days > 0 ? "Arrives in \(Figures.counted(days, "day", "days"))" : "Arriving now").mbText(.caption, color: MB.inkSoft)
            }
            Spacer()
            Text(store.compact(sent.expected)).mbText(.rowFigure, color: MB.gain)
        }
        .accessibilityElement(children: .combine)
    }
}

extension GoodUnit {
    var title: String {
        switch self {
        case .kilogram: return "kg"
        case .tonne: return "t"
        case .litre: return "l"
        case .cubicMetre: return "m\u{00B3}"
        case .metre: return "m"
        case .piece: return "pcs"
        case .buildUnit: return "units"
        case .hour: return "h"
        case .megawattHour: return "MWh"
        }
    }
}

struct SellLeftoversSheet: View {
    let buildingID: Int
    let good: GoodID
    @Environment(GameStore.self) private var store
    @Environment(\.popupClose) private var popupClose
    @State private var amount: Double?

    var body: some View {
        let item: BuildStockRead? = store.buildBuildingNow(buildingID)?.stock.first { (s: BuildStockRead) -> Bool in s.good == good }
        if let item {
            let chosen: Double = min(amount ?? item.quantity, item.quantity)
            VStack(alignment: .leading, spacing: MB.Space.l) {
                Text("Sells at the market price. The market only takes what is wanted each week.")
                    .mbText(.caption, color: MB.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(alignment: .firstTextBaseline) {
                    Text("\(chosen.buildQuantity) \(item.unit.title) of \(item.name)").mbText(.cardTitle)
                    Spacer()
                    Text(store.compact(chosen * item.marketPrice)).mbText(.rowFigure, color: MB.gain)
                }
                MBSlider(value: Binding(get: { chosen }, set: { (v: Double) in amount = v.rounded() }), range: 1...max(item.quantity.rounded(.down), 1), step: 1, marks: [], label: "Quantity to sell")
                    .accessibilityIdentifier("sell-quantity")
                SellWhereChoice(good: good, country: nil)
            }
            .mbSheetFooter {
                Button("Sell on the market") { sell(chosen, all: chosen >= item.quantity - 0.5) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                    .accessibilityIdentifier("sell-apply")
            }
        } else {
            MBEmptyState.nothingYet(title: "Nothing of this is left in stock.")
        }
    }

    private func sell(_ quantity: Double, all: Bool) {
        let ref: AssetRef = AssetRef(kind: .building, id: buildingID)
        let item: GoodID = good
        guard store.engine?.sellsAbroad(item) == true, store.engine?.bestExport(item) != nil else {
            sellHome(item, quantity: all ? nil : quantity, from: ref)
            return
        }
        Task {
            let abroad: Double = await PlayerMarketGateway.shared.sellAbroad(item, quantity: quantity, building: ref, store: store)
            let left: Double = quantity - abroad
            if left >= 0.5 {
                sellHome(item, quantity: all ? nil : left, from: ref)
            } else {
                popupClose?()
            }
        }
    }

    private func sellHome(_ item: GoodID, quantity: Double?, from ref: AssetRef) {
        store.buildAction("Sold on the market.", { (e: inout GameEngine) -> Result<Double, BuildRefusal> in
            e.sellAtMarket(good: item, quantity: quantity, building: ref)
        }, then: { (_: Double) in popupClose?() })
    }
}

struct SellWhereChoice: View {
    let good: GoodID
    let country: String?
    @Environment(GameStore.self) private var store

    var body: some View {
        let abroad: Bool = store.engine?.sellsAbroad(good) ?? true
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            MBSegmented(selection: Binding(get: { abroad }, set: { (on: Bool) in choose(on) }), items: [false, true],
                        title: { (on: Bool) -> String in on ? "Best price, also abroad" : "Home market" }, label: "Where to sell")
                .accessibilityIdentifier("sell-where")
            if abroad, let offer = store.engine?.bestExport(good, from: country) {
                Text("\(offer.countryName): \(store.unitPrice(offer.left)) left after freight and customs. Arrives in \(Figures.counted(offer.days, "day", "days")) and is paid then.")
                    .mbText(.caption, color: MB.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func choose(_ abroad: Bool) {
        let item: GoodID = good
        store.act { (e: inout GameEngine) in e.setSellsAbroad(item, abroad) }
        MBHaptics.play(.select)
    }
}

struct MoveStockSheet: View {
    let buildingID: Int
    let good: GoodID
    @Environment(GameStore.self) private var store
    @Environment(\.popupClose) private var popupClose
    @State private var amount: Double?
    @State private var targetID: Int?

    var body: some View {
        let overview: BuildOverview? = store.buildOverviewNow
        let item: BuildStockRead? = overview?.buildings.first { (b: BuildBuildingRead) -> Bool in b.id == buildingID }?.stock.first { (s: BuildStockRead) -> Bool in s.good == good }
        let targets: [BuildBuildingRead] = overview?.buildings.filter { (b: BuildBuildingRead) -> Bool in b.isStorage && b.id != buildingID } ?? []
        if let item {
            let chosen: Double = min(amount ?? item.quantity, item.quantity)
            let target: Int? = targetID ?? targets.first?.id
            VStack(alignment: .leading, spacing: MB.Space.l) {
                Text("Move goods between your factories, farms and warehouses. They keep their cost and age.")
                    .mbText(.caption, color: MB.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
                if targets.isEmpty {
                    Text("You have no other building that can store goods. Build a warehouse first.").mbText(.body, color: MB.caution).accessibilityIdentifier("build-why-not")
                }
                ForEach(targets) { (b: BuildBuildingRead) in
                    MBChoiceRow(title: "\(b.kind.title) in \(b.district)", subtitle: "\(Int(saturating: (b.stockCapacity - b.stockUsed).rounded())) space free", selected: b.id == target) { targetID = b.id }
                        .accessibilityIdentifier("move-target-\(b.id)")
                }
                Text("\(chosen.buildQuantity) \(item.unit.title) of \(item.name)").mbText(.cardTitle)
                MBSlider(value: Binding(get: { chosen }, set: { (v: Double) in amount = v.rounded() }), range: 1...max(item.quantity.rounded(.down), 1), step: 1, marks: [], label: "Quantity to move")
            }
            .mbSheetFooter {
                Button("Move it") { move(chosen, target) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                    .disabled(target == nil)
                    .accessibilityIdentifier("move-apply")
            }
        } else {
            MBEmptyState.nothingYet(title: "Nothing of this is left in stock.")
        }
    }

    private func move(_ quantity: Double, _ target: Int?) {
        guard let target else { return }
        let from: AssetRef = AssetRef(kind: .building, id: buildingID)
        let to: AssetRef = AssetRef(kind: .building, id: target)
        let item: GoodID = good
        store.buildAction("Stock moved.", { (e: inout GameEngine) -> Result<Void, BuildRefusal> in
            e.moveStock(good: item, quantity: quantity, from: from, to: to)
        }, then: { (_: Void) in popupClose?() })
    }
}
