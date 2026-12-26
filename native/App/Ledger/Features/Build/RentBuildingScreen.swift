import SwiftUI
import GameCore
import Countries
import Property
import Simulation

struct UnitGrid: Equatable, Sendable {
    static let mostCells = 60

    var cells: Int
    var filled: Int
    var each: Int

    init(total: Int, taken: Int) {
        let count: Int = max(total, 0)
        each = max(1, (count + Self.mostCells - 1) / Self.mostCells)
        cells = (count + each - 1) / each
        filled = count > 0 ? min(cells, Int((Double(max(taken, 0)) / Double(count) * Double(cells)).rounded())) : 0
    }
}

struct RentBuildingScreen: View {
    let buildingID: Int
    @Environment(GameStore.self) private var store
    @Environment(\.mbPalette) private var palette
    @Environment(\.dismiss) private var dismiss
    @State private var rent: Double?

    private var ref: AssetRef { AssetRef(kind: .building, id: buildingID) }

    var body: some View {
        page
            .mbDayNightLook()
    }

    private var letWhole: Bool { store.engine?.rentOffer(ref) != nil || store.engine?.placeLease(ref) != nil }

    private var page: some View {
        VStack(spacing: 0) {
            BuildHeader(title: store.buildBuildingNow(buildingID).map { "Rent out the \($0.kind.title.lowercased())" } ?? "Rent it out")
            MBScroll {
                if let engine = store.engine, let building = store.buildBuildingNow(buildingID) {
                    if building.rentable && !letWhole { homes(engine, building) }
                    Button("Let it out in AirStay") { store.openApp(.airStay, request: .airStayLetting(AirStayLettingsPage.placeFocus(buildingID))) }
                        .buttonStyle(BuildButtonStyle(kind: building.rentable && !letWhole ? .outline : .main))
                        .accessibilityIdentifier("rent-whole-airstay")
                } else {
                    MBEmptyState.nothingYet(title: "This building is gone.")
                }
            }
        }
        .buildPage()
    }

    @ViewBuilder private func homes(_ engine: GameEngine, _ building: BuildBuildingRead) -> some View {
        if building.rentable {
            let fair: Double = max(building.fairRentPerUnit, 1)
            let current: Double = rent ?? (building.rentPerUnit > 0 ? building.rentPerUnit : fair)
            let forecast: RentForecastRead? = engine.rentForecast(building: ref, rentPerUnit: current)
            let occupancy: Double = forecast?.occupancy ?? 0
            BuildNote(text: "People in town rent one \(building.unitSingular) each. \(building.unitLabel.prefix(1).uppercased() + building.unitLabel.dropFirst()) fill up over a few weeks.")
            if building.units > 1 {
                units(building, occupancy: occupancy)
            } else {
                if let art = store.buildingPicture(ref, kind: building.kind, floors: building.floors) { BuildingPicture(art: art, height: 140) }
                Text("Let about \(Figures.percent(occupancy, decimals: 0)) of the time").mbFace(15, 700)
            }
            VStack(alignment: .leading, spacing: MB.Space.s) {
                HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                    Text(store.buildMoney(current)).mbFace(29, 700, MB.ink, .figure).lineLimit(1).minimumScaleFactor(0.5)
                    Text("per \(building.unitSingular), a month").mbFace(13, 500, MB.inkSoft)
                }
                MBSlider(value: Binding(get: { current }, set: { (v: Double) in rent = v.rounded() }), range: (fair * 0.4).rounded()...(fair * 2).rounded(),
                         step: max(1, (fair / 50).rounded()), marks: [MBSliderMark(value: fair.rounded(), label: "Fair")], label: "Rent per unit")
                    .accessibilityIdentifier("rent-slider")
                HStack(spacing: MB.Space.s) {
                    Text("Cheaper, fills faster").mbFace(11, 500, MB.inkSoft)
                    Spacer(minLength: MB.Space.s)
                    Text("Dearer, more stand empty").mbFace(11, 500, MB.inkSoft).multilineTextAlignment(.trailing)
                }
            }
            VStack(spacing: 0) {
                let asked: Double = current * Double(building.units)
                let coming: Double = forecast?.monthlyIncome ?? 0
                let empty: Double = store.engine?.homeCurrency.shownDifference(asked, [coming]) ?? asked - coming
                if empty > 0 { BuildLine(label: "Empty weeks", value: "-\(store.buildMoney(empty))") }
                BuildLine(label: "Rent coming in", value: "\(store.buildMoney(forecast?.monthlyIncome ?? 0)) a month")
                BuildLine(label: "Left after upkeep", value: "\(store.buildMoney((forecast?.monthlyIncome ?? 0) - BuildingScreen.monthlyCosts(weeklyUpkeep: building.weeklyUpkeep, insured: building.insured, premium: building.monthlyPremium))) a month", ruled: false)
            }
            Button(building.usage == .townTenants ? "Set this rent" : "Start renting") { apply(current) }
                .buttonStyle(BuildButtonStyle())
                .accessibilityIdentifier("rent-apply")
            if building.usage == .townTenants {
                Button("Stop renting") { stop() }
                    .buttonStyle(BuildButtonStyle(kind: .outline))
                    .accessibilityIdentifier("building-stop-rent")
            }
            TownTenantEntry(ref: ref)
        }
    }

    private func units(_ building: BuildBuildingRead, occupancy: Double) -> some View {
        let total: Int = building.units
        let grid = UnitGrid(total: total, taken: Int((Double(total) * occupancy).rounded()))
        let columns: [GridItem] = Array(repeating: GridItem(.flexible(), spacing: MB.Space.xs), count: 6)
        return VStack(alignment: .leading, spacing: MB.Space.xs) {
            LazyVGrid(columns: columns, spacing: MB.Space.xs) {
                ForEach(0..<grid.cells, id: \.self) { (index: Int) in
                    RoundedRectangle(cornerRadius: MBLandShape.cell, style: .continuous)
                        .fill(index < grid.filled ? palette.look.accent : Color.clear)
                        .overlay(RoundedRectangle(cornerRadius: MBLandShape.cell, style: .continuous).strokeBorder(MBPrintTone.lineSoft, lineWidth: MB.Stroke.hair))
                        .aspectRatio(1.5, contentMode: .fit)
                }
            }
            Text("About \(Int((Double(total) * occupancy).rounded())) of \(building.unitCountText) let").mbFace(15, 700)
            if grid.each > 1 { Text("Each square is \(grid.each)").mbFace(11, 500, MB.inkSoft) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(building.unitCountText), about \(Figures.percent(occupancy, decimals: 0)) let at this rent")
    }

    private func stop() {
        let target: AssetRef = ref
        store.buildAction("No longer rented out.", { (e: inout GameEngine) -> Result<Void, BuildRefusal> in e.stopTownRent(building: target) }, then: { (_: Void) in dismiss() })
    }

    private func apply(_ value: Double) {
        let target: AssetRef = ref
        store.buildAction("Rented to the town.", { (e: inout GameEngine) -> Result<Double, BuildRefusal> in
            e.setTownRent(building: target, rentPerUnit: value)
        }, then: { (_: Double) in dismiss() })
    }
}
