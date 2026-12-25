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

struct CityMapView: View {
    var key: CityKey
    var need: CityPlaceNeed? = nil
    var choose: ((CityPlaceChoice) -> Void)? = nil
    var panelHeader: AnyView? = nil
    var topInset: CGFloat = 0
    var focus: String? = nil
    var title: CityMapTitle? = nil
    var idle: AnyView? = nil
    @State private var opened = false
    @State private var cameFromList = false
    @State private var listAt: String?
    @State private var openGroups: Set<String> = []
    @Environment(GameStore.self) private var store
    @Environment(\.mbTabActive) private var tabActive
    @Environment(OnlineSession.self) private var online: OnlineSession?
    @State private var filter: CityMapFilter = .all
    @State private var layer: CityLayer?
    @State private var roadPage: RoadPage?
    @State private var listed = false
    @State private var selection: String?
    @State private var aim = CityMapAim()
    @State private var entry = CityMapEntry()
    @State private var drawn: CityMapScene?
    @State private var drawnKey: CityKey?
    @State private var lastView: (key: CityKey, image: UIImage)?
    @State private var jobsOnly = false
    @State private var centres: [CityCentreRow] = []
    @State private var showsVans = false
    @State private var vanTrip: String?

    var body: some View {
        let hour: Int = Calendar.current.component(.hour, from: Date())
        let held: CityMapSummary? = store.cityMapShown(key, live: tabActive)
        let prepares: Bool = tabActive || (drawnKey != key && CitySceneKeep.scene(key) == nil)
        let job: CitySceneJob? = prepares ? held.flatMap { store.citySceneJob(key, summary: $0, filter: filter, need: need, hour: hour, layer: layer) } : nil
        let vans: [CityVan] = showsVans && !listed ? onTheRoad(hour: hour) : []
        ZStack(alignment: .top) {
            CityMapGlass.ground.ignoresSafeArea()
            if listed, let held {
                VStack(spacing: 0) {
                    CityListHeader(title: title, filter: $filter, jobsOnly: $jobsOnly, jobs: jobCount, topInset: topInset, showJob: { nextJob() }, back: { closeList() })
                    CityPlaceList(summary: held, filter: filter, need: need, position: $listAt, openGroups: $openGroups) { (id: String) in
                        cameFromList = true
                        opened = false
                        show(id)
                    }
                }
            } else if let scene = drawn ?? CitySceneKeep.scene(key) {
                CityMapSurface(scene: scene, selection: selection, aim: aim, pins: pins(scene, held), vans: vans, marks: vans.isEmpty ? [:] : vanMarks, ring: walkRing, keeps: key) { (id: String?) in pick(id) }
                    .accessibilityLabel("City map")
                    .ignoresSafeArea()
            } else if let lastView, lastView.key == key {
                Color.clear
                    .overlay { Image(uiImage: lastView.image).resizable().scaledToFill() }
                    .clipped()
                    .ignoresSafeArea()
                    .accessibilityHidden(true)
            } else {
                MBSkeletonCard(kind: .strip)
                    .padding(MB.Space.page)
                    .frame(maxHeight: .infinity)
            }
            if !listed || held == nil {
                header(vans: vans.count)
            }
            if let held, !listed {
                bottom(held)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { Color(cgColor: CityMapTones.colour(CityMapTones.ground)).ignoresSafeArea() }
        .mbPhoneStyle(MBAppLook.land)
        .mbLive(topics: [.city(key.text)], screen: .other) { await CityShared.shared.load(key) }
        .task(id: job?.stamp) {
            guard let job else { return }
            if drawnKey != key && CitySceneKeep.scene(key) == nil, let early = await CitySceneKeep.early(key, job: job), !Task.isCancelled, drawnKey != key { present(early) }
            await CitySceneKeep.settle(key)
            if let kept = CitySceneKeep.scene(key), drawnKey != key || kept.serial > (drawn?.serial ?? 0), !Task.isCancelled { present(kept) }
            if drawnKey == key, drawn?.bare == false { try? await Task.sleep(nanoseconds: 250_000_000) }
            guard !Task.isCancelled, let made = await CitySceneKeep.refresh(key, job: job) else { return }
            present(made)
        }
        .task(id: "last." + key.text) {
            let wanted: CityKey = key
            let image: UIImage? = await Task.detached(priority: .userInitiated) { CityMapLastView.load(wanted) }.value
            if let image { lastView = (wanted, image) }
        }
        .task(id: listed) { if choose == nil { store.mapShown = !listed } }
        .navigationDestination(item: $roadPage) { (page: RoadPage) in RoadPageView(page: page, key: key) }
        .closesOnRetap(of: .build) { roadPage = nil }
        .task(id: "roads." + key.text) { await RoadStore.shared.load(key, store: store) }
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
                aim = CityMapAim(placeID: focus ?? firstOwn(), serial: aim.serial + 1)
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
    }

    private func present(_ scene: CityMapScene) {
        let moved: Bool = drawnKey != nil && drawnKey != key
        drawn = scene
        drawnKey = key
        if moved { aim = CityMapAim(placeID: focus ?? firstOwn(), serial: aim.serial + 1) }
    }

    private var walkRing: Double? {
        guard let selection, let place = store.cityMapSummary(key)?.read?.place(selection), place.place.floorM2 > 0, place.place.kind != .house else { return nil }
        return Double(CityNeighbourhood.walkMetres()) / Double(CityPlace.cellM2).squareRoot()
    }

    private var fetchStamp: String {
        let own: [String] = store.cityMapKept(key)?.read?.places.filter { $0.status == .mine }.map(\.id).sorted() ?? []
        let week: Int = store.engine?.state.week ?? 0
        return key.text + "." + String(week) + "." + own.joined(separator: ",")
    }

    private func pins(_ scene: CityMapScene, _ summary: CityMapSummary?) -> [CityJobPin] {
        var jobs: [CityJobPin] = jobsOnly || filter == .all ? CityJobPin.pins(CityServicesModel.shared.jobs[key] ?? []) : []
        if filter == .all && !jobsOnly, let held = summary?.read {
            let flips: [String: HomeFlip] = CityFlips.shared.placed(key: key, homeCity: store.engine?.state.player.cityID ?? "", places: held.places)
            let marked = Set(jobs.map(\.placeID))
            jobs += CityJobPin.runDownPins(flips.filter { HomeFlipStage.of($0.value) == .worn && !marked.contains($0.key) }.map(\.key))
        }
        guard !jobsOnly && filter == .all else { return jobs }
        let shared: CityNeighbours = CityNeighbours.shared
        let town = Set(shared.contests.map(\.mine).filter { scene.centre($0) != nil })
        let near: [CityJobPin] = CityJobPin.neighbourPins(shared.contests, openings: shared.parties[key]?.near ?? [], town: town, now: Date().timeIntervalSince1970)
        let taken = Set(jobs.map(\.placeID))
        let shops: [CityJobPin] = CityJobPin.centrePins(centres)
        let extra: [CityJobPin] = (near + shops).filter { !taken.contains($0.placeID) }
        return jobs + extra
    }

    private func onTheRoad(hour: Int) -> [CityVan] {
        let country: String = key.countryCode
        let city: String = key.cityID
        let held: CityVanTrips? = store.summary("map.vans." + key.text, live: tabActive) { (e: GameEngine) -> CityVanTrips in
            CityVanTrips(trips: e.deliveryTrips(countryCode: country, cityID: city), marks: CityVanTrips.marks(e))
        }
        return held?.vans(minute: hour * 60 + Calendar.current.component(.minute, from: Date())) ?? []
    }

    private var weekTrips: Int {
        store.engine?.deliveryTrips(countryCode: key.countryCode, cityID: key.cityID).count ?? 0
    }

    private var vanMarks: [String: CityVanMark] {
        let held: CityVanTrips? = store.summary("map.vans." + key.text, live: false) { (e: GameEngine) -> CityVanTrips in
            CityVanTrips(trips: [], marks: CityVanTrips.marks(e))
        }
        return held?.marks ?? [:]
    }

    private func titled(_ title: CityMapTitle, vans: Int) -> CityMapTitle {
        var out: CityMapTitle = title
        if let said = layer.flatMap(CityMapText.headline) { out.day = said }
        if showsVans { out.day = (weekTrips == 1 ? "1 delivery" : "\(weekTrips) deliveries") + " this game week, \(vans) on the road now" }
        return out
    }

    private func header(vans: Int) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(alignment: .top, spacing: MB.Space.xs) {
                if let title { CityMapTitleButton(title: titled(title, vans: vans)) }
                Spacer(minLength: MB.Space.xs)
                CityMapRoundButton(icon: .list, label: "List", identifier: "city-list") {
                    cameFromList = false
                    listed = true
                }
                CityMapRoundButton(icon: .pin, label: "Go to your place", identifier: "city-locate") {
                    aim = CityMapAim(placeID: firstOwn(), serial: aim.serial + 1)
                }
            }
            .padding(.horizontal, MB.Space.page)
            CityLayerRow(layer: $layer, vans: $showsVans, jobs: jobCount, jobsOnly: jobsOnly) { nextJob() }
            if filter != .all || jobsOnly {
                CityGlassChip(title: jobsOnly ? "Jobs only" : CityMapText.title(filter), icon: .close, selected: true, identifier: "city-filter-clear") {
                    filter = .all
                    jobsOnly = false
                }
                .padding(.horizontal, MB.Space.page)
            }
            if choose == nil, let taking = RoadStore.shared.openTaking(key) {
                BuildChip(title: "The city needs your place", selected: true, identifier: "road-taking-chip") { roadPage = .taking(taking.id) }
                    .padding(.horizontal, MB.Space.page)
            }
            if layer == .traffic {
                RoadLegend(ink: CityMapGlass.ink)
                    .padding(.horizontal, MB.Space.m)
                    .padding(.vertical, MB.Space.s)
                    .background(Capsule().fill(CityMapGlass.fill))
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.horizontal, MB.Space.page)
            }
            if let shown = layer, let words = CityMapText.legendWords(shown) {
                CityLegendPill(good: words.good, bad: words.bad, text: CityMapText.legend(shown) ?? "")
                    .padding(.vertical, MB.Space.xs)
                    .background(Capsule().fill(CityMapGlass.card))
                    .padding(.horizontal, MB.Space.page)
            }
        }
        .padding(.top, topInset + MB.Space.xs)
        .padding(.bottom, MB.Space.xs)
        .background {
            LinearGradient(colors: [CityMapGlass.fill, CityMapGlass.fill.opacity(0)], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea(edges: .top)
                .allowsHitTesting(false)
        }
    }

