import SwiftUI
import GameCore
import Countries
import Property
import Simulation

struct CityPlaceChoice: Hashable, Sendable {
    var placeID: String
    var countryCode: String
    var cityID: String
    var address: String
    var monthlyRent: Int
    var price: Int
}

struct CityMapEntry: Equatable {
    static let refreshGap: TimeInterval = 60

    private(set) var aimed: CityKey?
    private var fetched: String?
    private var fetchedAt: Date = .distantPast

    mutating func aims(_ key: CityKey) -> Bool {
        if aimed == key { return false }
        aimed = key
        return true
    }

    mutating func fetches(_ stamp: String, now: Date = Date()) -> Bool {
        if fetched == stamp && now.timeIntervalSince(fetchedAt) < Self.refreshGap { return false }
        fetched = stamp
        fetchedAt = now
        return true
    }

    mutating func interrupted() { fetched = nil }
}

struct CityMapHome {
    var city: String
    var day: String
    var pickCity: () -> Void
    var property: BuildRootSummary
    var crew: () -> Void = {}
    var focused: [OfferedPlace] = []
    var openLate: (LatePage) -> Void = { _ in }
    var showHeadStart: (String) -> Void = { _ in }
}

enum CityMapOpening {
    static func key(_ city: String) -> String { "map.last." + city }

    static func place(last: String?, home: String?, mine: [String]) -> String? {
        if let last, mine.contains(last) { return last }
        if let home, mine.contains(home) { return home }
        return mine.first
    }
}

struct CityListTrip: Equatable {
    private(set) var listed = false
    var position: String?
    private var kept: String?
    private var comesBack = false

    mutating func opened() {
        kept = position
        comesBack = true
        listed = false
    }

    mutating func closed() {
        guard comesBack else { return }
        comesBack = false
        position = kept
        listed = true
    }

    mutating func leftForTheMap() { comesBack = false }

    mutating func flip() {
        comesBack = false
        listed.toggle()
    }

    mutating func shown() { listed = false }
}

enum CityCardSwipe {
    static func closes(from start: CGPoint, by move: CGSize, fits: Bool) -> Bool {
        if start.x < 40 && move.width > 70 && abs(move.height) < move.width { return true }
        return fits && move.height > 70 && abs(move.width) < move.height
    }
}

struct CityMapView: View {
    var key: CityKey
    var need: CityPlaceNeed? = nil
    var choose: ((CityPlaceChoice) -> Void)? = nil
    var topInset: CGFloat = 0
    var focus: String? = nil
    var home: CityMapHome? = nil
    @State private var headerHeight: CGFloat = 0
    @State private var headerFoot: CGFloat = 0
    @Environment(GameStore.self) private var store
    @Environment(\.mbTabActive) private var tabActive
    @Environment(OnlineSession.self) private var online: OnlineSession?
    @State private var choice = CityMapChoice()
    @State private var open: CityMapOpen?
    @State private var query = ""
    @State private var roadPage: RoadPage?
    @State private var trip = CityListTrip()
    @State private var more = false
    @State private var morePart: CityMorePart?
    @State private var looked = false
    @State private var seen: CityMapSeen?
    @State private var selection: String?
    @State private var aim = CityMapAim()
    @State private var entry = CityMapEntry()
    @State private var drawn: CityMapScene?
    @State private var drawnKey: CityKey?
    @State private var lastView: (key: CityKey, image: UIImage)?
    @State private var live: CityKey?
    @State private var centres: [CityCentreRow] = []
    @State private var vanTrip: String?

    private var listed: Bool { trip.listed }

