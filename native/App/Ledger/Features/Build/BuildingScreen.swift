import Countries
import SwiftUI
import GameCore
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

struct PremisesPlace: Equatable {
    var item: PropertyItemRead
    var district: String
    var city: String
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

struct BuildingScreen: View {
    let buildingID: Int
    @Environment(GameStore.self) private var store
    @State private var sheet: BuildingSheet?

    private var ref: AssetRef { AssetRef(kind: .building, id: buildingID) }
    private var isFrozen: Bool { store.engine?.frozenReason(ref) != nil }

    var body: some View {
        let building: BuildBuildingRead? = store.buildBuildingNow(buildingID)
        let place: PremisesPlace? = building == nil ? premises : nil
        if place != nil, let spot = store.cityKey(of: ref) {
            CityPlaceScreen(countryCode: spot.key.countryCode, cityID: spot.key.cityID, placeID: spot.placeID)
        } else {
            page(building, place: place)
        }
    }

    private func page(_ building: BuildBuildingRead?, place: PremisesPlace?) -> some View {
        VStack(spacing: 0) {
            if place == nil { BuildHeader(title: building.map { "\($0.kind.title) in \($0.district)" } ?? "Building") }
            MBScroll {
                if let building {
                    if store.engine?.home(buildingID: buildingID) != nil {
                        Button("Open my home") { store.openHome(buildingID: buildingID) }
                            .buttonStyle(BuildButtonStyle())
                            .accessibilityIdentifier("building-open-home")
                    }
                    content(building)
                } else if let place {
                    PremisesPlacePage(place: place)
                } else {
                    MBEmptyState.nothingYet(title: "You no longer own this building.")
                }
            }
        }
        .buildPage(print: place == nil)
        .mbDayNightLook(if: place != nil)
        .mbSheet(item: $sheet, title: { (s: BuildingSheet) -> String in s.title }, detent: .page) { (s: BuildingSheet) in
            BuildingSheetContent(buildingID: buildingID, sheet: s)
        }
    }

    private var premises: PremisesPlace? {
        let wanted: AssetRef = ref
        let map: PropertyMapRead? = store.engine?.propertyMap()
        for city in map?.cities ?? [] {
            for district in city.districts {
                if let item = district.items.first(where: { $0.ref == wanted }) { return PremisesPlace(item: item, district: district.name, city: city.name) }
            }
        }
        return nil
    }

    @ViewBuilder private func content(_ building: BuildBuildingRead) -> some View {
        let wanted: Int = buildingID
        let lets: BuildingLets = store.summary("build.lets.\(wanted)") { (e: GameEngine) -> BuildingLets in BuildingLets.make(e, buildingID: wanted) } ?? BuildingLets()
        if let place = store.engine?.state.cityPlaceID(of: ref) { BuildingJobRow(placeID: place) }
        if let art = store.buildingPicture(ref, kind: building.kind, floors: building.floors) {
            BuildingPicture(art: art)
        } else {
            TowerDrawing(floors: building.floors, look: .lit(taken: lets.taken, total: lets.total))
        }
        overview(building, lets)
        FrozenNotice(asset: ref)
        ContractRowsCard(source: .asset(ref))
        if let row = store.publishedListing(ref) {
            PublishedPlaceCard(row: row)
        } else {
            actions(building)
            useCard(building)
        }
        insuranceCard(building)
        if building.isProduction { ProductionSection(building: building, open: { (s: BuildingSheet) in sheet = s }) }
        if building.isStorage { StockSection(building: building, open: { (s: BuildingSheet) in sheet = s }) }
    }

    static func monthlyCosts(weeklyUpkeep: Double, insured: Bool, premium: Double) -> Double {
        weeklyUpkeep * 52 / 12 + (insured ? premium : 0)
    }