    private func closeList() {
        cameFromList = false
        filter = .all
        jobsOnly = false
        listed = false
    }

    private func dismissed() {
        guard cameFromList else { return }
        cameFromList = false
        listed = true
    }

    @ViewBuilder private func bottom(_ held: CityMapSummary) -> some View {
        if let trip = vanTrip {
            DeliveryVanCard(tripID: trip, countryCode: key.countryCode, cityID: key.cityID,
                            onClose: { vanTrip = nil }, onOpenCompany: choose == nil ? { (id: Int) in store.openCompany(id) } : nil)
                .padding(.horizontal, MB.Space.s)
                .padding(.bottom, MB.Space.s)
        } else if layer == .traffic && selection == nil && !opened && choose == nil {
            RoadMapPanel(key: key, open: { roadPage = $0 }, close: { layer = nil })
        } else if selection != nil || opened {
            CityBottomPanel(summary: held, selection: $selection, opened: $opened, header: panelHeader, choose: choose, show: { (id: String) in show(id) }, dismissed: { dismissed() })
                .padding(.horizontal, MB.Space.s)
                .padding(.bottom, MB.Space.s)
        } else if choose == nil {
            VStack(alignment: .trailing, spacing: 0) {
                HStack(spacing: MB.Space.xs) {
                    if let showList = title?.showList {
                        CityGlassChip(title: "My property", icon: .store, selected: false, identifier: "build-show-list", action: showList)
                    }
                    CityGlassChip(title: "My city", icon: .building, selected: false, identifier: "build-overview-open") { opened = true }
                }
                .padding(MB.Space.page)
                if let idle { idle }
            }
        }
    }

