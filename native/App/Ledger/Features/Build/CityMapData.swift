import Foundation
import Observation
import GameCore
import Countries
import Property
import Simulation
import Businesses

struct CityKey: Hashable, Sendable {
    var countryCode: String
    var cityID: String

    var text: String { countryCode + "." + cityID }
}

@MainActor @Observable final class CityShared {
    static let shared = CityShared()

    struct Town: Equatable, Sendable {
        var browse: CityBrowseRead
        var records: CityRecordsRead?
    }

    private(set) var towns: [CityKey: Town] = [:]
    private(set) var revision = 0
    private(set) var trouble: [CityKey: String] = [:]
    static let offline = "No internet: you only see your own places."
    private var registered = false
    var onBrowse: ((CityKey, [CityHolder]) -> Void)?
    var newsAt: Date?
    var service: any CityService = OnlineBackend.shared

    func town(_ key: CityKey) -> Town? { towns[key] }

    func load(_ key: CityKey) async {
        do {
            let browse = try await service.cityBrowse(country: key.countryCode, city: key.cityID)
            let records = try? await service.cityRecords(country: key.countryCode, city: key.cityID)
            let next = Town(browse: browse, records: records)
            trouble[key] = nil
            if towns[key] != next {
                towns[key] = next
                revision &+= 1
            }
            onBrowse?(key, browse.cityHolders)
        } catch {
            if !Task.isCancelled {
                let why: OnlineError? = error as? OnlineError
                trouble[key] = why == .notAvailable ? why?.errorDescription ?? Self.offline : Self.offline
            }
            if towns.removeValue(forKey: key) != nil { revision &+= 1 }
        }
    }

    func shareLooks(_ key: CityKey, _ store: GameStore) async {
        guard let read = store.cityMapSummary(key)?.read, let changed = store.engine?.cityLookShares(in: read) else { return }
        for (place, look) in changed.sorted(by: { $0.key < $1.key }).prefix(10) { try? await service.cityLook(place: place, look: look) }
    }

    func register(_ store: GameStore) async {
        guard !registered, let companies = store.engine?.cityRegistrationCompanies(), !companies.isEmpty else { return }
        guard let answer = try? await service.cityRegister(companies: companies) else { return }
        registered = true
        let placements = answer.placements ?? []
        if !placements.isEmpty { store.act { (e: inout GameEngine) in e.applyCityPlacements(placements) } }
    }
}

struct CityMapSummary: ScreenSummary {
    var read: CityMapRead?
    var currency: Currency
    var month: Int = 1
    var shared = false

    static func make(_ e: GameEngine, key: CityKey, town: CityShared.Town?) -> CityMapSummary {
        let read: CityMapRead? = e.cityMap(cityID: key.cityID, countryCode: key.countryCode, holders: town?.browse.cityHolders ?? [],
                                           openBlocks: town?.browse.openBlocks ?? [:], taxPercent: town?.browse.taxPercent ?? [:], demandMille: town?.browse.demandMille ?? [:])
        return CityMapSummary(read: read, currency: e.homeCurrency, month: GameCalendar.month(week: e.state.week), shared: town != nil)
    }
}

@MainActor enum CitySceneSerial {
    private static var last = 0

    static func next() -> Int {
        last += 1
        return last
    }
}

struct CitySceneStamp: Equatable, Sendable {
    var name: String
    var week: Int
    var read: CityMapRead
}

struct CitySceneJob: Sendable {
    var stamp: CitySceneStamp
    var engine: GameEngine
    var filter: CityMapFilter
    var need: CityPlaceNeed?
    var hour: Int
    var month: Int
    var currency: Currency
    var layer: CityLayer? = nil
    var quiet = false
    var flips: [String: HomeFlip] = [:]
    var marks: [CityLandmarkMark] = []
    var added: [CityAddition] = []
    var traffic: [String: Int] = [:]
    var bare = false