    private func overview(_ building: BuildBuildingRead, _ lets: BuildingLets) -> some View {
        let costs: Double = Self.monthlyCosts(weeklyUpkeep: building.weeklyUpkeep, insured: building.insured, premium: building.monthlyPremium)
        return VStack(alignment: .leading, spacing: MB.Space.xs) {
            BuildNote(text: "\(BuildText.floors(building.floors)), \(building.unitCountText), \(building.finishText.lowercased()) finish")
            BuildNote(text: "\(building.size.footprintText), \(building.size.heightText), \(building.size.areaText)")
            HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                if lets.taken > 0 { Text("\(lets.taken) of \(lets.total) let").mbFace(14, 700) }
                Spacer(minLength: MB.Space.s)
                Text("Condition \(building.conditionText)").mbFace(13, 500, building.condition < 25 ? MB.caution : MB.inkSoft)
            }
            BuildLine(label: "Rent coming in", value: "\(store.buildMoney(building.monthlyRent)) a month")
            BuildLine(label: building.insured ? "Upkeep and insurance" : "Upkeep", value: "\(store.buildMoney(costs)) a month")
            BuildLine(label: "Left for you", value: "\(store.buildMoney(building.monthlyRent - costs)) a month")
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
                Button("Stop renting") { stopRent() }
                    .buttonStyle(BuildButtonStyle(kind: .outline))
                    .accessibilityIdentifier("building-stop-rent")
            case .business:
                BuildNote(text: "A business uses this building as its premises. Rent to the town is off while it does.")
                Button("Stop using it") { release() }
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
            BuildTile(icon: .exchange, title: "Rent", detail: "Set price and who", main: true, identifier: renting ? "building-change-rent" : "building-rent") { openRent() }
                .disabled(isFrozen || usedByBusiness)
            BuildTile(icon: .storefront, title: "Use it yourself", detail: "For one business", identifier: "building-assign") { sheet = .assign }
                .disabled(renting)
            if let projectID = building.upgradeProjectID {
                BuildTile(icon: .wrench, title: "Extending", detail: "See the work", identifier: "building-open-upgrade") { store.push(.buildProject(projectID)) }
            } else {
                BuildTile(icon: .wrench, title: "Extend", detail: "Floors or finish", identifier: "building-upgrade") { store.push(.extendBuilding(buildingID)) }
                    .disabled(isFrozen)
            }
            BuildTile(icon: .tag, title: "Sell", detail: "In Marketplace", identifier: "building-sell") { sheet = .sellBuilding }
                .disabled(isFrozen)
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
                MBSwitch(isOn: Binding(get: { building.insured }, set: { (on: Bool) in insure(on) }), label: "Insured")
                    .accessibilityIdentifier("building-insured")
            }
        }
    }

    private func openRent() {
        store.push(.rentBuilding(buildingID))
    }

    private func insure(_ on: Bool) {
        let target: AssetRef = ref
        store.buildAction(on ? "Insured." : "Insurance cancelled.", { (e: inout GameEngine) -> Result<Void, BuildRefusal> in
            e.setInsured(building: target, insured: on)
        })
    }

    private func stopRent() {
        let target: AssetRef = ref
        store.buildAction("No longer rented out.", { (e: inout GameEngine) -> Result<Void, BuildRefusal> in e.stopTownRent(building: target) })
    }

    private func release() {
        let target: AssetRef = ref
        store.buildAction("The building is empty again.", { (e: inout GameEngine) -> Result<Void, BuildRefusal> in e.assignBusiness(building: target, businessID: nil) })
    }
}

private enum PremisesState {
    case empty
    case listedForRent(MarketListingRow)
    case rentedOut
    case business(Int, String)
    case listedForSale(MarketListingRow)
}

struct PremisesPlacePage: View {
    var place: PremisesPlace
    @Environment(GameStore.self) private var store
    @Environment(\.dynamicTypeSize) private var type
    @State private var selling = false
    @State private var letting = false

    private var item: PropertyItemRead { place.item }
    private var spot: CityPlace? { store.engine?.cityPlace(of: item.ref) }

    private var noun: String {
        guard let spot else { return item.kind.title.lowercased() }
        switch spot.kind {
        case .shopBuilding: return "shop"
        case .emptyPlot: return "plot"
        default: return CityMapText.kind(spot.kind).lowercased()
        }
    }

    private var current: PremisesState {
        if store.engine?.placeLease(item.ref) != nil { return .rentedOut }
        if let row = store.publishedListing(item.ref) { return .listedForRent(row) }
        if let row = store.engine?.myMarketListings().first(where: { $0.assets.contains(item.ref) }) { return .listedForSale(row) }
        switch item.status {
        case .usedByBusiness(let name): return .business(store.engine?.state.holdings.record(item.ref)?.usedBy ?? 0, name)
        case .rentedOut: return .rentedOut
        default: return .empty
        }
    }

