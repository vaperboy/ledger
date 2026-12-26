import SwiftUI
import GameCore
import Countries
import Property
import Production
import Simulation

enum BuildingSheet: Identifiable, Equatable {
    case assign, recipe, sellBuilding
    case sell(String)
    case move(String)

    var id: String {
        switch self {
        case .assign: return "assign"
        case .recipe: return "recipe"
        case .sellBuilding: return "sell-building"
        case .sell(let good): return "sell-\(good)"
        case .move(let good): return "move-\(good)"
        }
    }

    var title: String {
        switch self {
        case .assign: return "Use in a business"
        case .recipe: return "Start a production line"
        case .sellBuilding: return "Sell the building"
        case .sell: return "Sell leftovers"
        case .move: return "Move stock"
        }
    }
}

struct BuildingLets: ScreenSummary {
    var taken: Int = 0
    var total: Int = 0

    static func make(_ e: GameEngine, buildingID: Int) -> BuildingLets {
        let ref = AssetRef(kind: .building, id: buildingID)
        let item: PropertyItemRead? = e.propertyMap().items.first { $0.ref == ref }
        return BuildingLets(taken: item?.unitsLet ?? 0, total: item?.units ?? 0)
    }
}

enum BuildingScreen {
    static func monthlyCosts(weeklyUpkeep: Double, insured: Bool, premium: Double) -> Double {
        weeklyUpkeep * 52 / 12 + (insured ? premium : 0)
    }
}

struct BuildingFloorsPage: View {
    private let placeKey: String?
    private let wanted: Int?
    @Environment(GameStore.self) private var store
    @State private var server: BuildingServerRead?
    @State private var sheet: BuildingSheet?

    init(placeID: String) {
        placeKey = placeID
        wanted = nil
    }

    init(buildingID: Int) {
        placeKey = nil
        wanted = buildingID
    }

    private var ref: AssetRef? {
        if let wanted { return AssetRef(kind: .building, id: wanted) }
        return placeKey.flatMap { (id: String) -> AssetRef? in store.engine?.state.cityRecord(placeID: id)?.ref }
    }

    var body: some View {
        let building: BuildBuildingRead? = ref.flatMap { (r: AssetRef) -> BuildBuildingRead? in r.kind == .building ? store.buildBuildingNow(r.id) : nil }
        if wanted != nil, building == nil, let ref, let premises = store.engine.flatMap({ PremisesPlace.find(ref, $0) }) {
            if let spot = store.cityKey(of: ref) {
                CityPlaceScreen(countryCode: spot.key.countryCode, cityID: spot.key.cityID, placeID: spot.placeID)
            } else {
                CityPlaceScreen(countryCode: "", cityID: "", placeID: "", premises: premises.item.ref)
            }
        } else {
            page(building).mbDayNightLook()
        }
    }