    func build(serial: Int) -> CityMapScene {
        let e: GameEngine = engine
        let money: Currency = currency
        let chosen: CityMapFilter = filter
        let wanted: CityPlaceNeed? = need
        let shown: CityLayer? = layer
        let renovated: [String: HomeFlip] = flips
        let quick: Bool = bare
        let asked: Bool = chosen != .all || wanted != nil
        let wear: [String: Double] = renovated.mapValues { PlaceLooks.wear(HomeFlipStage.of($0)) }
        var scene = CityMapScene(places: stamp.read.places, filtering: asked || shown == .free,
                            matches: { (p: CityPlaceRead) -> Bool in CityMapText.keeps(p, filter: chosen, need: wanted) && (shown != .free || p.status == .free) },
                            price: { (p: CityPlaceRead) -> String in
                                renovated[p.id].map { (flip: HomeFlip) -> String in "Your house, " + HomeFlipStage.of(flip).rawValue.lowercased() }
                                    ?? CityMapText.tag(p, currency: money)
                            },
                            light: CityMapLight.at(hour: hour, month: month), serial: serial,
                            art: { (p: CityPlaceRead, slot: ArtSlot) -> ArtShape? in quick ? nil : CityMapPictures.art(p, slot: slot, engine: e, flips: wear) },
                            sign: { (p: CityPlaceRead) -> String? in CityMapPictures.sign(p, engine: e) }, layer: shown,
                            life: quick ? nil : CityMapLife.make(e, places: stamp.read.places, hour: hour, quiet: quiet), added: added, money: e.state.cash,
                            dress: { (p: CityPlaceRead) -> CityLotDress? in
                                if quick { return nil }
                                let pieces: [PremisesLookItem] = e.plotDressing(placeID: p.id, area: p.place.area)
                                return CityLotDress(lawn: pieces.first { $0.slot == .lawn }?.id ?? "", pieces: pieces)
                            }, searching: asked, owns: CityMapOwn.places(e, in: stamp.read))
        scene.bare = quick
        let built: [CityLandmarkMark] = marks
        scene.sites = scene.sites.map { (site: CityMapSite) -> CityMapSite in CityLandmarkDressing.dressed(site, built, composer: .bundled) }
        let items: [String: CityMapItem] = Dictionary(scene.items.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        scene.tags = (quick ? [] : e.cityMapTags(in: stamp.read, layer: shown))
            .compactMap { (tag: CityMapTagRead) -> CityMapTag? in
                items[tag.placeID].map { (item: CityMapItem) -> CityMapTag in
                    CityMapTag(at: scene.spot(item), text: tag.text, tone: tag.tone)
                }
            }
        if shown == .traffic { scene.traffic = RoadLines.make(levels: traffic, places: stamp.read.places, items: scene.items, roads: scene.roads) }
        scene.overview = CityMapOverview.draw(scene)
        scene.wash = CityMapWash.picture(scene)
        return scene
    }
}

extension CityMapOwn {
    static func places(_ e: GameEngine, in read: CityMapRead) -> [String: CityMapOwn] {
        let shops: [String: CityVanMark] = CityVanTrips.marks(e)
        let home: String? = e.homes().first { $0.isMain }?.buildingRef.flatMap { e.state.cityPlaceID(of: $0) }
        var found: [String: CityMapOwn] = [:]
        for place in read.places where place.status == .mine {
            if place.id == home { found[place.id] = .home }
            else if let shop = shops[place.id] { found[place.id] = .business(shop) }
            else if e.state.cityRecord(placeID: place.id)?.ref.kind == .plot { found[place.id] = .site }
            else if place.holder?.tenure != .lease { found[place.id] = .place }
        }
        return found
    }
}

@MainActor enum CitySceneKeep {
    private static var held: [String: (stamp: CitySceneStamp, scene: CityMapScene)] = [:]

    static func scene(_ key: CityKey) -> CityMapScene? { held[key.text]?.scene }

    static func drawn(_ read: CityPlaceRead) -> ArtShape? {
        guard let made = scene(CityKey(countryCode: read.countryCode, cityID: read.cityID)), let at = made.index[read.id] else { return nil }
        return made.items[at].art
    }

