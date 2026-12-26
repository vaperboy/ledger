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

private enum OwnSituation {
    case late(PaymentContract)
    case listed(MarketListingRow)
    case works
    case home
    case business(Int)
    case rented
    case empty
}

struct BuildingFloorsPage: View {
    private let placeKey: String?
    private let wanted: Int?
    @Environment(GameStore.self) private var store
    @State private var server: BuildingServerRead?
    @State private var sheet: BuildingSheet?
    @State private var opened: Set<String> = []
    @State private var garageShown = false
    @State private var more = false
    @State private var stopping = false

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
        let key: CityKey? = placeID.flatMap(Self.town)
        return MBScroll {
            if let asset = building.map({ AssetRef(kind: .building, id: $0.id) }) ?? read?.ref {
                content(asset, building: building, read: read, placeID: placeID, key: key)
            } else {
                MBEmptyState.nothingYet(title: "You no longer own this building.")
            }
        }
        .mbScreen(title: read?.address ?? building.map { "\($0.kind.title) in \($0.district)" } ?? "Building", subtitle: "Yours")
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("building-floors")
        .task(id: placeID) {
            if let key { await CityShared.shared.load(key) }
            if let placeID, read != nil { server = await store.buildingServer(placeID) }
        }
        .mbSheet(item: $sheet, title: { (s: BuildingSheet) -> String in s.title }, detent: .page) { (s: BuildingSheet) in
            if let id = building?.id { BuildingSheetContent(buildingID: id, sheet: s) }
        }
        .navigationDestination(isPresented: $garageShown) {
            if let id = building?.id { HomeGarageScenePage(homeKey: HomeKey.building(id)) }
        }
        .navigationDestination(isPresented: $more) {
            if let key, let placeID { OwnPlaceMorePage(key: key, placeID: placeID) }
        }
    }

    private static func town(_ placeID: String) -> CityKey? {
        let parts: [String] = placeID.split(separator: ".").map(String.init)
        return parts.count > 2 ? CityKey(countryCode: parts[0], cityID: parts[1]) : nil
    }

    private func situation(_ asset: AssetRef, building: BuildBuildingRead?, read: BuildingFloorsRead?) -> OwnSituation {
        if let late = store.engine?.state.openContracts(on: asset).first(where: { $0.state == .late }) { return .late(late) }
        if let row = store.publishedListing(asset) { return .listed(row) }
        if read?.works != nil || building?.upgradeProjectID != nil { return .works }
        if let building, store.engine?.home(buildingID: building.id) != nil { return .home }
        if let company = store.engine?.state.holdings.record(asset)?.usedBy, store.engine?.state.company(company) != nil { return .business(company) }
        if building?.usage == .townTenants || building?.usage == .rentedToPlayer || (read?.monthlyIncome ?? 0) > 0 { return .rented }
        return .empty
    }

    @ViewBuilder private func content(_ asset: AssetRef, building: BuildBuildingRead?, read: BuildingFloorsRead?, placeID: String?, key: CityKey?) -> some View {
        let now: OwnSituation = situation(asset, building: building, read: read)
        VStack(alignment: .leading, spacing: MB.Space.l) {
            picture(asset, building: building, read: read)
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                Text(headline(now)).mbFace(27, 800, MB.ink, .title).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                Text(sentence(now, building: building, read: read)).mbFace(15, 500, MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier(read?.works == nil ? "building-usage" : "building-works")
            }
            PlaceFacts(facts: facts(building, read: read))
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("building-overview")
            FrozenNotice(asset: asset)
            main(now, building: building)
            rows(now, asset: asset, building: building, read: read, placeID: placeID, key: key)
            if let placeID { BuildingJobRow(placeID: placeID) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private func picture(_ asset: AssetRef, building: BuildBuildingRead?, read: BuildingFloorsRead?) -> some View {
        if let read, let art = store.ownBuildingArt(read, floors: read.floors) {
            BuildingPicture(art: art, height: 220)
        } else if let building, let art = store.buildingPicture(asset, kind: building.kind, floors: building.floors) {
            BuildingPicture(art: art, height: 220)
        } else if let building {
            TowerDrawing(floors: building.floors, look: .lit(taken: 0, total: building.floors))
        }
    }

    private func headline(_ now: OwnSituation) -> String {
        switch now {
        case .late: return "A payment is late"
        case .listed: return "Waiting for a tenant."
        case .works: return "Building work is going on."
        case .home: return "This is your home."
        case .business(let id): return "\(store.engine?.state.company(id)?.name ?? "A business") works here."
        case .rented: return "It is rented out."
        case .empty: return "It stands empty."
        }
    }

    private func sentence(_ now: OwnSituation, building: BuildBuildingRead?, read: BuildingFloorsRead?) -> String {
        if let works = read?.works { return "Building \(works.floors) floors. \(read?.weeksLeft ?? 0) weeks left." }
        switch now {
        case .late: return "Pay it, and everything works again. Until then you cannot sell, rent or build here."
        case .listed(let row):
            return "You ask \(store.buildMoney(row.unitPrice)) a month. \(TradeWords.listingLife(days: row.daysLeft, realDays: row.realDaysLeft, onServer: false).text). To sell it, take it off the list first."
        case .works: return "The building is a work site while it is upgraded."
        case .home:
            guard let building else { return "You live here." }
            return (read?.monthlyIncome ?? building.monthlyRent) > 0 ? "\(building.usage.title). Part of it earns rent." : "\(building.usage.title). It earns nothing."
        case .business: return "A business uses this building as its premises. Rent to the town is off while it does."
        case .rented:
            guard let building else { return "Somebody pays you rent here." }
            guard building.usage == .townTenants else { return "\(building.usage.title). Somebody pays you rent here." }
            return "\(building.usage.title). \(store.buildMoney(building.rentPerUnit)) a month per \(building.unitSingular), \(Figures.percent(building.occupancy, decimals: 0)) full."
        case .empty: return "Nothing earns from this building yet."
        }
    }

    private func facts(_ building: BuildBuildingRead?, read: BuildingFloorsRead?) -> [PlaceFact] {
        let income: Double = read?.monthlyIncome ?? building?.monthlyRent ?? 0
        let rent = PlaceFact(value: store.buildMoney(income), label: "rent a month")
        guard let building else {
            guard let read else { return [rent] }
            return [rent, PlaceFact(value: "\(read.floors)", label: "floors"), PlaceFact(value: "\(read.floorM2) m\u{00B2}", label: "a floor")]
        }
        let left: Double = income - costs(building)
        return [rent,
                PlaceFact(value: store.buildMoney(left), label: "left for you", note: left < 0 ? "Costs you money" : "", tint: MB.loss),
                PlaceFact(value: store.buildMoney(building.value), label: "worth now")]
    }

    private func costs(_ building: BuildBuildingRead) -> Double {
        BuildingScreen.monthlyCosts(weeklyUpkeep: building.weeklyUpkeep, insured: building.insured, premium: building.monthlyPremium)
    }

    private func isFrozen(_ building: BuildBuildingRead) -> Bool { store.engine?.frozenReason(AssetRef(kind: .building, id: building.id)) != nil }

    private var letToPlayer: Bool { ref.map { store.engine?.placeLease($0) != nil } ?? false }

    @ViewBuilder private func main(_ now: OwnSituation, building: BuildBuildingRead?) -> some View {
        switch now {
        case .late(let contract):
            button("Pay \(store.buildMoney(contract.owedNow)) now", "place-pay-late") { pay(contract) }
        case .listed(let row):
            button("Open in AirStay", "build-open-listing") { store.openApp(.airStay, request: .airStayLetting(row.id)) }
        case .works:
            if let building, store.engine?.home(buildingID: building.id) != nil {
                button("Go inside", "building-open-home") { store.openHome(buildingID: building.id) }
            } else if let project = building?.upgradeProjectID {
                button("See the work", "building-open-upgrade") { store.push(.buildProject(project)) }
            }
        case .home:
            if let building { button("Go inside", "building-open-home") { store.openHome(buildingID: building.id) } }
        case .business(let id):
            button("Go inside", "city-open-company") { store.openCompany(id) }
        case .rented:
            if let building, building.usage == .townTenants {
                button("See the rent", "building-change-rent") { store.push(.rentBuilding(building.id)) }
                    .disabled(isFrozen(building))
            } else if letToPlayer {
                button("See the rent", "premises-lease") { store.openApp(.airStay, request: .airStayLetting(0)) }
            } else {
                button("See the rent", "building-see-rent") { opened.insert("floors") }
            }
        case .empty:
            if let building {
                button("Rent it out", "building-rent") { store.push(.rentBuilding(building.id)) }
                    .disabled(isFrozen(building))
            }
        }
    }

    private func button(_ title: String, _ identifier: String, _ action: @escaping () -> Void) -> some View {
        Button(title) {
            MBHaptics.play(.tick)
            action()
        }
        .buttonStyle(BuildButtonStyle())
        .accessibilityIdentifier(identifier)
    }

    private func open(_ name: String) -> Binding<Bool> {
        Binding(get: { opened.contains(name) }, set: { (on: Bool) in if on { opened.insert(name) } else { opened.remove(name) } })
    }

    private func rows(_ now: OwnSituation, asset: AssetRef, building: BuildBuildingRead?, read: BuildingFloorsRead?, placeID: String?, key: CityKey?) -> some View {
        var listed = false
        var usedBy: Int?
        var rentsHere = false
        var rentIsMain = false
        switch now {
        case .listed: listed = true
        case .business(let id): usedBy = id
        case .empty: rentsHere = true
        case .rented: rentIsMain = true
        case .late, .works, .home: break
        }
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(store.engine?.state.openContracts(on: asset) ?? [], id: \.id) { (c: PaymentContract) in
                PlaceLinkRow(icon: .document, title: "The payments", detail: "\(store.buildMoney(c.remaining)) left to pay", identifier: "contract-row-\(c.id)") {
                    store.push(.contract(c.id))
                }
            }
            if let read {
                PlaceOpenRow(icon: .building, title: "Floors", detail: BuildText.floors(read.floors), identifier: "building-floors-row", open: open("floors")) { floors(read) }
            }
            if let building {
                if !rentIsMain && building.usage == .townTenants {
                    PlaceLinkRow(icon: .exchange, title: "The rent", detail: "Change the price or stop renting", identifier: "building-change-rent") { store.push(.rentBuilding(building.id)) }
                }
                if !rentIsMain && letToPlayer {
                    PlaceLinkRow(icon: .exchange, title: "The rent", detail: "See the lease", identifier: "premises-lease") { store.openApp(.airStay, request: .airStayLetting(0)) }
                }
                if !listed && !rentsHere && usedBy == nil && building.usage != .townTenants && building.usage != .rentedToPlayer && !isFrozen(building) {
                    PlaceLinkRow(icon: .exchange, title: "Rent it out", detail: "Set the price and who", identifier: "building-rent") { store.push(.rentBuilding(building.id)) }
                }
                if !listed && building.usage != .townTenants {
                    PlaceLinkRow(icon: .storefront, title: "Use it yourself", detail: "For one business", identifier: "building-assign") { sheet = .assign }
                }
                if usedBy != nil {
                    PlaceLinkRow(icon: .close, title: "Stop using it", detail: "The building is empty again", identifier: "building-release") { release(building) }
                }
                if let project = building.upgradeProjectID, store.engine?.home(buildingID: building.id) != nil {
                    PlaceLinkRow(icon: .wrench, title: "Extending", detail: "See the work", identifier: "building-open-upgrade") { store.push(.buildProject(project)) }
                }
            }
            bigger(building, read: read, listed: listed)
            if let read, store.engine?.showsBuildingStyles(of: read.ref) == true
                || (store.engine?.state.holdings.record(read.ref)?.usedBy != nil && !OwnedArchitectStyles.ids(country: read.country).isEmpty) {
                PlaceLinkRow(icon: .edit, title: "Change the style", identifier: "building-change-style") { store.push(.ownBuilding(read.placeID, .style)) }
            }
            if let building {
                if !listed && !isFrozen(building) {
                    PlaceLinkRow(icon: .tag, title: "Sell", detail: "In Marketplace", identifier: "building-sell") { sheet = .sellBuilding }
                }
                stopSelling(asset, placeID: placeID, key: key)
                if store.engine?.home(buildingID: building.id) != nil {
                    PlaceLinkRow(icon: .truck, title: "Garage", identifier: "city-garage") { garageShown = true }
                }
                PlaceOpenRow(icon: .shield, title: "Insurance",
                             detail: building.insured ? "Insured, \(store.buildMoney(building.monthlyPremium)) a month" : "Not insured",
                             identifier: "building-insurance", open: open("insurance")) { insurance(building) }
                if building.isProduction {
                    PlaceOpenRow(icon: .factory, title: "Production", identifier: "building-production", open: open("production")) {
                        ProductionSection(building: building, open: { (s: BuildingSheet) in sheet = s })
                    }
                }
                if building.isStorage {
                    PlaceOpenRow(icon: .building, title: "Stock", identifier: "building-stock", open: open("stock")) {
                        StockSection(building: building, open: { (s: BuildingSheet) in sheet = s })
                    }
                }
                PlaceOpenRow(icon: .info, title: "Size and costs", identifier: "building-about", open: open("about")) { about(building, asset: asset) }
            }
            if placeID != nil && key != nil {
                PlaceLinkRow(icon: .info, title: "More about this place", detail: "Good and bad points, who lives here", identifier: "city-more-place") { more = true }
            }
        }
    }

    @ViewBuilder private func bigger(_ building: BuildBuildingRead?, read: BuildingFloorsRead?, listed: Bool) -> some View {
        let extend: BuildBuildingRead? = building.flatMap { (b: BuildBuildingRead) -> BuildBuildingRead? in !listed && b.upgradeProjectID == nil && !isFrozen(b) ? b : nil }
        if extend != nil || read != nil {
            PlaceOpenRow(icon: .wrench, title: "Make it bigger", detail: "More floors or a better finish", identifier: "building-bigger", open: open("bigger")) {
                VStack(spacing: MB.Space.s) {
                    if let extend {
                        Button("Add floors, rooms or finish") { store.push(.extendBuilding(extend.id)) }
                            .buttonStyle(BuildButtonStyle(kind: .outline))
                            .accessibilityIdentifier("building-upgrade")
                    }
                    if let read {
                        Button("Knock down and rebuild") { store.push(.ownBuilding(read.placeID, .rebuild)) }
                            .buttonStyle(BuildButtonStyle(kind: .outline))
                            .accessibilityIdentifier("building-rebuild")
                    }
                }
            }
        }
    }

    @ViewBuilder private func stopSelling(_ asset: AssetRef, placeID: String?, key: CityKey?) -> some View {
        if let key, let placeID, store.cityMapSummary(key)?.read?.place(placeID)?.holder?.askPrice != nil {
            PlaceLinkRow(icon: .close, title: "Stop selling", detail: "It is offered for sale", identifier: "city-stop-selling") {
                guard !stopping else { return }
                stopping = true
                Task { @MainActor in
                    defer { stopping = false }
                    if let why = await store.cityAsk(asset, price: nil) { store.show(why, tone: "warn") }
                }
            }
        }
    }

    private func floors(_ read: BuildingFloorsRead) -> some View {
        let room: Int = read.rebuild.last.map { $0.floors - read.floors } ?? 0
        let cap: Int = read.rebuild.last?.floors ?? read.floors
        return VStack(alignment: .leading, spacing: MB.Space.xs) {
            if room > 0 { BuildNote(text: "\(room) more floors are allowed. The limit here is \(cap).") }
            ForEach(read.units.reversed()) { (unit: FloorUnitRead) in chip(unit, read: read) }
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

    private func insurance(_ building: BuildBuildingRead) -> some View {
        HStack {
            BuildNote(text: "\(store.buildMoney(building.monthlyPremium)) a month. Pays for fire and storm damage, minus a deductible.")
            Spacer(minLength: MB.Space.s)
            MBSwitch(isOn: Binding(get: { building.insured }, set: { (on: Bool) in insure(building, on) }), label: "Insured")
                .accessibilityIdentifier("building-insured")
        }
    }

    private func about(_ building: BuildBuildingRead, asset: AssetRef) -> some View {
        let wantedID: Int = building.id
        let lets: BuildingLets = store.summary("build.lets.\(wantedID)") { (e: GameEngine) -> BuildingLets in BuildingLets.make(e, buildingID: wantedID) } ?? BuildingLets()
        return VStack(alignment: .leading, spacing: MB.Space.xs) {
            BuildNote(text: "\(BuildText.floors(building.floors)), \(building.unitCountText), \(building.finishText.lowercased()) finish")
            BuildNote(text: "\(building.size.footprintText), \(building.size.heightText), \(building.size.areaText)")
            if lets.taken > 0 { BuildLine(label: "Let", value: "\(lets.taken) of \(lets.total)") }
            BuildLine(label: "Condition", value: building.conditionText, tint: building.condition < 25 ? MB.caution : MB.ink)
            BuildLine(label: building.insured ? "Upkeep and insurance" : "Upkeep", value: "\(store.buildMoney(costs(building))) a month", ruled: false)
        }
    }

    private func pay(_ contract: PaymentContract) {
        switch store.act({ (e: inout GameEngine) -> Result<Double, ContractRefusal> in e.payContract(contract.id, amount: contract.owedNow) }) {
        case .success?:
            MBHaptics.play(.outcomeGood)
            store.show("Paid.", tone: "good")
        case .failure(let refusal)?:
            MBHaptics.play(.refuse)
            store.show(refusal.message, tone: "warn")
        case nil: break
        }
    }

    private func insure(_ building: BuildBuildingRead, _ on: Bool) {
        let target = AssetRef(kind: .building, id: building.id)
        store.buildAction(on ? "Insured." : "Insurance cancelled.", { (e: inout GameEngine) -> Result<Void, BuildRefusal> in
            e.setInsured(building: target, insured: on)
        })
    }

    private func release(_ building: BuildBuildingRead) {
        let target = AssetRef(kind: .building, id: building.id)
        store.buildAction("The building is empty again.", { (e: inout GameEngine) -> Result<Void, BuildRefusal> in e.assignBusiness(building: target, businessID: nil) })
    }
}

struct OwnPlaceMorePage: View {
    var key: CityKey
    var placeID: String
    @Environment(GameStore.self) private var store

    var body: some View {
        VStack(spacing: 0) {
            PlacePageHeader(title: "More about this place", subtitle: store.cityMapSummary(key)?.read?.place(placeID)?.place.address ?? "")
            MBScroll(lazy: false) {
                CityPlaceMore(key: key, placeID: placeID, showsResidents: true)
            }
        }
        .buildPage()
        .task { await CityShared.shared.load(key) }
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
