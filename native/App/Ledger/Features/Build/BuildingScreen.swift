import Countries
import SwiftUI
import GameCore
import Property
import Production
import Simulation

enum BuildingSheet: Identifiable, Equatable {
    case rent, assign, upgrade, recipe
    case line(Int)
    case sell(String)
    case move(String)

    var id: String {
        switch self {
        case .rent: return "rent"
        case .assign: return "assign"
        case .upgrade: return "upgrade"
        case .recipe: return "recipe"
        case .line(let id): return "line-\(id)"
        case .sell(let good): return "sell-\(good)"
        case .move(let good): return "move-\(good)"
        }
    }

    var title: String {
        switch self {
        case .rent: return "Rent to the town"
        case .assign: return "Use in a business"
        case .upgrade: return "Upgrade"
        case .recipe: return "Start a production line"
        case .line: return "Production line"
        case .sell: return "Sell leftovers"
        case .move: return "Move stock"
        }
    }
}

struct BuildingScreen: View {
    let buildingID: Int
    @Environment(GameStore.self) private var store
    @State private var sheet: BuildingSheet?

    var body: some View {
        let building: BuildBuildingRead? = store.engine?.buildBuilding(buildingID)
        MBScroll {
            if let building {
                content(building)
            } else {
                MBEmptyState.nothingYet(title: "You no longer own this building.")
            }
        }
        .mbScreen(title: building.map { $0.kind.title } ?? "Building", subtitle: building.map { "\($0.district), \($0.cityName)" } ?? "")
        .mbSheet(item: $sheet, title: { (s: BuildingSheet) -> String in s.title }, detent: .full) { (s: BuildingSheet) in
            BuildingSheetContent(buildingID: buildingID, sheet: s)
        }
    }

    private var isFrozen: Bool { store.engine?.frozenReason(AssetRef(kind: .building, id: buildingID)) != nil }

    private func content(_ building: BuildBuildingRead) -> some View {
        VStack(spacing: MB.Space.l) {
            overviewCard(building)
            FrozenNotice(asset: AssetRef(kind: .building, id: buildingID))
            ContractRowsCard(source: .asset(AssetRef(kind: .building, id: buildingID)))
            useCard(building)
            insuranceCard(building)
            upgradeCard(building)
            if building.isProduction { ProductionSection(building: building, open: { (s: BuildingSheet) in sheet = s }) }
            if building.isStorage { StockSection(building: building, open: { (s: BuildingSheet) in sheet = s }) }
        }
    }