    private var jobCount: Int { (CityServicesModel.shared.jobs[key] ?? []).count }

    private func nextJob() {
        let places: [String] = (CityServicesModel.shared.jobs[key] ?? []).map(\.placeID)
        guard !places.isEmpty else { return }
        let after: Int = selection.flatMap { places.firstIndex(of: $0) }.map { $0 + 1 } ?? 0
        filter = .all
        jobsOnly = true
        show(places[after % places.count])
    }

    private func firstOwn() -> String? {
        store.cityMapKept(key)?.read?.places.first { $0.status == .mine }?.id
    }

    private func pick(_ id: String?) {
        if id != nil { MBHaptics.play(.tick) } else { cameFromList = false }
        if let id, id.hasPrefix("site:") {
            LandmarkShelf.shared.tapped = String(id.dropFirst(5))
            return
        }
        if let id, id.hasPrefix("van:") {
            selection = nil
            vanTrip = String(id.dropFirst(4))
            return
        }
        vanTrip = nil
        selection = id
    }

    private func show(_ id: String) {
        MBHaptics.play(.tick)
        listed = false
        selection = id
        aim = CityMapAim(placeID: id, serial: aim.serial + 1)
    }
}

struct CityMapTitle {
    var city: String
    var day: String
    var pickCity: () -> Void
    var showList: (() -> Void)?
}