    static func art(_ read: CityPlaceRead, engine: GameEngine) -> ArtShape? {
        drawn(read) ?? CityMapPictures.art(read, slot: ArtSlot(side: CityPlan.footprint(read.place.side)), engine: engine)
    }

    private static var running: [String: Task<CityMapScene, Never>] = [:]
    static let citiesKept = 2

    static func early(_ key: CityKey, job: CitySceneJob) async -> CityMapScene? {
        if let first = running[key.text] { return await first.value }
        var quick: CitySceneJob = job
        quick.bare = true
        let serial: Int = CitySceneSerial.next()
        return await Task.detached(priority: .userInitiated) { quick.build(serial: serial) }.value
    }

    static func settle(_ key: CityKey) async {
        while let current = running[key.text] {
            _ = await current.value
            if running[key.text] == current { running[key.text] = nil }
        }
    }

    static func refresh(_ key: CityKey, job: CitySceneJob) async -> CityMapScene? {
        await settle(key)
        if let last = held[key.text], last.stamp == job.stamp { return last.scene }
        if Task.isCancelled { return nil }
        let serial: Int = CitySceneSerial.next()
        let work: Task<CityMapScene, Never> = Task.detached(priority: .userInitiated) { job.build(serial: serial) }
        running[key.text] = work
        let made: CityMapScene = await work.value
        if (held[key.text]?.scene.serial ?? 0) < serial {
            held[key.text] = (stamp: job.stamp, scene: made)
            while held.count > citiesKept, let oldest = held.min(by: { $0.value.scene.serial < $1.value.scene.serial })?.key { held[oldest] = nil }
        }
        if running[key.text] == work { running[key.text] = nil }
        return Task.isCancelled ? nil : made
    }
}

extension GameStore {
    func cityKey(_ cityID: String) -> CityKey {
        guard let state = engine?.state else { return CityKey(countryCode: "", cityID: cityID) }
        let city: String = cityID.isEmpty ? state.player.cityID : cityID
        let code: String = state.companies.first { $0.cityID == city }?.countryCode ?? state.homeCountryCode
        return CityKey(countryCode: code, cityID: city)
    }

    func cityMapSummary(_ key: CityKey, live: Bool = true) -> CityMapSummary? {
        let town: CityShared.Town? = CityShared.shared.town(key)
        return summary("city.map.\(key.text)", stamp: "\(CityShared.shared.revision)", live: live) { (e: GameEngine) -> CityMapSummary in
            CityMapSummary.make(e, key: key, town: town)
        }
    }

    func cityMapShown(_ key: CityKey, live: Bool) -> CityMapSummary? {
        let town: CityShared.Town? = CityShared.shared.town(key)
        return laterSummary("city.map.\(key.text)", stamp: "\(CityShared.shared.revision)", live: live) { (e: GameEngine) -> CityMapSummary in
            CityMapSummary.make(e, key: key, town: town)
        }
    }

    func cityMapReady(_ key: CityKey) async -> CityMapSummary? {
        let town: CityShared.Town? = CityShared.shared.town(key)
        return await readySummary("city.map.\(key.text)", stamp: "\(CityShared.shared.revision)") { (e: GameEngine) -> CityMapSummary in
            CityMapSummary.make(e, key: key, town: town)
        }
    }

    func cityMapKept(_ key: CityKey) -> CityMapSummary? { keptSummaries["city.map.\(key.text)"] as? CityMapSummary }

    func prepareMapScreens() {
        guard let e = engine else { return }
        let towns: [String: CityTownState] = CityShared.shared.states
        let stamp: String = "\(CityShared.shared.revision)"
        prepare("build.root", stamp: stamp) { (held: GameEngine) -> BuildRootSummary in BuildRootSummary.make(held, towns: towns) }
        let key: CityKey = cityKey(e.state.player.cityID)
        let town: CityShared.Town? = CityShared.shared.town(key)
        prepare("city.map.\(key.text)", stamp: stamp) { (held: GameEngine) -> CityMapSummary in CityMapSummary.make(held, key: key, town: town) }
    }