    private func overviewCard(_ building: BuildBuildingRead) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(alignment: .firstTextBaseline) {
                Text(store.compact(building.value)).mbText(.heroFigure, color: MB.inkBright)
                Spacer()
                Text("worth now").mbText(.caption, color: MB.inkSoft)
            }
            MBProgressBar(fraction: building.condition / 100, tint: building.condition < 25 ? MB.caution : MB.brass, height: 8)
            HStack {
                Text("Condition \(building.conditionText)").mbText(.caption, color: building.condition < 25 ? MB.caution : MB.inkSoft)
                Spacer()
                Text("Upkeep \(store.compact(building.weeklyUpkeep)) a week").mbText(.caption, color: MB.inkSoft)
            }
            Text("Upkeep is paid every week and keeps the condition up. A run-down building earns less rent and is worth less.").mbText(.micro, color: MB.inkFaint).fixedSize(horizontal: false, vertical: true)
            BuildFigureLine(label: "Size", value: "\(building.floors) \(building.floors == 1 ? "floor" : "floors") on \(Int(saturating: building.sizeM2.rounded())) m\u{00B2}")
            BuildFigureLine(label: "Finish", value: building.luxury == 1 ? "Basic" : (building.luxury == 2 ? "Comfort" : "Luxury"))
            BuildFigureLine(label: "Room for", value: building.unitCountText)
        }
        .padding(MB.Space.l)
        .mbGlassPanel(radius: MB.Radius.card)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("building-overview")
    }

    @ViewBuilder private func useCard(_ building: BuildBuildingRead) -> some View {
        BuildSection(title: "Use") {
            Text(building.usage.title).mbText(.cardTitle).accessibilityIdentifier("building-usage")
            switch building.usage {
            case .townTenants:
                BuildFigureLine(label: "Rent per \(building.unitSingular)", value: "\(store.compact(building.rentPerUnit)) a month")
                BuildFigureLine(label: "Fair rent here", value: store.compact(building.fairRentPerUnit))
                BuildFigureLine(label: "Occupancy", value: "\(Figures.percent(building.occupancy, decimals: 0))")
                BuildFigureLine(label: "Rent coming in", value: "\(store.compact(building.monthlyRent)) a month", tint: MB.gain)
                Button("Change the rent") { sheet = .rent }
                    .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                    .disabled(isFrozen)
                    .accessibilityIdentifier("building-change-rent")
                Button("Stop renting") { stopRent() }
                    .buttonStyle(MBQuietButtonStyle(role: .cancel))
                    .accessibilityIdentifier("building-stop-rent")
            case .business:
                Text("A business uses this building as its premises. Rent to the town is off while it does.").mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                Button("Change business") { sheet = .assign }
                    .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                    .accessibilityIdentifier("building-assign")
                Button("Stop using it") { release() }
                    .buttonStyle(MBQuietButtonStyle(role: .cancel))
                    .accessibilityIdentifier("building-release")
            case .empty, .livedIn, .rentedToPlayer:
                Text("Nothing earns from this building yet. Let a business of yours work here, or rent it to the town.").mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                Button("Use in a business") { sheet = .assign }
                    .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                    .accessibilityIdentifier("building-assign")
                if building.rentable {
                    Button("Rent to the town") { sheet = .rent }
                        .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                        .disabled(isFrozen)
                        .accessibilityIdentifier("building-rent")
                } else {
                    Text(BuildRefusal.notRentable.message).mbText(.caption, color: MB.inkFaint)
                }
            }
        }
    }

    private func insuranceCard(_ building: BuildBuildingRead) -> some View {
        BuildSection(title: "Insurance") {
            HStack {
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(building.insured ? "Insured" : "Not insured").mbText(.name)
                    Text("\(store.compact(building.monthlyPremium)) a month. Pays for fire and storm damage, minus a deductible.").mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: MB.Space.s)
                MBSwitch(isOn: Binding(get: { building.insured }, set: { (on: Bool) in insure(on) }), label: "Insured")
                    .accessibilityIdentifier("building-insured")
            }
        }
    }

    @ViewBuilder private func upgradeCard(_ building: BuildBuildingRead) -> some View {
        BuildSection(title: "Upgrade") {
            if let projectID = building.upgradeProjectID {
                Text("An upgrade is being built.").mbText(.body, color: MB.inkSoft)
                Button("Open the upgrade") { store.push(.buildProject(projectID)) }
                    .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                    .accessibilityIdentifier("building-open-upgrade")
            } else {
                Text("Add floors or rooms, or raise the finish. The building is a work site while it is upgraded.").mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                Button("Upgrade") { sheet = .upgrade }
                    .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                    .disabled(isFrozen)
                    .accessibilityIdentifier("building-upgrade")
            }
        }
    }

    private func insure(_ on: Bool) {
        let ref: AssetRef = AssetRef(kind: .building, id: buildingID)
        store.buildAction(on ? "Insured." : "Insurance cancelled.", { (e: inout GameEngine) -> Result<Void, BuildRefusal> in
            e.setInsured(building: ref, insured: on)
        })
    }

    private func stopRent() {
        let ref: AssetRef = AssetRef(kind: .building, id: buildingID)
        store.buildAction("No longer rented out.", { (e: inout GameEngine) -> Result<Void, BuildRefusal> in e.stopTownRent(building: ref) })
    }

    private func release() {
        let ref: AssetRef = AssetRef(kind: .building, id: buildingID)
        store.buildAction("The building is empty again.", { (e: inout GameEngine) -> Result<Void, BuildRefusal> in e.assignBusiness(building: ref, businessID: nil) })
    }
}

struct BuildingSheetContent: View {
    let buildingID: Int
    let sheet: BuildingSheet

    var body: some View {
        switch sheet {
        case .rent: RentSheet(buildingID: buildingID)
        case .assign: AssignBusinessSheet(buildingID: buildingID)
        case .upgrade: UpgradeSheet(buildingID: buildingID)
        case .recipe: RecipeSheet(buildingID: buildingID)
        case .line(let id): LineSheet(buildingID: buildingID, lineID: id)
        case .sell(let good): SellLeftoversSheet(buildingID: buildingID, good: GoodID(rawValue: good))
        case .move(let good): MoveStockSheet(buildingID: buildingID, good: GoodID(rawValue: good))
        }
    }
}