struct CityMapTitleButton: View {
    var title: CityMapTitle
    var ink: Color = CityMapGlass.ink

    var body: some View {
        Button(action: title.pickCity) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: MB.Space.xs) {
                    Text(title.city).mbFace(28, 800, ink, .title).lineLimit(1).minimumScaleFactor(0.55)
                    MBIconView(.chevronUpChevronDown, size: MB.Icon.s, color: ink)
                }
                if !title.day.isEmpty { Text(title.day).mbFace(13, 600, ink).lineLimit(1).minimumScaleFactor(0.7) }
            }
            .frame(minHeight: MB.Space.touch, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier("build-city")
    }
}

enum CityMapGlass {
    static var ink: Color { Color(cgColor: CityMapTones.colour(CityMapTones.glassInk)) }
    static var fill: Color { Color(cgColor: CityMapTones.colour(CityMapTones.glass, alpha: 0.72)) }
    static var lit: Color { Color(cgColor: CityMapTones.colour(CityMapTones.glassLit)) }
    static var dark: Color { Color(cgColor: CityMapTones.colour(CityMapTones.glass)) }
    static var card: Color { Color(cgColor: CityMapTones.colour(CityMapTones.card)) }
    static var ground: Color { Color(cgColor: CityMapTones.colour(CityMapTones.ground)) }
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
                .background(Circle().fill(CityMapGlass.fill))
                .contentShape(Circle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityLabel(label)
        .accessibilityIdentifier(identifier)
    }
}

struct CityGlassChip: View {
    var title: String
    var icon: MBIcon?
    var selected: Bool
    var identifier: String
    var action: () -> Void

    var body: some View {
        Button {
            MBHaptics.play(.select)
            action()
        } label: {
            HStack(spacing: MB.Space.xs) {
                if let icon { MBIconView(icon, size: MB.Icon.s, color: selected ? CityMapGlass.dark : CityMapGlass.ink) }
                Text(title).mbFace(13, 700, selected ? CityMapGlass.dark : CityMapGlass.ink).lineLimit(1).minimumScaleFactor(0.7)
            }
            .padding(.horizontal, MB.Space.s)
            .frame(minHeight: MB.Space.touch)
            .background(Capsule().fill(selected ? CityMapGlass.lit : CityMapGlass.fill).padding(.vertical, MB.Space.xs))
            .contentShape(Capsule())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier(identifier)
    }
}

struct CityPaperChip: View {
    var title: String
    var selected: Bool
    var identifier: String
    var action: () -> Void
    @Environment(\.mbPalette) private var palette