    var body: some View {
        let hour: Int = Calendar.current.component(.hour, from: Date())
        let held: CityMapSummary? = store.cityMapShown(key, live: tabActive)
        let prepares: Bool = tabActive || (drawnKey != key && CitySceneKeep.scene(key) == nil)
        let job: CitySceneJob? = prepares ? held.flatMap {
            store.citySceneJob(key, summary: $0, show: choice.show, seller: choice.seller, need: need, hour: hour, layer: choice.layer)
        } : nil
        let vans: [CityVan] = choice.vans && !listed ? onTheRoad(hour: hour) : []
        loading(stage(held, vans: vans))
        .task(id: job?.stamp) {
            guard let job else { return }
            if drawnKey != key && CitySceneKeep.scene(key) == nil, let early = await CitySceneKeep.early(key, job: job), !Task.isCancelled, drawnKey != key { present(early) }
            await CitySceneKeep.settle(key)
            if let kept = CitySceneKeep.scene(key), drawnKey != key || kept.serial > (drawn?.serial ?? 0), !Task.isCancelled { present(kept) }
            if drawnKey == key, drawn?.bare == false { try? await Task.sleep(nanoseconds: 250_000_000) }
            guard !Task.isCancelled, let made = await CitySceneKeep.refresh(key, job: job) else { return }
            present(made)
        }
    }

