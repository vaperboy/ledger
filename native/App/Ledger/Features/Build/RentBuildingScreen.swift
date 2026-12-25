import SwiftUI
import GameCore
import Countries
import Property
import Simulation

enum RentWay: String, CaseIterable, Hashable, Sendable {
    case homes = "Home by home"
    case whole = "Whole building"
}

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
    @State private var way: RentWay = .homes
    @State private var rent: Double?
    @State private var listing = false

    private var ref: AssetRef { AssetRef(kind: .building, id: buildingID) }

    var body: some View {
        page
            .onAppear { if store.engine?.rentOffer(ref) != nil || store.engine?.placeLease(ref) != nil { way = .whole } }
            .mbSheet(isPresented: $listing, title: "Let it out", detent: .page) {
                TradeListingEditor(target: .place(ref), listed: {}).environment(store)
            }
            .mbDayNightLook()
    }

    private var letsAsOne: Bool {
        guard let engine = store.engine, let building = store.buildBuildingNow(buildingID), !building.rentable else { return false }
        return engine.rentOffer(ref) == nil && engine.placeLease(ref) == nil && engine.placeLettables().contains { $0.ref == ref }
    }

    @ViewBuilder private var page: some View {
        if letsAsOne {
            MBTaskPage(title: "Let it out") {
                TradeListingEditor(target: .place(ref), listed: { dismiss() }).environment(store)
            }
        } else {
            VStack(spacing: 0) {
                BuildHeader(title: store.buildBuildingNow(buildingID).map { "Rent out the \($0.kind.title.lowercased())" } ?? "Rent it out")
                MBScroll {
                    if let engine = store.engine, let building = store.buildBuildingNow(buildingID) {
                        MBSegmented(selection: $way, items: RentWay.allCases, title: { (w: RentWay) -> String in w.rawValue }, style: .range, label: "Way to rent",
                                    identifier: { (w: RentWay) -> String in w == .homes ? "rent-homes" : "rent-whole" })
                        if way == .homes {
                            homes(engine, building)
                        } else {
                            whole(engine)
                        }
                    } else {
                        MBEmptyState.nothingYet(title: "This building is gone.")
                    }
                }
            }
            .buildPage()
        }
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
            TownTenantEntry(ref: ref)
        } else {
            BuildNote(text: BuildRefusal.notRentable.message, color: MB.caution)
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

    @ViewBuilder private func whole(_ engine: GameEngine) -> some View {
        if let lease = engine.placeLease(ref) {
            leased(lease)
        } else if let offer = engine.rentOffer(ref), let rule = engine.guestRent(building: ref) {
            offered(offer, rule)
        } else if let place = engine.placeLettables().first(where: { $0.ref == ref }) {
            VStack(spacing: 0) {
                if store.appOpen(.airStay) { BuildLine(label: "Listed in", value: "AirStay") }
                BuildLine(label: "Fair rent", value: "\(store.buildMoney(place.rentBand.referencePrice)) a month", tint: MB.gain, ruled: false)
            }
            if let block = place.block { BuildNote(text: block, color: MB.caution) }
            Button("List the whole building") { listing = true }
                .buttonStyle(BuildButtonStyle())
                .disabled(place.block != nil)
                .accessibilityIdentifier("rent-list-whole")
        } else {
            BuildNote(text: "This building cannot be listed now.", color: MB.caution)
        }
    }

    private func leased(_ lease: PlaceLeaseRead) -> some View {
        VStack(spacing: MB.Space.l) {
            VStack(spacing: 0) {
                BuildLine(label: "Rent", value: "\(store.buildMoney(lease.monthlyRent)) a month", tint: MB.gain)
                BuildLine(label: "Tenant", value: lease.tenantName)
                BuildLine(label: "Now", value: lease.endsInWeeks.map { "Ends in \(BuildText.weeks($0))" } ?? "Let", ruled: false)
            }
            if lease.endsInWeeks == nil {
                Button("End the letting") { end(lease.leaseID) }
                    .buttonStyle(BuildButtonStyle(kind: .outline))
                    .accessibilityIdentifier("rent-end")
            }
        }
    }

    private func offered(_ offer: PlaceOfferRead, _ rule: GuestRentRule) -> some View {
        VStack(spacing: MB.Space.l) {
            BuildNote(text: store.appOpen(.airStay) ? "The whole building is offered in AirStay." : "The whole building is offered for rent.")
            RentOfferControls(current: offer.monthlyRent, lowest: offer.lowestRent, rule: rule) { (value: Double) in change(offer.listingID, value) }
            Button("Withdraw the offer") { withdraw(offer.listingID) }
                .buttonStyle(BuildButtonStyle(kind: .outline))
                .accessibilityIdentifier("rent-withdraw")
        }
    }

    private func change(_ listingID: Int, _ value: Double) {
        _ = store.tradeAct("The rent was changed.", { (e: inout GameEngine) -> MarketActionResult in e.repriceMarketListing(listingID, unitPrice: value) })
    }

    private func withdraw(_ listingID: Int) {
        _ = store.tradeAct("The offer was withdrawn.", { (e: inout GameEngine) -> MarketActionResult in e.withdrawMarketListing(listingID) })
    }

    private func end(_ leaseID: Int) {
        _ = store.tradeAct("The letting is ending.", { (e: inout GameEngine) -> MarketActionResult in e.giveMarketLeaseNotice(leaseID: leaseID) })
    }

    private func apply(_ value: Double) {
        let target: AssetRef = ref
        store.buildAction("Rented to the town.", { (e: inout GameEngine) -> Result<Double, BuildRefusal> in
            e.setTownRent(building: target, rentPerUnit: value)
        }, then: { (_: Double) in dismiss() })
    }
}