    var body: some View {
        Button {
            MBHaptics.play(.select)
            action()
        } label: {
            Text(title)
                .mbFace(13, 700, selected ? palette.look.onAccent : MB.ink)
                .lineLimit(1)
                .padding(.horizontal, MB.Space.m)
                .frame(minHeight: MB.Space.touch)
                .background(Capsule().fill(selected ? palette.look.accent : palette.surface).padding(.vertical, MB.Space.xs))
                .contentShape(Capsule())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier(identifier)
    }
}

struct CityFilterRow: View {
    @Binding var filter: CityMapFilter
    @Binding var jobsOnly: Bool
    var jobs: Int
    var showJob: () -> Void

    var body: some View {
        ScrollViewReader { (proxy: ScrollViewProxy) in
            MBHScroll(spacing: MB.Space.xs, bleeds: false) {
                ForEach(CityMapFilter.allCases) { (f: CityMapFilter) in
                    CityPaperChip(title: CityMapText.title(f), selected: f == filter && !jobsOnly, identifier: "city-filter-\(f.rawValue)") {
                        jobsOnly = false
                        filter = f
                    }
                    .id(f.rawValue)
                }
                if jobs > 0 {
                    CityPaperChip(title: "Jobs \(jobs)", selected: jobsOnly, identifier: "city-filter-jobs", action: showJob)
                }
            }
            .onAppear { proxy.scrollTo(filter.rawValue) }
            .onChange(of: filter) { _, now in withAnimation { proxy.scrollTo(now.rawValue) } }
        }
    }
}

struct CityListHeader: View {
    var title: CityMapTitle?
    @Binding var filter: CityMapFilter
    @Binding var jobsOnly: Bool
    var jobs: Int
    var topInset: CGFloat
    var showJob: () -> Void
    var back: () -> Void
    @Environment(\.mbPalette) private var palette

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            HStack(alignment: .center, spacing: MB.Space.xs) {
                if let title { CityMapTitleButton(title: title, ink: MB.ink) }
                Spacer(minLength: MB.Space.xs)
                if title != nil { MBAppTools(place: "Map") }
                CityPaperChip(title: "Map", selected: false, identifier: "city-list", action: back)
            }
            .padding(.horizontal, MB.Space.page)
            CityFilterRow(filter: $filter, jobsOnly: $jobsOnly, jobs: jobs, showJob: showJob)
        }
        .padding(.top, topInset + MB.Space.xs)
        .padding(.bottom, MB.Space.xs)
        .background { palette.look.ground.ignoresSafeArea(edges: .top) }
    }
}

struct CityLayerRow: View {
    @Binding var layer: CityLayer?
    @Binding var vans: Bool
    var jobs: Int
    var jobsOnly: Bool
    var showJob: () -> Void

    static let order: [CityLayer] = [.customers, .prices, .noise, .free, .traffic]

    var body: some View {
        ScrollViewReader { (proxy: ScrollViewProxy) in
            MBHScroll(spacing: MB.Space.xs, bleeds: false) {
                ForEach(Self.order) { (l: CityLayer) in
                    CityGlassChip(title: CityMapText.layer(l), icon: icon(l), selected: l == layer, identifier: "city-layer-\(l.rawValue)") { layer = layer == l ? nil : l }
                        .id(l.rawValue)
                }
                CityGlassChip(title: "Vans", icon: .truck, selected: vans, identifier: "city-layer-vans") { vans.toggle() }
                if jobs > 0 {
                    CityGlassChip(title: "Jobs \(jobs)", icon: nil, selected: jobsOnly, identifier: "city-filter-jobs", action: showJob)
                }
            }
            .onChange(of: layer) { _, now in
                if let now { withAnimation { proxy.scrollTo(now.rawValue) } }
            }
        }
    }