    private func stage(_ held: CityMapSummary?, vans: [CityVan]) -> some View {
        ZStack(alignment: .top) {
            CityMapGlass.ground.ignoresSafeArea()
            if let scene = drawn ?? CitySceneKeep.scene(key) {
                if listed, let held {
                    CityPlaceList(summary: held, choice: choice, need: need, top: headerHeight, position: $trip.position, seeAll: { (places: CityMapChoice.Places) in choice.pick(places) }) { (id: String) in
                        trip.opened()
                        show(id)
                    }
                } else {
                    CityMapSurface(scene: scene, selection: selection, aim: aim, pins: pins(scene, held), vans: vans, marks: vans.isEmpty ? [:] : vanMarks, ring: walkRing, around: ownStore, keeps: key,
                                   mode: choice.mode, band: headerFoot, pick: { (id: String?) in pick(id) }, ready: { live = key }, seen: { (now: CityMapSeen) in seen = now })
                        .accessibilityLabel("City map")
                        .ignoresSafeArea()
                    if live != key, let lastView, lastView.key == key {
                        savedView(lastView.image)
                            .transition(.opacity)
                    }
                }
            } else if let lastView, lastView.key == key {
                savedView(lastView.image)
            } else {
                MBSkeletonCard(kind: .strip)
                    .padding(MB.Space.page)
                    .frame(maxHeight: .infinity)
            }
            header(held)
                .onGeometryChange(for: CGFloat.self) { (g: GeometryProxy) -> CGFloat in g.size.height } action: { (now: CGFloat) in headerHeight = now }
                .onGeometryChange(for: CGFloat.self) { (g: GeometryProxy) -> CGFloat in g.frame(in: .global).maxY } action: { (now: CGFloat) in headerFoot = now }
            if let held {
                foot(held, vans: vans.count)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                if more, let home {
                    CityMorePage(city: home.city, key: key, summary: held,
                                 openLate: home.openLate, fly: { (id: String) in more = false; show(id) }, part: $morePart, back: { more = false })
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(MBMotion.fade, value: live)
        .background { Color(cgColor: CityMapTones.colour(CityMapTones.ground)).ignoresSafeArea() }
        .mbPhoneStyle(MBAppLook.land)
        .mbLive(topics: [.city(key.text)], screen: .other) { await CityShared.shared.load(key) }
    }

    private func loading<Content: View>(_ content: Content) -> some View {
        content
        .task(id: "last." + key.text) {
            let wanted: CityKey = key
            let image: UIImage? = await Task.detached(priority: .userInitiated) { CityMapLastView.load(wanted) }.value
            if let image { lastView = (wanted, image) }
        }
        .task(id: listed) { if choose == nil { store.mapShown = !listed } }
        .navigationDestination(item: $roadPage) { (page: RoadPage) in RoadPageView(page: page, key: key) }
        .closesOnRetap(of: .build) { roadPage = nil }
        .closesOnRetap(of: .build) {
            open = nil
            more = false
            morePart = nil
        }
        .task(id: "roads." + key.text) { await RoadStore.shared.load(key, store: store) }
        .task(id: "near." + key.text) {
            let now: Double = Date().timeIntervalSince1970
            if store.engine?.dueCityUseChanges(now: now).isEmpty == false { store.act { (e: inout GameEngine) in e.finishCityUseChanges(now: now) } }
            guard choose == nil, let online, online.isSignedIn else { return }
            await CityNeighbours.shared.load(key, service: online.service)
        }
        .task(id: "centres." + key.text) {
            centres = []
            if case .loaded(let city) = await store.sharedBuildCity(key, cached: true) { centres = city.centres }
        }
        .task(id: "flips." + key.text) {
            guard let online, online.isSignedIn else { return }
            await CityFlips.shared.load(country: key.countryCode, service: online.service)
        }
        .task(id: key) {
            _ = await store.cityMapReady(key)
            if Task.isCancelled { return }
            if entry.aims(key) {
                selection = focus ?? selection
                aim = CityMapAim(placeID: focus ?? openingPlace(), serial: aim.serial + 1, fresh: true,
                                 height: open == .places ? CityMapAim.abovePanel : CityMapAim.middle)
            }
            store.act { (e: inout GameEngine) in e.settleCity() }
            guard entry.fetches(fetchStamp) else { return }
            defer { if Task.isCancelled { entry.interrupted() } }
            await CityShared.shared.load(key)
            if CityShared.shared.town(key) != nil {
                await CityShared.shared.register(store)
                await store.cityRelink(key)
                await CityShared.shared.shareLooks(key, store)
                await store.loadCityStreet(key)
                await store.syncCentreTenancies()
            }
        }
        .task(id: key) {
            if let online { await CityServicesModel.shared.loadMap(key, online: online) }
        }
        .onChange(of: focus) { _, new in
            if let new { show(new) }
        }
        .onChange(of: open) { _, now in
            if now != .ask { query = "" }
        }
    }

    private func savedView(_ image: UIImage) -> some View {
        Color.clear
            .overlay { Image(uiImage: image).resizable().scaledToFill() }
            .clipped()
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private func present(_ scene: CityMapScene) {
        let moved: Bool = drawnKey != nil && drawnKey != key
        drawn = scene
        drawnKey = key
        if moved { aim = CityMapAim(placeID: focus ?? openingPlace(), serial: aim.serial + 1, fresh: true) }
    }

    private var walkRing: Double? {
        guard let selection, let place = store.cityMapSummary(key)?.read?.place(selection), place.place.floorM2 > 0, place.place.kind != .house else { return nil }
        return Double(CityNeighbourhood.walkMetres()) / Double(CityPlace.cellM2).squareRoot()
    }

    private var ownStore: String? {
        guard let company = need?.companyID else { return nil }
        return store.engine?.cityPlaceID(ofCompany: company)
    }

    private var fetchStamp: String {
        let own: [String] = store.cityMapKept(key)?.read?.places.filter { $0.status == .mine }.map(\.id).sorted() ?? []
        let week: Int = store.engine?.state.week ?? 0
        return key.text + "." + String(week) + "." + own.joined(separator: ",")
    }

    private func pins(_ scene: CityMapScene, _ summary: CityMapSummary?) -> [CityJobPin] {
        let jobsOnly: Bool = choice.places == .jobs
        let plain: Bool = choice.places == nil
        var jobs: [CityJobPin] = jobsOnly || plain ? CityJobPin.pins(CityServicesModel.shared.jobs[key] ?? []) : []
        if plain, let held = summary?.read {
            let flips: [String: HomeFlip] = CityFlips.shared.placed(key: key, homeCity: store.engine?.state.player.cityID ?? "", places: held.places)
            let marked = Set(jobs.map(\.placeID))
            jobs += CityJobPin.runDownPins(flips.filter { HomeFlipStage.of($0.value) == .worn && !marked.contains($0.key) }.map(\.key))
        }
        guard plain else { return jobs }
        let shared: CityNeighbours = CityNeighbours.shared
        let town = Set(shared.contests.map(\.mine).filter { scene.centre($0) != nil })
        let near: [CityJobPin] = CityJobPin.neighbourPins(shared.contests, openings: shared.parties[key]?.near ?? [], town: town, now: Date().timeIntervalSince1970)
        let taken = Set(jobs.map(\.placeID))
        let shops: [CityJobPin] = CityJobPin.centrePins(centres)
        let extra: [CityJobPin] = (near + shops).filter { !taken.contains($0.placeID) }
        return jobs + extra
    }

    private func onTheRoad(hour: Int) -> [CityVan] {
        guard LaterFeatures.offers(.deliveryVans) else { return [] }
        let country: String = key.countryCode
        let city: String = key.cityID
        let held: CityVanTrips? = store.summary("map.vans." + key.text, live: tabActive) { (e: GameEngine) -> CityVanTrips in
            CityVanTrips(trips: e.deliveryTrips(countryCode: country, cityID: city), marks: CityVanTrips.marks(e))
        }
        return held?.vans(minute: hour * 60 + Calendar.current.component(.minute, from: Date())) ?? []
    }

    private var weekTrips: Int {
        LaterFeatures.offers(.deliveryVans) ? store.engine?.deliveryTrips(countryCode: key.countryCode, cityID: key.cityID).count ?? 0 : 0
    }

    private var vanMarks: [String: CityVanMark] {
        let held: CityVanTrips? = store.summary("map.vans." + key.text, live: false) { (e: GameEngine) -> CityVanTrips in
            CityVanTrips(trips: [], marks: CityVanTrips.marks(e))
        }
        return held?.marks ?? [:]
    }

    private var news: Int { CityNeighbours.shared.newsCount(key) }

    private func line(_ held: CityMapSummary?) -> String {
        let places: [CityPlaceRead] = held?.read?.places ?? []
        let mine: Int = places.filter { $0.status == .mine }.count
        if listed {
            let others: Int = places.filter { $0.shows(.rent) || $0.shows(.buy) }.count
            return "\(CityMapText.mineCount(mine)). \(others) more to rent or buy."
        }
        let day: String = home?.day ?? ""
        if selection != nil { return CityMapText.dayLine(day, "") }
        return CityMapText.dayLine(day, CityMapText.line(choice, mine: mine, seen: seen, best: drawn?.bestArea))
    }

    private func header(_ held: CityMapSummary?) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            if let home, choose == nil {
                HStack(alignment: .center, spacing: MB.Space.s) {
                    CityMapTitleButton(city: home.city, pick: home.pickCity)
                    Spacer(minLength: MB.Space.xs)
                    CityMyPlacesPill(marks: ownMarks, news: news, on: open == .places) {
                        selection = nil
                        vanTrip = nil
                        open = open == .places ? nil : .places
                        if open == .places { standOnMyPlace() }
                    }
                }
                let words: String = line(held)
                if !words.isEmpty { Text(words).mbFace(13, 600, CityMapGlass.ink).lineLimit(2).minimumScaleFactor(0.8).accessibilityIdentifier("city-day") }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, MB.Space.page)
        .padding(.top, topInset + MB.Space.xs)
        .padding(.bottom, MB.Space.m)
        .background {
            LinearGradient(colors: [CityMapGlass.band, CityMapGlass.band.opacity(0)], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea(edges: .top)
                .allowsHitTesting(false)
        }
    }

    private var ownMarks: [CityVanMark] {
        let held: CityMapSummary? = store.cityMapKept(key)
        let mine = Set((held?.read?.places ?? []).filter { $0.status == .mine }.map(\.id))
        return Array(vanMarks.filter { mine.contains($0.key) }.sorted { $0.key < $1.key }.map(\.value).prefix(2))
    }

    @ViewBuilder private func foot(_ held: CityMapSummary, vans: Int) -> some View {
        VStack(spacing: MB.Space.s) {
            if let trip = vanTrip {
                DeliveryVanCard(tripID: trip, countryCode: key.countryCode, cityID: key.cityID,
                                onClose: { vanTrip = nil }, onOpenCompany: choose == nil ? { (id: Int) in store.openCompany(id) } : nil)
            } else if selection != nil {
                CityBottomPanel(summary: held, selection: $selection, choose: choose, show: { (id: String) in show(id) }, dismissed: { dismissed() })
            } else {
                switch open {
                case .places?:
                    if let home {
                        CityMyPlacesCard(summary: held, key: key, city: home.city, property: home.property, crew: home.crew, focused: home.focused, news: news,
                                         fly: { (id: String) in show(id) }, openNews: { open = .news },
                                         openMore: { open = nil; morePart = nil; more = true }, close: { open = nil })
                    }
                case .news?:
                    CityNearNewsCard(key: key, read: held.read, fly: { (id: String) in show(id) }, close: { open = nil })
                case .traffic?:
                    RoadMapPanel(key: key, open: { roadPage = $0 }, close: { open = nil })
                        .padding(.horizontal, -MB.Space.s)
                case .ask?:
                    askSheet(held, vans: vans)
                    searchLine
                case .sellers?:
                    sellerCard(held)
                    searchLine
                case nil:
                    events(held)
                }
            }
        }
        .padding(.horizontal, MB.Space.s)
        .padding(.bottom, MB.Space.s)
    }

    private var searchLine: some View {
        CityMapSearchLine(choice: choice, listed: listed, typing: open == .ask, query: $query,
                          listButton: listed || choice.hasList || open == .ask || choose != nil,
                          open: {
                              selection = nil
                              open = open == .ask ? nil : .ask
                          },
                          tap: { (kind: CityMapChipRead.Kind) in tapped(kind) },
                          drop: { (kind: CityMapChipRead.Kind) in
                              switch kind {
                              case .places: choice.dropPlaces()
                              case .layer: choice.dropLayer()
                              case .vans: choice.dropVans()
                              }
                              if open == .sellers { open = nil }
                          },
                          flip: {
                              open = nil
                              trip.flip()
                          })
    }

    private func tapped(_ kind: CityMapChipRead.Kind) {
        switch kind {
        case .places:
            if choice.places == .jobs { nextJob() }
            else if choice.searching { open = open == .sellers ? nil : .sellers }
            else { open = .ask }
        case .layer: open = choice.layer == .traffic ? .traffic : .ask
        case .vans: open = .ask
        }
    }

    @ViewBuilder private func events(_ held: CityMapSummary) -> some View {
        let shared: CityNeighbours = CityNeighbours.shared
        let away: [CityChange] = shared.away(key)
        if choose != nil || listed {
            searchLine
        } else if !away.isEmpty && choice.isEmpty {
            CityAwayCard(town: key, read: held.read, changes: away, fly: { (id: String) in show(id) })
        } else if !looked && choice.isEmpty, let opening = shared.openParty(key) {
            CityMapCard(identifier: "city-party") {
                CityPartyCard(town: key, opening: opening) { shared.closedParties.insert(opening.placeID) }
            }
        } else {
            explanation(held)
            if choice.isEmpty, let taking = RoadStore.shared.openTaking(key) {
                CityLineCard(place: held.read?.place(taking.placeID), title: "The city needs your place",
                             line: "A new road. Answer before \(CityAreaText.date(taking.deadline)).", identifier: "road-taking-chip") { roadPage = .taking(taking.id) }
            } else if choice.isEmpty, let home {
                NewPlayerHeadStart(key: key, show: home.showHeadStart)
            }
            searchLine
        }
    }

    @ViewBuilder private func explanation(_ held: CityMapSummary) -> some View {
        if choice.layer == .prices {
            CityExplainCard(title: "Prices of free places", words: CityMapText.key(.prices).reversed(), note: "Red can also mean you cannot afford it. Grey houses are taken.")
        } else if let layer = choice.layer {
            CityExplainCard(title: CityMapText.headline(layer), words: CityMapText.key(layer), open: layer == .traffic ? { open = .traffic } : nil)
        } else if choice.searching {
            let found: Int = drawn?.openSpots.count ?? 0
            CityExplainCard(title: found > CityMapCalm.bundled.matchesShown ? "Prices on the \(CityMapCalm.bundled.matchesShown) cheapest" : "Prices on all \(found)",
                            line: "Green ground is \(choice.places == .rent ? "to rent" : "to buy"). Zoom in for more prices.")
        } else if choice.places == .jobs {
            CityExplainCard(title: jobCount == 1 ? "1 job for you" : "\(jobCount) jobs for you", line: "Tap Jobs again to go to the next one.")
        } else if choice.vans {
            CityExplainCard(title: "Vans", line: CityMapText.vans(onTheRoad(hour: Calendar.current.component(.hour, from: Date())).count, week: weekTrips))
        }
    }

    private func askSheet(_ held: CityMapSummary, vans: Int) -> some View {
        let places: [CityPlaceRead] = held.read?.places ?? []
        let out: Int = onTheRoad(hour: Calendar.current.component(.hour, from: Date())).count
        let found: [CityPlaceRead] = query.isEmpty ? [] : CityAskRead.found(places, query: query, names: store.engine.map { CityMapOwn.names($0) } ?? [:])
        return CityAskSheet(choice: choice, read: CityAskRead.of(places, jobs: jobCount, vans: out), query: query, results: found,
                            rentArt: art(places.first { $0.shows(.rent) }), mineArt: art(places.first { $0.status == .mine && $0.place.floorM2 > 0 }),
                            pickPlaces: { (next: CityMapChoice.Places) in
                                open = nil
                                if next == .jobs && choice.places != .jobs { nextJob() } else { choice.pick(next) }
                            },
                            pickLayer: { (layer: CityLayer) in
                                open = nil
                                choice.pick(layer)
                            },
                            pickVans: {
                                open = nil
                                choice.pickVans()
                            },
                            show: { (id: String) in show(id) }, close: { open = nil })
    }

    private func art(_ place: CityPlaceRead?) -> ArtShape? {
        guard let place else { return nil }
        if let drawn = CitySceneKeep.drawn(place) { return drawn }
        return store.memo("map.art.\(place.id).\(CityShared.shared.revision)") { CitySceneKeep.art(place, engine: $0) } ?? nil
    }

    private func sellerCard(_ held: CityMapSummary) -> some View {
        let places: [CityPlaceRead] = held.read?.places ?? []
        let show: CityShow = choice.places == .buy ? .buy : .rent
        let counts: [CitySeller: Int] = Dictionary(uniqueKeysWithValues: CitySeller.allCases.map { (seller: CitySeller) -> (CitySeller, Int) in
            (seller, places.filter { $0.shows(show, from: seller) }.count)
        })
        return CitySellerCard(title: show == .buy ? "To buy" : "To rent", counts: counts,
                              seller: Binding(get: { choice.seller }, set: { choice.seller = $0 }))
    }

    private var jobCount: Int { (CityServicesModel.shared.jobs[key] ?? []).count }

    private func nextJob() {
        let places: [String] = (CityServicesModel.shared.jobs[key] ?? []).map(\.placeID)
        choice.pickJobs()
        guard !places.isEmpty else { return }
        let after: Int = selection.flatMap { places.firstIndex(of: $0) }.map { $0 + 1 } ?? 0
        show(places[after % places.count])
    }

    private func pick(_ id: String?) {
        if id != nil { MBHaptics.play(.tick) }
        if let id, id.hasPrefix("site:") {
            LandmarkShelf.shared.tapped = String(id.dropFirst(5))
            return
        }
        if let id, id.hasPrefix("van:") {
            selection = nil
            open = nil
            vanTrip = String(id.dropFirst(4))
            return
        }
        vanTrip = nil
        open = nil
        trip.leftForTheMap()
        selection = id
        remember(id)
        if choose == nil, let id, let place = store.cityMapSummary(key)?.read?.place(id), let request = store.cityListingRequest(place) {
            store.openApp(.airStay, request: request)
        }
    }

    private func dismissed() { trip.closed() }

    private func show(_ id: String) {
        MBHaptics.play(.tick)
        trip.shown()
        open = nil
        selection = id
        remember(id)
        aim = CityMapAim(placeID: id, serial: aim.serial + 1)
    }

    private func standOnMyPlace() {
        guard let id = openingPlace() else { return }
        aim = CityMapAim(placeID: id, serial: aim.serial + 1, height: CityMapAim.abovePanel)
    }

    private func remember(_ id: String?) {
        guard choose == nil, let id, store.cityMapKept(key)?.read?.place(id)?.status == .mine else { return }
        UserDefaults.standard.set(id, forKey: CityMapOpening.key(key.text))
    }

    private func openingPlace() -> String? {
        let mine: [String] = store.cityMapKept(key)?.read?.places.filter { $0.status == .mine }.map(\.id).sorted() ?? []
        let home: String? = store.engine.flatMap { e in e.homes().first { $0.isMain }?.buildingRef.flatMap { e.state.cityPlaceID(of: $0) } }
        return CityMapOpening.place(last: UserDefaults.standard.string(forKey: CityMapOpening.key(key.text)), home: home, mine: mine)
    }
}

struct CityMapTitleButton: View {
    var city: String
    var pick: () -> Void

    var body: some View {
        Button(action: pick) {
            HStack(spacing: MB.Space.xs) {
                Text(city).mbFace(28, 800, CityMapGlass.ink, .title).lineLimit(1).minimumScaleFactor(0.55)
                MBIconView(.chevronUpChevronDown, size: MB.Icon.s, color: CityMapGlass.ink)
            }
            .frame(minHeight: MB.Space.touch, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier("build-city")
    }
}

struct CityMyPlacesPill: View {
    var marks: [CityVanMark]
    var news: Int
    var on: Bool
    var action: () -> Void

    var body: some View {
        Button {
            MBHaptics.play(.select)
            action()
        } label: {
            HStack(spacing: MB.Space.s) {
                HStack(spacing: -MB.Space.s) {
                    if marks.isEmpty { face { MBIconView(.home, size: MB.Icon.m, color: CityMapGlass.sign) } }
                    ForEach(Array(marks.enumerated()), id: \.offset) { (_: Int, mark: CityVanMark) in
                        face { LogoTile(logoID: mark.logoID, tradeID: mark.trade, hue: mark.hue, mark: mark.mark, size: 30, still: true) }
                    }
                }
                Text("My places").mbFace(14, 800, on ? CityMapGlass.dark : CityMapGlass.ink).lineLimit(1).minimumScaleFactor(0.7)
            }
            .padding(.leading, MB.Space.xs)
            .padding(.trailing, MB.Space.page)
            .frame(minHeight: MB.Space.touch)
            .background(Capsule().fill(on ? CityMapGlass.lit : CityMapGlass.dark))
            .contentShape(Capsule())
        }
        .buttonStyle(MBPressStyle())
        .overlay(alignment: .topTrailing) {
            if news > 0 { MBBadge(count: news).offset(x: MB.Space.xs, y: -MB.Space.xs) }
        }
        .accessibilityLabel(news > 0 ? "My places, \(news) new" : "My places")
        .accessibilityIdentifier("build-overview-open")
    }

    private func face<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content()
            .frame(width: 34, height: 34)
            .background(Circle().fill(CityMapGlass.card))
            .clipShape(Circle())
    }
}

enum CityMapGlass {
    static var ink: Color { Color(cgColor: CityMapTones.colour(CityMapTones.glassInk)) }
    static var fill: Color { Color(cgColor: CityMapTones.colour(CityMapTones.glass, alpha: 0.72)) }
    static var band: Color { Color(cgColor: CityMapTones.colour(CityMapTones.glass, alpha: 0.94)) }
    static var paper: Color { Color(cgColor: CityMapTones.colour(CityMapTones.paper)) }
    static var gold: Color { Color(cgColor: CityMapTones.colour(CityMapTones.lineYellow)) }
    static var sign: Color { Color(cgColor: CityMapTones.colour(CityMapTones.sign)) }
    static var lit: Color { Color(cgColor: CityMapTones.colour(CityMapTones.glassLit)) }
    static var dark: Color { Color(cgColor: CityMapTones.colour(CityMapTones.glass)) }
    static var listTop: Color { Color(cgColor: CityMapTones.colour(CityMapTones.listTop)) }
    static var card: Color { Color(cgColor: CityMapTones.colour(CityMapTones.card)) }
    static var wellFill: Color { Color(cgColor: CityMapTones.colour(CityMapTones.well)) }
    static var soft: Color { Color(cgColor: CityMapTones.colour(CityMapTones.soft)) }
    static var meadow: Color { Color(cgColor: CityMapTones.colour(CityMapTones.ground)) }
    static var go: Color { Color(cgColor: CityMapTones.colour(CityMapTones.go)) }
    static var stop: Color { Color(cgColor: CityMapTones.colour(CityMapTones.stop)) }
    static var ground: Color { meadow }
}

struct CityMapRoundButton: View {
    var icon: MBIcon
    var label: String
    var identifier: String
    var action: () -> Void

    var body: some View {
        Button {
            MBHaptics.play(.select)
            action()
        } label: {
            MBIconView(icon, size: MB.Icon.l, color: CityMapGlass.ink)
                .frame(width: MB.Space.touch, height: MB.Space.touch)
                .background(Circle().fill(CityMapGlass.band))
                .contentShape(Circle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityLabel(label)
        .accessibilityIdentifier(identifier)
    }
}

struct CityBottomPanel: View {
    static let handle: CGFloat = MB.Space.touch
    var summary: CityMapSummary
    @Binding var selection: String?
    var choose: ((CityPlaceChoice) -> Void)?
    var show: ((String) -> Void)? = nil
    var dismissed: () -> Void = {}
    @State private var tall = false
    @State private var natural: CGFloat = 0
    static let leastPeek: CGFloat = 220
    static func peek(screen: CGFloat) -> CGFloat { min(max(screen * 0.42, leastPeek), 360) }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: MBLandShape.sheet, style: .continuous)
        let most: CGFloat = UIScreen.main.bounds.height * 0.6
        let peek: CGFloat = Self.peek(screen: UIScreen.main.bounds.height)
        let height: CGFloat = natural == 0 ? peek : natural <= most ? natural : tall ? most : peek
        VStack(spacing: 0) {
            grabber
            ScrollView {
                content
                    .onGeometryChange(for: CGFloat.self) { (g: GeometryProxy) -> CGFloat in g.size.height } action: { (now: CGFloat) in natural = now }
            }
            .frame(height: height)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(shape.fill(CityMapGlass.card).mbMapShadow())
        .clipShape(shape)
        .simultaneousGesture(DragGesture(minimumDistance: 30, coordinateSpace: .global).onEnded { (drag: DragGesture.Value) in
            if CityCardSwipe.closes(from: drag.startLocation, by: drag.translation, fits: natural <= most) { close() }
        })
        .onChange(of: selection) { tall = false }
    }

    private var grabber: some View {
        Button { tall.toggle() } label: {
            Capsule()
                .fill(MB.inkSoft.opacity(0.4))
                .frame(width: 36, height: 5)
                .frame(maxWidth: .infinity, minHeight: Self.handle)
                .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .simultaneousGesture(DragGesture(minimumDistance: 12).onEnded { (drag: DragGesture.Value) in
            if drag.translation.height < -20 {
                tall = true
            } else if drag.translation.height > 20 {
                if tall {
                    tall = false
                } else {
                    selection = nil
                    dismissed()
                }
            }
        })
        .accessibilityLabel(tall ? "Show less" : "Show more")
        .accessibilityIdentifier("city-panel-grab")
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            if let id = selection, id.hasPrefix("walker|") {
                CityWalkerCard(selection: id, canOpen: choose == nil, close: { close() })
            } else if let read = summary.read, let id = selection, choose == nil,
               let job = CityServicesModel.shared.job(at: id, in: CityKey(countryCode: read.countryCode, cityID: read.cityID)) {
                CityJobMapCard(job: job, map: read.neighbourhood()) { close() }
            } else if let read = summary.read, let id = selection, let place = read.place(id) {
                CityPlacePanel(summary: summary, place: place, choose: choose, show: show, close: { close() })
            }
        }
        .padding(.horizontal, MB.Space.page)
        .padding(.bottom, MB.Space.page)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func close() {
        selection = nil
        dismissed()
    }
}