    private func page(_ building: BuildBuildingRead?) -> some View {
        let placeID: String? = placeKey ?? ref.flatMap { (r: AssetRef) -> String? in store.cityKey(of: r)?.placeID }
        let read: BuildingFloorsRead? = placeID.flatMap { (id: String) -> BuildingFloorsRead? in store.engine?.buildingFloors(placeID: id) }
        return MBScroll {
            if read != nil || building != nil {
                VStack(alignment: .leading, spacing: MB.Space.l) {
                    if let building, store.engine?.home(buildingID: building.id) != nil {
                        Button("Open my home") { store.openHome(buildingID: building.id) }
                            .buttonStyle(BuildButtonStyle())
                            .accessibilityIdentifier("building-open-home")
                    }
                    if let read {
                        crossSection(read)
                        if let works = read.works {
                            Text("Building \(works.floors) floors. \(read.weeksLeft) weeks left.").mbFace(13, 700, MB.ink)
                                .accessibilityIdentifier("building-works")
                        }
                        footer(read)
                    }
                    if let building {
                        manage(building, read: read)
                    } else if let read {
                        FrozenNotice(asset: read.ref)
                        ContractRowsCard(source: .asset(read.ref))
                    }
                    if let placeID { BuildingJobRow(placeID: placeID) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                MBEmptyState.nothingYet(title: "You no longer own this building.")
            }
        }
        .mbScreen(title: read?.address ?? building.map { "\($0.kind.title) in \($0.district)" } ?? "Building", subtitle: "Yours")
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("building-floors")
        .task(id: placeID) {
            if let placeID, read != nil { server = await store.buildingServer(placeID) }
        }
        .mbSheet(item: $sheet, title: { (s: BuildingSheet) -> String in s.title }, detent: .page) { (s: BuildingSheet) in
            if let id = building?.id { BuildingSheetContent(buildingID: id, sheet: s) }
        }
    }

    @ViewBuilder private func manage(_ building: BuildBuildingRead, read: BuildingFloorsRead?) -> some View {
        let asset = AssetRef(kind: .building, id: building.id)
        let wantedID: Int = building.id
        let lets: BuildingLets = store.summary("build.lets.\(wantedID)") { (e: GameEngine) -> BuildingLets in BuildingLets.make(e, buildingID: wantedID) } ?? BuildingLets()
        if read == nil {
            if let art = store.buildingPicture(asset, kind: building.kind, floors: building.floors) {
                BuildingPicture(art: art)
            } else {
                TowerDrawing(floors: building.floors, look: .lit(taken: lets.taken, total: lets.total))
            }
        }
        overview(building, lets, read: read)
        FrozenNotice(asset: asset)
        ContractRowsCard(source: .asset(asset))
        if let row = store.publishedListing(asset) {
            PublishedPlaceCard(row: row)
        } else {
            actions(building)
            letRow(building)
            useCard(building)
        }
        insuranceCard(building)
        if building.isProduction { ProductionSection(building: building, open: { (s: BuildingSheet) in sheet = s }) }
        if building.isStorage { StockSection(building: building, open: { (s: BuildingSheet) in sheet = s }) }
    }

    @ViewBuilder private func letRow(_ building: BuildBuildingRead) -> some View {
        let asset = AssetRef(kind: .building, id: building.id)
        let offered: Int? = store.engine?.rentOffer(asset)?.listingID
        let lettable: Bool = store.memo("build.lettable.\(building.id)") { (e: GameEngine) -> Bool in
            e.placeLettables().contains { (p: PlaceLettable) -> Bool in p.ref == asset && p.block == nil }
        } ?? false
        if offered != nil || lettable {
            PlaceLinkRow(icon: .exchange, title: "Let it out in AirStay", detail: "The whole building", identifier: "building-let") {
                store.openApp(.airStay, request: .airStayLetting(offered ?? AirStayLettingsPage.placeFocus(building.id)))
            }
        }
    }

    private func isFrozen(_ building: BuildBuildingRead) -> Bool { store.engine?.frozenReason(AssetRef(kind: .building, id: building.id)) != nil }

    private func overview(_ building: BuildBuildingRead, _ lets: BuildingLets, read: BuildingFloorsRead?) -> some View {
        let income: Double = read?.monthlyIncome ?? building.monthlyRent
        let costs: Double = BuildingScreen.monthlyCosts(weeklyUpkeep: building.weeklyUpkeep, insured: building.insured, premium: building.monthlyPremium)
        return VStack(alignment: .leading, spacing: MB.Space.xs) {
            BuildNote(text: "\(BuildText.floors(building.floors)), \(building.unitCountText), \(building.finishText.lowercased()) finish")
            BuildNote(text: "\(building.size.footprintText), \(building.size.heightText), \(building.size.areaText)")
            HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                if lets.taken > 0 { Text("\(lets.taken) of \(lets.total) let").mbFace(14, 700) }
                Spacer(minLength: MB.Space.s)
                Text("Condition \(building.conditionText)").mbFace(13, 500, building.condition < 25 ? MB.caution : MB.inkSoft)
            }
            if read == nil { BuildLine(label: "Rent coming in", value: "\(store.buildMoney(building.monthlyRent)) a month") }
            BuildLine(label: building.insured ? "Upkeep and insurance" : "Upkeep", value: "\(store.buildMoney(costs)) a month")
            BuildLine(label: "Left for you", value: "\(store.buildMoney(income - costs)) a month")
            BuildLine(label: "Worth now", value: store.buildMoney(building.value), ruled: false)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("building-overview")
    }

    private func useCard(_ building: BuildBuildingRead) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text(building.usage.title).mbFace(15, 700).accessibilityIdentifier("building-usage")
            switch building.usage {
            case .townTenants:
                BuildNote(text: "\(store.buildMoney(building.rentPerUnit)) a month per \(building.unitSingular), \(Figures.percent(building.occupancy, decimals: 0)) full")
                Button("Stop renting") { stopRent(building) }
                    .buttonStyle(BuildButtonStyle(kind: .outline))
                    .accessibilityIdentifier("building-stop-rent")
            case .business:
                BuildNote(text: "A business uses this building as its premises. Rent to the town is off while it does.")
                Button("Stop using it") { release(building) }
                    .buttonStyle(BuildButtonStyle(kind: .outline))
                    .accessibilityIdentifier("building-release")
            case .empty, .livedIn, .rentedToPlayer:
                BuildNote(text: "Nothing earns from this building yet.")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func actions(_ building: BuildBuildingRead) -> some View {
        let columns: [GridItem] = [GridItem(.flexible(), spacing: MB.Space.m), GridItem(.flexible(), spacing: MB.Space.m)]
        let renting: Bool = building.usage == .townTenants
        var usedByBusiness: Bool = false
        if case .business = building.usage { usedByBusiness = true }
        return LazyVGrid(columns: columns, spacing: MB.Space.m) {
            BuildTile(icon: .exchange, title: "Rent", detail: "Set price and who", main: true, identifier: renting ? "building-change-rent" : "building-rent") { store.push(.rentBuilding(building.id)) }
                .disabled(isFrozen(building) || usedByBusiness)
            BuildTile(icon: .storefront, title: "Use it yourself", detail: "For one business", identifier: "building-assign") { sheet = .assign }
                .disabled(renting)
            if let projectID = building.upgradeProjectID {
                BuildTile(icon: .wrench, title: "Extending", detail: "See the work", identifier: "building-open-upgrade") { store.push(.buildProject(projectID)) }
            } else {
                BuildTile(icon: .wrench, title: "Extend", detail: "Floors or finish", identifier: "building-upgrade") { store.push(.extendBuilding(building.id)) }
                    .disabled(isFrozen(building))
            }
            BuildTile(icon: .tag, title: "Sell", detail: "In Marketplace", identifier: "building-sell") { sheet = .sellBuilding }
                .disabled(isFrozen(building))
        }
    }

    private func insuranceCard(_ building: BuildBuildingRead) -> some View {
        BuildSection(title: "Insurance") {
            HStack {
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(building.insured ? "Insured" : "Not insured").mbFace(15, 700)
                    BuildNote(text: "\(store.buildMoney(building.monthlyPremium)) a month. Pays for fire and storm damage, minus a deductible.")
                }
                Spacer(minLength: MB.Space.s)
                MBSwitch(isOn: Binding(get: { building.insured }, set: { (on: Bool) in insure(building, on) }), label: "Insured")
                    .accessibilityIdentifier("building-insured")
            }
        }
    }

    private func crossSection(_ read: BuildingFloorsRead) -> some View {
        let room: Int = read.rebuild.last.map { $0.floors - read.floors } ?? 0
        let cap: Int = read.rebuild.last?.floors ?? read.floors
        return HStack(alignment: .top, spacing: MB.Space.m) {
            if let art = store.ownBuildingArt(read, floors: read.floors) {
                BuildingPicture(art: art, height: read.floors > 2 ? 340 : 190)
            }
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                if room > 0 {
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text("+ \(room) floors allowed").mbFace(12, 700, MB.ink)
                        Text("Limit here is \(cap)").mbFace(11, 600, MB.inkSoft)
                    }
                    .padding(MB.Space.s)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .mbCard()
                }
                ForEach(read.units.reversed()) { (unit: FloorUnitRead) in chip(unit, read: read) }
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func chip(_ unit: FloorUnitRead, read: BuildingFloorsRead) -> some View {
        let divided: Bool = read.divided.contains(unit.level)
        let offer: BuildingServerUnit? = server?.units.first { $0.level == unit.level && $0.part == unit.part }
        let name: String
        let line: String
        switch unit.holder {
        case .town:
            name = "\(OwnBuildingWords.use(unit.use)), town tenant"
            line = "\(store.buildingMoney(unit.monthlyIncome)) a month"
        case .company:
            name = unit.companyName ?? OwnBuildingWords.use(unit.use)
            line = "\(store.buildingMoney(unit.monthlyIncome)) a month"
        case .player:
            name = offer?.tenant ?? "Player tenant"
            line = "\(store.buildingMoney(unit.monthlyIncome)) a month"
        case nil:
            name = "\(OwnBuildingWords.unit(unit, divided: divided)): empty"
            line = offer?.askRent.map { "Offered at \(store.buildingMoney(Double($0)))" } ?? unit.emptyWeeks.map { "0, \($0 * 7) days" } ?? "No rent"
        }
        return Button {
            store.push(.ownBuilding(read.placeID, .floor(level: unit.level, part: unit.part)))
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                Text(name).mbFace(12, 700, MB.ink).lineLimit(1).minimumScaleFactor(0.7)
                Text(line).mbFace(11, 600, unit.holder == nil ? MB.loss : MB.inkSoft).lineLimit(1).minimumScaleFactor(0.7)
            }
            .padding(.horizontal, MB.Space.s)
            .frame(maxWidth: .infinity, minHeight: MB.Space.touch, alignment: .leading)
            .mbCard()
            .overlay(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).strokeBorder(MB.brass, lineWidth: unit.holder == nil ? MB.Stroke.rim : 0))
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier("building-floor-\(unit.id)")
    }

    private func footer(_ read: BuildingFloorsRead) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            HStack(alignment: .lastTextBaseline) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Rent coming in").mbFace(13, 500, MB.inkSoft)
                    Text(store.buildingMoney(read.monthlyIncome)).mbFace(38, 400, MB.ink, .figure).lineLimit(1).minimumScaleFactor(0.6)
                }
                Spacer(minLength: MB.Space.s)
                VStack(alignment: .trailing, spacing: 0) {
                    Text("a month").mbFace(13, 500, MB.ink)
                    Text("Tap a floor").mbFace(13, 500, MB.inkSoft)
                }
            }
            HStack(spacing: MB.Space.s) {
                if store.engine?.showsBuildingStyles(of: read.ref) == true
                    || (store.engine?.state.holdings.record(read.ref)?.usedBy != nil && !OwnedArchitectStyles.ids(country: read.country).isEmpty) {
                    Button("Change style") { store.push(.ownBuilding(read.placeID, .style)) }
                        .buttonStyle(BuildButtonStyle(kind: .outline))
                        .accessibilityIdentifier("building-change-style")
                }
                Button("Rebuild bigger") { store.push(.ownBuilding(read.placeID, .rebuild)) }
                    .buttonStyle(BuildButtonStyle())
                    .accessibilityIdentifier("building-rebuild")
            }
        }
    }

    private func insure(_ building: BuildBuildingRead, _ on: Bool) {
        let target = AssetRef(kind: .building, id: building.id)
        store.buildAction(on ? "Insured." : "Insurance cancelled.", { (e: inout GameEngine) -> Result<Void, BuildRefusal> in
            e.setInsured(building: target, insured: on)
        })
    }

    private func stopRent(_ building: BuildBuildingRead) {
        let target = AssetRef(kind: .building, id: building.id)
        store.buildAction("No longer rented out.", { (e: inout GameEngine) -> Result<Void, BuildRefusal> in e.stopTownRent(building: target) })
    }

    private func release(_ building: BuildBuildingRead) {
        let target = AssetRef(kind: .building, id: building.id)
        store.buildAction("The building is empty again.", { (e: inout GameEngine) -> Result<Void, BuildRefusal> in e.assignBusiness(building: target, businessID: nil) })
    }
}