    private func icon(_ layer: CityLayer) -> MBIcon {
        switch layer {
        case .customers: return .group
        case .prices: return .chartUp
        case .traffic: return .truck
        case .noise: return .sound
        case .free: return .flag
        }
    }
}

struct CityPlaceList: View {
    var summary: CityMapSummary
    var filter: CityMapFilter
    var need: CityPlaceNeed?
    @Binding var position: String?
    @Binding var openGroups: Set<String>
    var show: (String) -> Void
    @Environment(GameStore.self) private var store
    @Environment(\.mbPalette) private var palette

    struct Listing {
        var groups: [[CityPlaceRead]] = []
        var suits: [String: String] = [:]
        var paid: [String: Double] = [:]
    }

    static func grouped(_ places: [CityPlaceRead]) -> [[CityPlaceRead]] {
        var out: [[CityPlaceRead]] = []
        var at: [String: Int] = [:]
        for place in places {
            guard place.status == .free, place.offer == nil else {
                out.append([place])
                continue
            }
            let cost: Int = place.place.floorM2 == 0 || place.place.kind == .house ? place.price : place.monthlyRent
            let key = "\(place.place.area.rawValue).\(place.place.kind.rawValue).\(place.place.floorM2).\(place.place.landM2).\(cost)"
            if let index = at[key] {
                out[index].append(place)
            } else {
                at[key] = out.count
                out.append([place])
            }
        }
        return out
    }

    private var fits: [String: String] {
        guard let engine = store.engine, let read = summary.read,
              let profile = engine.cityProfile(cityID: read.cityID, countryCode: read.countryCode) else { return [:] }
        var out: [String: String] = [:]
        var known: [[String]: String] = [:]
        for place in read.places where place.status == .free && place.place.floorM2 > 0 {
            let name: String = known[place.place.uses] ?? engine.cityCompanies(for: place.place, in: profile).first?.name ?? ""
            known[place.place.uses] = name
            if !name.isEmpty { out[place.id] = "Fits " + name }
        }
        return out
    }

    private var paid: [String: Double] {
        guard let engine = store.engine, let read = summary.read else { return [:] }
        var out: [String: Double] = [:]
        for place in read.places where place.status == .mine {
            if let ref = engine.state.cityRecord(placeID: place.id)?.ref, let lease = engine.state.lease(on: ref) { out[place.id] = lease.monthlyRent }
        }
        return out
    }

    private var places: [CityPlaceRead] {
        (summary.read?.places ?? []).filter { CityMapText.keeps($0, filter: filter, need: need) }
            .sorted { (a: CityPlaceRead, b: CityPlaceRead) -> Bool in (rank(a), cost(a), a.id) < (rank(b), cost(b), b.id) }
    }

    private var listing: Listing {
        let needText: String = need.map { "\($0.companyID ?? 0).\($0.trade ?? "").\($0.use ?? "")" } ?? "-"
        let town: String = summary.read.map { $0.countryCode + "." + $0.cityID } ?? "-"
        return store.memo("map.list.\(town).\(filter.rawValue).\(needText).\(CityShared.shared.revision)") { (_: GameEngine) -> Listing in
            Listing(groups: Self.grouped(places), suits: fits, paid: paid)
        } ?? Listing()
    }

    private func rank(_ p: CityPlaceRead) -> Int { p.status == .mine ? 0 : p.status == .free ? 1 : 2 }

    private func cost(_ p: CityPlaceRead) -> Int { p.offer?.price ?? (p.place.floorM2 == 0 ? p.price : p.monthlyRent) }

    var body: some View {
        let made: Listing = listing
        ScrollView {
            LazyVStack(spacing: MB.Space.s) {
                if made.groups.isEmpty { BuildNote(text: CityMapText.empty(filter)) }
                ForEach(made.groups, id: \.first!.id) { (group: [CityPlaceRead]) in
                    entry(group, made: made)
                }
            }
            .scrollTargetLayout()
            .padding(.horizontal, MB.Space.page)
            .padding(.vertical, MB.Space.s)
        }
        .scrollPosition(id: $position, anchor: .top)
        .background(palette.look.ground)
        .accessibilityIdentifier("city-place-list")
    }