    var body: some View {
        let state: PremisesState = current
        VStack(alignment: .leading, spacing: MB.Space.m) {
            hero(state)
            headline(state)
            FrozenNotice(asset: item.ref)
            PlaceFacts(facts: facts)
                .padding(.vertical, MB.Space.s)
                .overlay(alignment: .top) { MBHairline() }
                .overlay(alignment: .bottom) { MBHairline() }
            rentLine
            actions(state)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbSheet(isPresented: $letting, title: "Let out a place", detent: .page) {
            TradeListingEditor(target: .place(item.ref), listed: {}).environment(store)
        }
        .mbSheet(isPresented: $selling, title: "Sell the building", detent: .page) {
            TradeListingEditor(target: .property(item.ref), listed: {}).environment(store)
        }
    }

    private func hero(_ state: PremisesState) -> some View {
        PlaceHero(title: "Your \(noun)", subtitle: "\(spot?.address ?? item.title), \(place.city)") {
            PlaceArtLayer(key: .asset(item.ref)) {
                MBIconView(.storefront, size: MB.Icon.l, color: MB.inkSoft).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .overlay(alignment: .top) { tag(state).padding(.top, MB.Space.touch + MB.Space.xl) }
        }
    }

    @ViewBuilder private func tag(_ state: PremisesState) -> some View {
        switch state {
        case .listedForRent(let row): priceTag("For rent", store.buildMoney(row.unitPrice))
        case .listedForSale(let row): priceTag("For sale", store.buildMoney(row.unitPrice))
        case .empty, .rentedOut, .business: EmptyView()
        }
    }

    private func priceTag(_ title: String, _ price: String) -> some View {
        HStack(spacing: MB.Space.s) {
            Text(title).mbFace(14, 700, MB.ink)
            Text(price).mbFace(14, 800, MB.gain, .figure)
        }
        .padding(.horizontal, MB.Space.m)
        .padding(.vertical, MB.Space.s)
        .background(Capsule().fill(MB.well))
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func headline(_ state: PremisesState) -> some View {
        switch state {
        case .empty:
            PlaceHeadline(title: "Your \(noun) is empty.", sentence: "It earns nothing until somebody rents it.")
        case .listedForRent(let row):
            PlaceHeadline(title: "Waiting for a tenant.", sentence: "You ask \(store.buildMoney(row.unitPrice)) a month. \(life(row)).")
        case .rentedOut:
            PlaceHeadline(title: "Your \(noun) is rented out.", sentence: "Somebody works here now, and pays you every month.")
        case .business(let id, let name):
            HStack(spacing: MB.Space.m) {
                if let e = store.engine, let company = e.state.company(id) {
                    let look: BusinessLook = BusinessLook.of(e, company)
                    LogoTile(logoID: look.logo, tradeID: company.type, hue: look.banner, mark: "", size: 48)
                }
                PlaceHeadline(title: "\(name) works here.", sentence: "You own the \(noun), so it pays no rent.")
            }
        case .listedForSale(let row):
            PlaceHeadline(title: "Your \(noun) is for sale.", sentence: "You ask \(store.buildMoney(row.unitPrice))\(against(row)).")
        }
    }

    private func life(_ row: MarketListingRow) -> String {
        TradeWords.listingLife(days: row.daysLeft, realDays: row.realDaysLeft, onServer: false).text
    }

    private func against(_ row: MarketListingRow) -> String {
        guard row.referencePrice > 0 else { return "" }
        let percent: Int = Int(((row.unitPrice / row.referencePrice - 1) * 100).rounded())
        if percent == 0 { return ", the market price" }
        return ", \(Figures.percentPoints(Double(abs(percent)), decimals: 0)) \(percent > 0 ? "above" : "below") the market"
    }

    private var facts: [PlaceFact] {
        var out: [PlaceFact] = [PlaceFact(value: place.district, label: "the district")]
        if item.sizeM2 > 0 { out.append(PlaceFact(value: BuildText.size(item.sizeM2), label: "floor space")) }
        out.append(PlaceFact(value: store.buildMoney(item.value), label: "worth now"))
        return out
    }

    private var rentLine: some View {
        HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
            Text("Rent coming in a month").mbFace(15, 500, MB.inkSoft)
            Spacer(minLength: MB.Space.s)
            Text(store.buildMoney(item.monthlyRent)).mbFace(16, 800, item.monthlyRent > 0 ? MB.gain : MB.ink, .figure)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func actions(_ state: PremisesState) -> some View {
        switch state {
        case .empty:
            if type.isAccessibilitySize {
                VStack(spacing: MB.Space.s) { letAndSell }
            } else {
                HStack(spacing: MB.Space.s) { letAndSell }
            }
        case .listedForRent(let row):
            main("Open it in AirStay", "build-open-listing") { store.openApp(.airStay, request: .airStayLetting(row.id)) }
            hint("Want to sell it? Take it off the rent list in AirStay first.")
        case .rentedOut:
            main("See the lease", "premises-lease") { store.openApp(.airStay, request: .airStayLetting(0)) }
            hint("You can sell it when the lease is over.")
        case .business(let id, let name):
            main("Open \(name)", "premises-open-business") { store.openCompany(id) }
            hint("To let it out or sell it, move \(name) out first.")
        case .listedForSale(let row):
            main("Open My listings", "premises-listings") { store.openApp(.marketplace, tab: .buy, request: .marketMode(.mine)) }
            hint("\(life(row)). Renew it or take it down there.")
        }
    }

    @ViewBuilder private var letAndSell: some View {
        let frozen: Bool = store.engine?.frozenReason(item.ref) != nil
        Button("Let it out") { letting = true }
            .buttonStyle(BuildButtonStyle())
            .disabled(frozen)
            .accessibilityIdentifier("premises-let")
        Button("Sell it") { selling = true }
            .buttonStyle(BuildButtonStyle(kind: .outline))
            .disabled(frozen)
            .accessibilityIdentifier("premises-sell")
    }

    private func main(_ title: String, _ identifier: String, action: @escaping () -> Void) -> some View {
        Button(title) {
            MBHaptics.play(.tick)
            action()
        }
        .buttonStyle(BuildButtonStyle())
        .accessibilityIdentifier(identifier)
    }

    private func hint(_ text: String) -> some View {
        Text(text).mbFace(13, 500, MB.inkSoft).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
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