struct BuildingSheetContent: View {
    let buildingID: Int
    let sheet: BuildingSheet
    @Environment(GameStore.self) private var store

    var body: some View {
        switch sheet {
        case .assign: AssignBusinessSheet(buildingID: buildingID)
        case .recipe: RecipeSheet(buildingID: buildingID)
        case .sellBuilding: TradeListingEditor(target: .property(AssetRef(kind: .building, id: buildingID)), listed: {}).environment(store)
        case .sell(let good): SellLeftoversSheet(buildingID: buildingID, good: GoodID(rawValue: good))
        case .move(let good): MoveStockSheet(buildingID: buildingID, good: GoodID(rawValue: good))
        }
    }
}

struct BuildTile: View {
    var icon: MBIcon
    var title: String
    var detail: String
    var main = false
    var identifier: String
    var action: () -> Void
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: MBLandShape.printCard, style: .continuous)
        let ink: Color = main ? MBPrintTone.cardInk : MB.ink
        Button {
            MBHaptics.play(.tick)
            action()
        } label: {
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                MBIconView(icon, size: MB.Icon.l, color: ink)
                Text(title).mbFace(15, 700, ink)
                Text(detail).mbFace(11, 500, ink)
            }
            .multilineTextAlignment(.leading)
            .padding(MB.Space.l)
            .frame(maxWidth: .infinity, minHeight: 92, alignment: .leading)
            .background(shape.fill(main ? MBPrintTone.card : Color.clear))
            .overlay(shape.strokeBorder(MBPrintTone.lineSoft, lineWidth: main ? 0 : MB.Stroke.hair))
            .opacity(enabled ? 1 : 0.45)
            .contentShape(shape)
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(identifier)
    }
}
