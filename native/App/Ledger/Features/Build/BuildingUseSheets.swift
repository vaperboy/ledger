import SwiftUI
import GameCore
import Property
import Simulation

struct RentSheet: View {
    let buildingID: Int
    @Environment(GameStore.self) private var store
    @Environment(\.popupClose) private var popupClose
    @State private var rent: Double?

    var body: some View {
        let engine: GameEngine? = store.engine
        let building: BuildBuildingRead? = engine?.buildBuilding(buildingID)
        if let building {
            let fair: Double = max(building.fairRentPerUnit, 1)
            let current: Double = rent ?? (building.rentPerUnit > 0 ? building.rentPerUnit : fair)
            let ref: AssetRef = AssetRef(kind: .building, id: buildingID)
            let forecast: RentForecastRead? = engine?.rentForecast(building: ref, rentPerUnit: current)
            VStack(alignment: .leading, spacing: MB.Space.l) {
                Text("The town rents \(building.units) \(building.unitLabel) here. A fair rent fills most of them. Ask more and fewer move in. Ask less and you earn less from each.")
                    .mbText(.caption, color: MB.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
                VStack(alignment: .leading, spacing: MB.Space.s) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(store.short(current)).mbText(.heroFigure, color: MB.inkBright)
                        Text("per \(building.unitSingular), a month").mbText(.caption, color: MB.inkSoft)
                    }
                    MBSlider(value: Binding(get: { current }, set: { (v: Double) in rent = v.rounded() }), range: (fair * 0.4).rounded()...(fair * 2).rounded(), step: max(1, (fair / 50).rounded()),
                             marks: [MBSliderMark(value: fair.rounded(), label: "Fair")], label: "Rent per unit")
                        .accessibilityIdentifier("rent-slider")
                }
                BuildSection(title: "Expected") {
                    BuildFigureLine(label: "Full", value: "\(Int(saturating: ((forecast?.occupancy ?? 0) * 100).rounded()))%")
                    BuildFigureLine(label: "Rent coming in", value: "\(store.short(forecast?.monthlyIncome ?? 0)) a month", tint: MB.gain)
                    Text("Tenants move in and out slowly, over several weeks.").mbText(.micro, color: MB.inkFaint)
                }
            }
            .mbSheetFooter {
                Button(building.usage == .townTenants ? "Set this rent" : "Start renting") { apply(current) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                    .accessibilityIdentifier("rent-apply")
            }
        } else {
            MBEmptyState.nothingYet(title: "This building is gone.")
        }
    }

    private func apply(_ value: Double) {
        let ref: AssetRef = AssetRef(kind: .building, id: buildingID)
        store.buildAction("Rented to the town.", { (e: inout GameEngine) -> Result<Double, BuildRefusal> in
            e.setTownRent(building: ref, rentPerUnit: value)
        }, then: { (_: Double) in popupClose?() })
    }
}

struct AssignBusinessSheet: View {
    let buildingID: Int
    @Environment(GameStore.self) private var store
    @Environment(\.popupClose) private var popupClose

    var body: some View {
        let engine: GameEngine? = store.engine
        let choices: [BuildBusinessChoice] = engine?.buildBusinessChoices() ?? []
        let current: Int? = engine?.state.businessUsing(AssetRef(kind: .building, id: buildingID))
        VStack(alignment: .leading, spacing: MB.Space.m) {
            Text("The business works from this building. It stays on Home. Only one business can use a building.")
                .mbText(.caption, color: MB.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
            if choices.isEmpty {
                MBEmptyState.nothingYet(title: "You have no business yet. Start one on Home.")
            }
            ForEach(choices) { (choice: BuildBusinessChoice) in
                MBChoiceRow(title: choice.name, subtitle: choice.id == current ? "Works here now" : "", selected: choice.id == current) { assign(choice.id) }
                    .accessibilityIdentifier("assign-business-\(choice.id)")
            }
        }
    }

    private func assign(_ businessID: Int) {
        let ref: AssetRef = AssetRef(kind: .building, id: buildingID)
        store.buildAction("The business works here now.", { (e: inout GameEngine) -> Result<Void, BuildRefusal> in
            e.assignBusiness(building: ref, businessID: businessID)
        }, then: { (_: Void) in popupClose?() })
    }
}