    @ViewBuilder private func entry(_ group: [CityPlaceRead], made: Listing) -> some View {
        if let first = group.first {
            if group.count == 1 {
                row(first, fit: made.suits[first.id], paid: made.paid[first.id])
            } else {
                VStack(spacing: MB.Space.xs) {
                    row(first, fit: made.suits[first.id], paid: nil, count: group.count)
                    Button(openGroups.contains(first.id) ? "Show fewer" : "Show all \(group.count)") {
                        MBHaptics.play(.tick)
                        openGroups.formSymmetricDifference([first.id])
                    }
                    .buttonStyle(MBQuietButtonStyle(textOnly: true))
                    .frame(minHeight: MB.Space.touch)
                    .accessibilityIdentifier("city-group-\(first.id)")
                    if openGroups.contains(first.id) {
                        ForEach(group) { (p: CityPlaceRead) in row(p, fit: made.suits[p.id], paid: nil) }
                    }
                }
            }
        }
    }

    private func picture(_ p: CityPlaceRead) -> ArtShape? {
        store.memo("map.art.\(p.id).\(CityShared.shared.revision)") { CityMapPictures.art(p, slot: ArtSlot(side: CityPlan.footprint(p.place.side)), engine: $0) } ?? nil
    }

    private func row(_ p: CityPlaceRead, fit: String?, paid: Double?, count: Int = 1) -> some View {
        let shape = RoundedRectangle(cornerRadius: palette.look.radii.control, style: .continuous)
        let title: String = count > 1 ? "\(count) \(CityMapText.many(p)) in \(p.place.area.name())" : p.place.address
        let kind: String = count > 1 ? "\(CityMapText.size(p)) each" : "\(p.place.area.name()), \(CityMapText.kind(p.place.kind).lowercased()), \(CityMapText.size(p))"
        let figure: String = CityMapText.figure(p, currency: summary.currency, paid: paid) + (count > 1 ? " each" : "")
        return Button { show(p.id) } label: {
            HStack(alignment: .center, spacing: MB.Space.s) {
                if let art = picture(p) { BuildingPicture(art: art, height: 56).frame(width: 56) }
                else if p.place.floorM2 == 0 { CityPlotThumb(id: p.place.id, narrow: p.place.area == .oldTown).frame(width: 56, height: 56) }
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(title).mbFace(14, 700).lineLimit(2).minimumScaleFactor(0.8)
                    Text(figure).mbFace(14, 800, MB.ink, .figure).lineLimit(1).minimumScaleFactor(0.7).mbFixedUnlessLarge()
                    Text(kind).mbFace(12, 500, MB.inkSoft).lineLimit(2)
                    Text(CityMapText.state(p)).mbFace(12, 700, p.status == .mine ? MB.gain : MB.inkSoft).lineLimit(1).minimumScaleFactor(0.7)
                    if let fit { Text(fit).mbFace(12, 700, MB.gain).lineLimit(1).minimumScaleFactor(0.7) }
                }
                Spacer(minLength: 0)
            }
            .padding(MB.Space.m)
            .frame(maxWidth: .infinity, minHeight: MB.Space.touch, alignment: .leading)
            .background(shape.fill(palette.surface))
            .contentShape(shape)
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("city-row-\(p.status.rawValue)-\(p.id)")
    }
}

struct CityPlotThumb: View {
    var id: String
    var narrow: Bool

    var body: some View {
        Canvas { (context: inout GraphicsContext, size: CGSize) in
            let half: Double = Double(size.width) / 2 - 3
            var path = Path()
            path.addLines(CityMapScene.lotShape(id, narrow: narrow).map { (share: (Double, Double)) -> CGPoint in
                CGPoint(x: Double(size.width) / 2 + (share.0 - share.1) * half, y: Double(size.height) / 2 + (share.0 + share.1 - 1) * half / 2)
            })
            path.closeSubpath()
            context.fill(path, with: .color(Color(cgColor: CityMapTones.colour(CityMapTones.mown))))
            context.stroke(path, with: .color(Color(cgColor: CityMapTones.colour(CityMapTones.paper))), lineWidth: 3)
        }
        .accessibilityHidden(true)
    }
}

