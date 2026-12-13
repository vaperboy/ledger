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
                VStack(alignment: .leading, spacing: MB.Space.s) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(item.name).mbText(.name)
                        Spacer()
                        Text("\(item.quantity.buildQuantity) \(item.unit.title)").mbText(.rowFigure, color: MB.inkBright)
                    }
                    Text("Worth \(store.short(item.value)). The town pays \(store.short(item.townPrice)) each for leftovers.\(item.perishable && !building.isCold ? " Spoils without cold storage." : "")")
                        .mbText(.caption, color: item.perishable && !building.isCold ? MB.caution : MB.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: MB.Space.s) {
                        Button("Sell leftovers") { open(.sell(item.good.rawValue)) }
                            .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                            .accessibilityIdentifier("stock-sell-\(item.id)")
                        if store.levelOpen(.suppliers) {
                            Button("Sell goods") { open(.sellGoods(item.good.rawValue)) }
                                .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                                .accessibilityIdentifier("stock-sellgoods-\(item.id)")
                        }
                        Button("Move") { open(.move(item.good.rawValue)) }
                            .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                            .accessibilityIdentifier("stock-move-\(item.id)")
                    }
                }
                .padding(.vertical, MB.Space.xs)
            }
            if building.isCold {
                Text("Cold storage installed. Food keeps.").mbText(.caption, color: MB.gain)
            } else {
                MBHoldButton(title: "Hold to add cold storage \u{00B7} \(store.short(building.coldStorageFee))", doneTitle: "Installed") { installCold() }
                    .disabled((store.engine?.state.cash ?? 0) < building.coldStorageFee)
            }
        }
    }

    private func installCold() {
        let ref: AssetRef = building.ref
        store.buildAction("Cold storage installed.", { (e: inout GameEngine) -> Result<Double, BuildRefusal> in e.installColdStorage(building: ref) })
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
        let item: BuildStockRead? = store.engine?.buildBuilding(buildingID)?.stock.first { (s: BuildStockRead) -> Bool in s.good == good }
        if let item {
            let chosen: Double = min(amount ?? item.quantity, item.quantity)
            VStack(alignment: .leading, spacing: MB.Space.l) {
                Text("The town buys leftovers at 40 percent of the normal price. Better prices come from selling to other players.")
                    .mbText(.caption, color: MB.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(alignment: .firstTextBaseline) {
                    Text("\(chosen.buildQuantity) \(item.unit.title) of \(item.name)").mbText(.cardTitle)
                    Spacer()
                    Text(store.short(chosen * item.townPrice)).mbText(.rowFigure, color: MB.gain)
                }
                MBSlider(value: Binding(get: { chosen }, set: { (v: Double) in amount = v.rounded() }), range: 1...max(item.quantity.rounded(.down), 1), step: 1, marks: [], label: "Quantity to sell")
                    .accessibilityIdentifier("sell-quantity")
            }
            .mbSheetFooter {
                Button("Sell to the town") { sell(chosen, all: chosen >= item.quantity - 0.5) }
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
        store.buildAction("Sold to the town.", { (e: inout GameEngine) -> Result<Double, BuildRefusal> in
            e.sellLeftoversToTown(building: ref, good: item, quantity: all ? nil : quantity)
        }, then: { (_: Double) in popupClose?() })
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
        let overview: BuildOverview? = store.engine?.buildOverview()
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

struct SellGoodsSheet: View {
    let buildingID: Int
    let good: GoodID
    @Environment(GameStore.self) private var store
    @Environment(\.popupClose) private var popupClose
    @State private var amount: Double?
    @State private var packPrice: Double?

    var body: some View {
        let ref: AssetRef = AssetRef(kind: .building, id: buildingID)
        let item: BuildStockRead? = store.engine?.buildBuilding(buildingID)?.stock.first { (s: BuildStockRead) -> Bool in s.good == good }
        let prices: SupplierSellPrices? = store.engine?.supplierSellPrices(good: good, building: ref)
        if let item, let prices {
            let chosen: Double = min(amount ?? item.quantity.rounded(.down), item.quantity.rounded(.down))
            let perPack: Double = Double(prices.packUnits)
            let shown: Double = min(max(packPrice ?? prices.reference * perPack, prices.low * perPack), prices.high * perPack)
            let word = SupplierWords.priceWord(price: shown / perPack, reference: prices.reference)
            VStack(alignment: .leading, spacing: MB.Space.l) {
                HStack(spacing: MB.Space.m) {
                    SupplierGoodPicture(good: good, name: item.name)
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text(item.name).mbText(.name)
                        Text("\(item.quantity.buildQuantity) \(item.unit.title) in stock").mbText(.caption, color: MB.inkSoft)
                    }
                    Spacer(minLength: MB.Space.s)
                    MBStatusPill(text: word.text, state: word.state)
                }
                Text("Price per \(prices.packName)").mbText(.overline, color: MB.inkFaint)
                Text(store.short(shown)).mbText(.cardFigure)
                MBSlider(value: Binding(get: { shown }, set: { (v: Double) in packPrice = (v * 100).rounded() / 100 }), range: (prices.low * perPack)...(prices.high * perPack),
                         step: max(0.01, (prices.reference * perPack) / 100), marks: [MBSliderMark(value: prices.reference * perPack, label: "Market")], label: "Price")
                    .accessibilityIdentifier("sellgoods-price")
                Text("\(Int(chosen)) \(item.unit.title) to sell").mbText(.cardTitle)
                MBSlider(value: Binding(get: { chosen }, set: { (v: Double) in amount = v.rounded() }), range: 1...max(item.quantity.rounded(.down), 2), step: 1, marks: [], label: "Quantity")
                    .accessibilityIdentifier("sellgoods-quantity")
            }
            .mbSheetFooter {
                Button("Put on sale") { sell(Int(chosen), shown / perPack, ref) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                    .accessibilityIdentifier("sellgoods-apply")
            }
        } else {
            MBEmptyState.nothingYet(title: "Nothing of this is left in stock.")
        }
    }

    private func sell(_ quantity: Int, _ unitPrice: Double, _ ref: AssetRef) {
        let item: GoodID = good
        let result: MarketActionResult? = store.act { (e: inout GameEngine) -> MarketActionResult in e.sellGoodsAsSupplier(good: item, quantity: quantity, unitPrice: unitPrice, from: ref) }
        if case .refused(let why)? = result {
            store.show(why, tone: "warn")
        } else {
            store.show("On sale.", tone: "good")
            popupClose?()
        }
    }
}