    func citySceneJob(_ key: CityKey, summary held: CityMapSummary, filter: CityMapFilter, need: CityPlaceNeed?, hour: Int, layer: CityLayer? = nil) -> CitySceneJob? {
        guard let engine, let read = held.read else { return nil }
        let needText: String = need.map { "\($0.companyID ?? 0).\($0.trade ?? "").\($0.use ?? "")" } ?? "-"
        let quiet: Bool = CityMapLife.underLoad
        let flips: [String: HomeFlip] = CityFlips.shared.placed(key: key, homeCity: engine.state.player.cityID, places: read.places)
        let name = "city.scene.\(key.text).\(CityShared.shared.revision).\(filter.rawValue).\(needText).\(hour).\(layer?.rawValue ?? "-").\(quiet).\(CityFlips.shared.revision).\(LandmarkShelf.shared.stamp(key)).\(RoadStore.shared.revision)"
        let added: [CityAddition] = engine.cityAdditions(key.text)
        let stamp = CitySceneStamp(name: added.reduce(name) { $0 + ".\($1.id)" }, week: engine.state.week, read: read)
        return CitySceneJob(stamp: stamp, engine: engine, filter: filter, need: need, hour: hour, month: held.month, currency: held.currency, layer: layer,
                            quiet: quiet, flips: flips, marks: LandmarkShelf.shared.marks(key), added: added,
                            traffic: RoadStore.shared.levels(key))
    }
}

struct CityLegendWord: Equatable, Sendable {
    enum Look: Equatable, Sendable { case good, plain, bad, outline }

    var look: Look
    var text: String

    init(_ look: Look, _ text: String) {
        self.look = look
        self.text = text
    }
}

enum CityMapText {
    static func layer(_ layer: CityLayer) -> String {
        switch layer {
        case .customers: return "Customers"
        case .prices: return "Prices"
        case .traffic: return "Traffic"
        case .noise: return "Noise"
        case .free: return "Free"
        }
    }

    static func headline(_ layer: CityLayer) -> String? {
        switch layer {
        case .customers: return "Who walks past, today"
        case .noise: return "Noise and smoke now"
        case .traffic: return "Traffic now"
        case .prices: return "What places cost here"
        case .free: return "What is free right now"
        }
    }

    static func legend(_ layer: CityLayer) -> String? {
        switch layer {
        case .customers: return "Green: many pass by. No colour: some. Red: few."
        case .prices: return "Green: cheap for this city. No colour: usual. Red: dear."
        case .noise: return "Green: quiet. No colour: some noise. Red: loud."
        case .traffic: return nil
        case .free: return "Green: free and you can pay. Outline: free. No colour: taken."
        }
    }

    static func key(_ layer: CityLayer) -> [CityLegendWord] {
        switch layer {
        case .customers: return [CityLegendWord(.good, "Many pass by"), CityLegendWord(.plain, "Some"), CityLegendWord(.bad, "Few")]
        case .prices: return [CityLegendWord(.good, "Cheap"), CityLegendWord(.plain, "Usual"), CityLegendWord(.bad, "Dear")]
        case .noise: return [CityLegendWord(.good, "Quiet"), CityLegendWord(.plain, "Some noise"), CityLegendWord(.bad, "Loud")]
        case .traffic: return []
        case .free: return [CityLegendWord(.good, "You can pay"), CityLegendWord(.outline, "Free"), CityLegendWord(.plain, "Taken")]
        }
    }

    static func vans(_ out: Int, week: Int) -> String {
        if week == 0 && out == 0 { return "No vans out now. Vans drive when a supplier delivers to you." }
        let trips: Int = max(week, out)
        let said: String = trips == 1 ? "1 delivery this game week" : "\(trips) deliveries this game week"
        return out == 0 ? "No vans out now. " + said : said + ", \(out) on the road now"
    }