struct CityBottomPanel: View {
    var summary: CityMapSummary
    @Binding var selection: String?
    @Binding var opened: Bool
    var header: AnyView?
    var choose: ((CityPlaceChoice) -> Void)?
    var show: ((String) -> Void)? = nil
    var dismissed: () -> Void = {}
    @State private var low = false
    @State private var natural: CGFloat = 0
    private static let peek: CGFloat = 220

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: MBLandShape.sheet, style: .continuous)
        let most: CGFloat = UIScreen.main.bounds.height * 0.6
        let height: CGFloat = min(natural == 0 ? Self.peek : natural, low ? Self.peek : most)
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
        .onChange(of: selection) { low = false }
    }

    private var grabber: some View {
        Button { low.toggle() } label: {
            Capsule()
                .fill(MB.inkSoft.opacity(0.4))
                .frame(width: 36, height: 5)
                .frame(maxWidth: .infinity, minHeight: 24)
                .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .simultaneousGesture(DragGesture(minimumDistance: 12).onEnded { (drag: DragGesture.Value) in
            if drag.translation.height < -20 {
                low = false
            } else if drag.translation.height > 20 {
                if !low && natural > Self.peek {
                    low = true
                } else {
                    close()
                }
            }
        })
        .accessibilityLabel(low ? "Show more" : "Show less")
        .accessibilityIdentifier("city-panel-grab")
    }

    private func close() {
        opened = false
        selection = nil
        dismissed()
    }

    private func closeCard() {
        selection = nil
        dismissed()
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            if let id = selection, id.hasPrefix("walker|") {
                CityWalkerCard(selection: id, canOpen: choose == nil, close: { closeCard() })
            } else if let read = summary.read, let id = selection, choose == nil,
               let job = CityServicesModel.shared.job(at: id, in: CityKey(countryCode: read.countryCode, cityID: read.cityID)) {
                CityJobMapCard(job: job, map: read.neighbourhood()) { closeCard() }
            } else if let read = summary.read, let id = selection, let place = read.place(id) {
                CityPlacePanel(summary: summary, place: place, choose: choose, show: show, close: { closeCard() })
            } else {
                overview
            }
        }
        .padding(.horizontal, MB.Space.page)
        .padding(.bottom, MB.Space.page)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private var overview: some View {
        let places: [CityPlaceRead] = summary.read?.places ?? []
        let mine: Int = places.filter { $0.status == .mine }.count
        let free: Bool = places.contains { $0.status == .free }
        HStack(alignment: .center, spacing: MB.Space.s) {
            VStack(alignment: .leading, spacing: 0) {
                Text(mine == 1 ? "1 place is yours" : "\(mine) places are yours").mbFace(17, 800, MB.ink, .title).lineLimit(1).minimumScaleFactor(0.7)
                Text(free ? "Lots of free places. Tap one." : "No place is free right now.").mbFace(12, 500, MB.inkSoft).lineLimit(2)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("city-counts")
            Spacer(minLength: MB.Space.s)
            MBAppTools(place: "Map")
            Button {
                close()
            } label: {
                MBIconView(.close, size: MB.Icon.m, color: MB.ink)
                    .frame(width: MB.Space.touch, height: MB.Space.touch)
                    .contentShape(Rectangle())
            }
            .buttonStyle(MBPressStyle())
            .accessibilityLabel("Close")
            .accessibilityIdentifier("build-overview-close")
        }
        CityAreaNotices(summary: summary, selection: $selection)
        if let read = summary.read, let why = CityShared.shared.trouble[CityKey(countryCode: read.countryCode, cityID: read.cityID)] { BuildNote(text: why) }
        header
    }
}