    static func line(_ choice: CityMapChoice, day: String, vans: Int, week: Int = 0, traffic: Bool) -> String {
        if choice.mode == .vans { return CityMapText.vans(vans, week: week) }
        if choice.layer == .traffic && !traffic { return day }
        return choice.layer.flatMap(headline) ?? day
    }

    static func keeps(_ read: CityPlaceRead, filter: CityMapFilter, need: CityPlaceNeed?) -> Bool {
        filter.keeps(read) && (need?.keeps(read) ?? true)
    }

    static func title(_ filter: CityMapFilter) -> String {
        switch filter {
        case .all: return "All"
        case .freePlots: return "Free plots"
        case .freeBuildings: return "Free buildings"
        case .mine: return "Mine"
        case .forRent: return "For rent"
        case .forSale: return "For sale"
        }
    }

    static func empty(_ filter: CityMapFilter) -> String {
        switch filter {
        case .all: return "There are no places here."
        case .freePlots: return "No plot is free here right now."
        case .freeBuildings: return "No building is free here right now."
        case .mine: return "You hold nothing in this city yet."
        case .forRent: return "Nothing is for rent here right now."
        case .forSale: return "No one is selling here right now. Free places can be bought from the city."
        }
    }

    static func kind(_ kind: CityPlaceKind) -> String {
        switch kind {
        case .emptyPlot: return "Empty plot"
        case .shopBuilding: return "Shop building"
        case .office: return "Office"
        case .warehouse: return "Warehouse"
        case .farm: return "Farm"
        case .forest: return "Forest"
        case .house: return "House"
        }
    }

    static func size(_ read: CityPlaceRead) -> String {
        read.place.floorM2 > 0 ? "\(read.place.floorM2) m\u{00B2} floor space" : "\(read.place.landM2) m\u{00B2} of land"
    }

    static func bought(_ read: CityPlaceRead) -> Bool { read.offer?.isSale ?? (read.place.floorM2 == 0 || read.place.kind == .house) }

    static func cost(_ read: CityPlaceRead) -> Double { Double(read.offer?.price ?? (bought(read) ? read.price : read.monthlyRent)) }

    static func tag(_ read: CityPlaceRead, currency: Currency) -> String {
        if read.offer == nil && read.status != .free { return "" }
        let money: String = currency.compact(cost(read))
        return bought(read) ? "Buy " + money : "Rent " + money + " a month"
    }

    static func state(_ read: CityPlaceRead) -> String {
        switch read.status {
        case .mine: return read.holder?.tenure == .lease ? "Yours, rented" : "Yours"
        case .free:
            if read.place.floorM2 == 0 { return "Free plot" }
            if read.place.kind != .house { return "Empty. Rent it from the city" }
            let people: Int = read.place.residents()
            if people == 0 { return "Free, the city sells it" }
            return "The city owns it. " + (people == 1 ? "1 person rents here" : "\(people) people rent here")
        case .taken:
            if let offer = read.offer { return (offer.isSale ? "For sale by " : "For rent from ") + offer.landlord }
            let owner: String = read.holder?.name ?? "A player"
            return [owner, read.holder?.company].compactMap { $0 }.joined(separator: ", ")
        }
    }

    static func figure(_ read: CityPlaceRead, currency: Currency, paid: Double? = nil) -> String {
        if let offer = read.offer { return currency.compact(Double(offer.price)) + (offer.isSale ? "" : " a month") }
        if let ask = read.holder?.askPrice, read.status == .taken { return currency.compact(Double(ask)) }
        switch read.status {
        case .mine:
            if read.holder?.tenure == .lease, let paid, paid > 0 { return currency.compact(paid) + " a month" }
            return "Yours"
        case .taken: return "Taken"
        case .free:
            if read.place.floorM2 == 0 || read.place.kind == .house { return currency.compact(Double(read.price)) }
            return currency.compact(Double(read.monthlyRent)) + " a month"
        }
    }
}
