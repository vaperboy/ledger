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
    @State private var headerHeight: CGFloat = 0
    @State private var headerFoot: CGFloat = 0
    @Environment(GameStore.self) private var store
    @Environment(\.mbTabActive) private var tabActive
    @Environment(OnlineSession.self) private var online: OnlineSession?
    @State private var filter: CityMapFilter = .all
    @State private var choice = CityMapChoice()
    @State private var roadPage: RoadPage?
    @State private var listed = false
    @State private var selection: String?
    @State private var aim = CityMapAim()
    @State private var entry = CityMapEntry()
    @State private var drawn: CityMapScene?
    @State private var drawnKey: CityKey?
    @State private var lastView: (key: CityKey, image: UIImage)?
    @State private var live: CityKey?
    @State private var centres: [CityCentreRow] = []
    @State private var vanTrip: String?
    @State private var more = false

    var body: some View {
        let hour: Int = Calendar.current.component(.hour, from: Date())
        let held: CityMapSummary? = store.cityMapShown(key, live: tabActive)
        let prepares: Bool = tabActive || (drawnKey != key && CitySceneKeep.scene(key) == nil)
        let job: CitySceneJob? = prepares ? held.flatMap { store.citySceneJob(key, summary: $0, filter: filter, need: need, hour: hour, layer: choice.layer) } : nil
        let vans: [CityVan] = choice.mode == .vans && !listed ? onTheRoad(hour: hour) : []
        ZStack(alignment: .top) {
            CityMapGlass.ground.ignoresSafeArea()
            if let scene = drawn ?? CitySceneKeep.scene(key) {
                if listed, let held {
                    CityPlaceList(summary: held, filter: filter, need: need, top: headerHeight) { (id: String) in show(id) }
                } else {
                    CityMapSurface(scene: scene, selection: selection, aim: aim, pins: pins(scene, held), vans: vans, marks: vans.isEmpty ? [:] : vanMarks, ring: walkRing, keeps: key,
                                   mode: choice.mode, band: headerFoot, pick: { (id: String?) in pick(id) }, ready: { live = key })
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
            header(vans: vans.count)
                .onGeometryChange(for: CGFloat.self) { (g: GeometryProxy) -> CGFloat in g.size.height } action: { (now: CGFloat) in headerHeight = now }
                .onGeometryChange(for: CGFloat.self) { (g: GeometryProxy) -> CGFloat in g.frame(in: .global).maxY } action: { (now: CGFloat) in headerFoot = now }
            if let held {
                if !listed {
                    bottom(held)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(MBMotion.fade, value: live)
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
        let jobsOnly: Bool = choice.mode == .jobs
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
        let line: String = CityMapText.line(choice, day: title.day, vans: vans, traffic: RoadStore.shared.state(key) != nil)
        let weekly: Bool = choice.mode == .vans && weekTrips > 0
        out.day = listed ? title.day : weekly ? (weekTrips == 1 ? "1 delivery" : "\(weekTrips) deliveries") + " this game week, \(vans) on the road now" : line
        return out
    }

    private func header(vans: Int) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(alignment: .top, spacing: MB.Space.xs) {
                if let title { CityMapTitleButton(title: titled(title, vans: vans)) }
                Spacer(minLength: MB.Space.xs)
                CityMapRoundButton(icon: .more, label: "More", identifier: "city-more") { more.toggle() }
                CityMapRoundButton(icon: listed ? .globe : .magnifier, label: listed ? "Map" : "List", identifier: "city-list") { listed.toggle() }
                if !listed {
                    CityMapRoundButton(icon: .pin, label: "Go to your place", identifier: "city-locate") {
                        aim = CityMapAim(placeID: firstOwn(), serial: aim.serial + 1)
                    }
                }
            }
            .padding(.horizontal, MB.Space.page)
            if listed {
                CityFilterRow(filter: $filter, jobsOnly: jobsOnly, jobs: jobCount) { nextJob() }
            } else {
                CityLayerRow(choice: $choice, filter: $filter, jobs: jobCount, changed: { more = false }) { nextJob() }
            }
            if more { moreRow }
            if !listed {
                if choose == nil, let taking = RoadStore.shared.openTaking(key) {
                    BuildChip(title: "The city needs your place", selected: true, identifier: "road-taking-chip") { roadPage = .taking(taking.id) }
                        .padding(.horizontal, MB.Space.page)
                }
                if let layer = choice.layer, let legend = CityMapText.legend(layer) {
                    CityLegendPill(text: legend, words: CityMapText.key(layer))
                        .padding(.horizontal, MB.Space.page)
                }
            }
        }
        .padding(.top, topInset + MB.Space.xs)
        .padding(.bottom, MB.Space.xs)
        .background {
            LinearGradient(stops: [Gradient.Stop(color: CityMapGlass.band, location: 0), Gradient.Stop(color: CityMapGlass.band, location: 0.72),
                                   Gradient.Stop(color: CityMapGlass.band.opacity(0), location: 1)], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea(edges: .top)
                .allowsHitTesting(false)
        }
    }

    private var moreRow: some View {
        MBHScroll(bleeds: false) {
            if let title {
                MBAppTools(place: "Map")
                    .background(Capsule().fill(CityMapGlass.card))
                if let showList = title.showList {
                    CityMapRoundButton(icon: .store, label: "Show your property as a list", identifier: "build-show-list", action: showList)
                }
            }
            if !listed {
                if choose == nil {
                    CityMapRoundButton(icon: .list, label: "Your property and the city", identifier: "build-overview-open") {
                        more = false
                        selection = nil
                        vanTrip = nil
                        if choice.layer == .traffic { choice.clear() }
                        opened = true
                    }
                }
                if choice.layer != .traffic {
                    CityGlassChip(title: CityMapText.layer(.traffic), icon: CityLayerRow.icon(.traffic), selected: false, identifier: "city-layer-\(CityLayer.traffic.rawValue)",
                                  faint: RoadStore.shared.state(key) == nil && RoadStore.shared.trouble(key) != nil) {
                        choice.pick(.traffic)
                        more = false
                    }
                }
                if choice.mode != .vans {
                    CityGlassChip(title: "Vans", icon: .truck, selected: false, identifier: "city-layer-vans",
                                  faint: onTheRoad(hour: Calendar.current.component(.hour, from: Date())).isEmpty) {
                        choice.pickVans()
                        more = false
                    }
                }
                if jobCount > 0 && choice.mode != .jobs {
                    CityGlassChip(title: "Jobs \(jobCount)", icon: nil, selected: false, identifier: "city-filter-jobs") {
                        nextJob()
                        more = false
                    }
                }
            }
        }
    }

    @ViewBuilder private func bottom(_ held: CityMapSummary) -> some View {
        if let trip = vanTrip {
            DeliveryVanCard(tripID: trip, countryCode: key.countryCode, cityID: key.cityID,
                            onClose: { vanTrip = nil }, onOpenCompany: choose == nil ? { (id: Int) in store.openCompany(id) } : nil)
                .padding(.horizontal, MB.Space.s)
                .padding(.bottom, MB.Space.s)
        } else if choice.layer == .traffic && selection == nil && !opened && choose == nil {
            RoadMapPanel(key: key, open: { roadPage = $0 }, close: { choice.clear() })
        } else if selection != nil || opened {
            CityBottomPanel(summary: held, selection: $selection, opened: $opened, header: panelHeader, choose: choose, show: { (id: String) in show(id) })
                .padding(.horizontal, MB.Space.s)
                .padding(.bottom, MB.Space.s)
        } else if choose == nil, let idle {
            idle
        }
    }

    private var jobsOnly: Binding<Bool> {
        Binding(get: { choice.mode == .jobs }, set: { (on: Bool) in if on { choice.pickJobs() } else if choice.mode == .jobs { choice.clear() } })
    }

    private var jobCount: Int { (CityServicesModel.shared.jobs[key] ?? []).count }

    private func nextJob() {
        let places: [String] = (CityServicesModel.shared.jobs[key] ?? []).map(\.placeID)
        guard !places.isEmpty else { return }
        let after: Int = selection.flatMap { places.firstIndex(of: $0) }.map { $0 + 1 } ?? 0
        filter = .all
        choice.pickJobs()
        show(places[after % places.count])
    }

    private func firstOwn() -> String? {
        store.cityMapKept(key)?.read?.places.first { $0.status == .mine }?.id
    }

    private func pick(_ id: String?) {
        if id != nil { MBHaptics.play(.tick) }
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
        if choose == nil, let id, let place = store.cityMapSummary(key)?.read?.place(id), let request = store.cityListingRequest(place) {
            store.openApp(.airStay, request: request)
        }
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

    var body: some View {
        Button(action: title.pickCity) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: MB.Space.xs) {
                    Text(title.city).mbFace(28, 800, CityMapGlass.ink, .title).lineLimit(1).minimumScaleFactor(0.55)
                    MBIconView(.chevronUpChevronDown, size: MB.Icon.s, color: CityMapGlass.ink)
                }
                if !title.day.isEmpty { Text(title.day).mbFace(13, 600, CityMapGlass.ink).lineLimit(2).minimumScaleFactor(0.7).multilineTextAlignment(.leading) }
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
    static var band: Color { Color(cgColor: CityMapTones.colour(CityMapTones.glass, alpha: 0.94)) }
    static var paper: Color { Color(cgColor: CityMapTones.colour(CityMapTones.paper)) }
    static var gold: Color { Color(cgColor: CityMapTones.colour(CityMapTones.lineYellow)) }
    static var sign: Color { Color(cgColor: CityMapTones.colour(CityMapTones.sign)) }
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
                .background(Circle().fill(CityMapGlass.band))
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
    var faint = false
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
            .opacity(faint ? 0.6 : 1)
            .padding(.horizontal, MB.Space.s)
            .frame(minHeight: MB.Space.touch)
            .background(Capsule().fill(selected ? CityMapGlass.lit : CityMapGlass.band).padding(.vertical, MB.Space.xs))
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
        MBHScroll {
            HStack(spacing: MB.Space.s) {
                ForEach(CityMapFilter.allCases) { (f: CityMapFilter) in
                    CityGlassChip(title: CityMapText.title(f), icon: nil, selected: f == filter && !jobsOnly, identifier: "city-filter-\(f.rawValue)") {
                        jobsOnly = false
                        filter = f
                    }
                }
                if jobs > 0 {
                    CityGlassChip(title: "Jobs \(jobs)", icon: nil, selected: jobsOnly, identifier: "city-filter-jobs", action: showJob)
                }
            }
            .padding(.horizontal, MB.Space.page)
        }
    }
}

struct CityLayerRow: View {
    @Binding var choice: CityMapChoice
    @Binding var filter: CityMapFilter
    var jobs: Int
    var changed: () -> Void
    var showJob: () -> Void

    private var chosen: String? {
        switch choice.mode {
        case .vans: return "city-layer-vans"
        case .jobs: return "city-filter-jobs"
        case .plain: return choice.layer.map { "city-layer-\($0.rawValue)" }
        }
    }

    var body: some View {
        ScrollViewReader { (proxy: ScrollViewProxy) in
            MBHScroll(spacing: MB.Space.xs, bleeds: false) {
                if filter != .all {
                    CityGlassChip(title: CityMapText.title(filter), icon: .close, selected: true, identifier: "city-filter-clear") { filter = .all }
                        .accessibilityLabel("Stop showing only: " + CityMapText.title(filter))
                }
                if choice.mode == .vans {
                    CityGlassChip(title: "Vans", icon: .truck, selected: true, identifier: "city-layer-vans") { pick { $0.pickVans() } }.id("city-layer-vans")
                }
                if choice.mode == .jobs {
                    CityGlassChip(title: "Jobs \(jobs)", icon: nil, selected: true, identifier: "city-filter-jobs", action: showJob).id("city-filter-jobs")
                    CityGlassChip(title: "Done", icon: .close, selected: false, identifier: "city-jobs-done") { pick { $0.clear() } }
                }
                ForEach(CityLayer.allCases.filter { $0 != .traffic || choice.layer == .traffic }) { (l: CityLayer) in
                    CityGlassChip(title: CityMapText.layer(l), icon: Self.icon(l), selected: l == choice.layer, identifier: "city-layer-\(l.rawValue)") { pick { $0.pick(l) } }
                        .id("city-layer-\(l.rawValue)")
                }
            }
            .clipped()
            .onChange(of: chosen, initial: true) { _, now in
                if let now { proxy.scrollTo(now, anchor: .center) }
            }
        }
    }

    private func pick(_ change: (inout CityMapChoice) -> Void) {
        change(&choice)
        changed()
    }

    static func icon(_ layer: CityLayer) -> MBIcon {
        switch layer {
        case .customers: return .team
        case .prices: return .tag
        case .traffic: return .hourglass
        case .noise: return .sound
        case .free: return .flag
        }
    }
}

struct CityPlaceList: View {
    var summary: CityMapSummary
    var filter: CityMapFilter
    var need: CityPlaceNeed?
    var top: CGFloat
    var show: (String) -> Void
    @Environment(GameStore.self) private var store
    @Environment(\.mbPalette) private var palette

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

    private var places: [CityPlaceRead] {
        (summary.read?.places ?? []).filter { CityMapText.keeps($0, filter: filter, need: need) }
            .sorted { (a: CityPlaceRead, b: CityPlaceRead) -> Bool in (rank(a), cost(a), a.id) < (rank(b), cost(b), b.id) }
    }

    private var ordered: (shown: [CityPlaceRead], suits: [String: String]) {
        let needText: String = need.map { "\($0.companyID ?? 0).\($0.trade ?? "").\($0.use ?? "")" } ?? "-"
        let town: String = summary.read.map { $0.countryCode + "." + $0.cityID } ?? "-"
        return store.memo("map.list.\(town).\(filter.rawValue).\(needText).\(CityShared.shared.revision)") { (_: GameEngine) in (places, fits) } ?? (places, fits)
    }

    private func rank(_ p: CityPlaceRead) -> Int { p.status == .mine ? 0 : p.status == .free ? 1 : 2 }

    private func cost(_ p: CityPlaceRead) -> Int { p.offer?.price ?? (p.place.floorM2 == 0 ? p.price : p.monthlyRent) }

    var body: some View {
        let listing: (shown: [CityPlaceRead], suits: [String: String]) = ordered
        let shown: [CityPlaceRead] = listing.shown
        let suits: [String: String] = listing.suits
        ScrollView {
            LazyVStack(spacing: MB.Space.s) {
                Color.clear.frame(height: top)
                if shown.isEmpty { BuildNote(text: CityMapText.empty(filter)) }
                ForEach(shown) { (p: CityPlaceRead) in row(p, fit: suits[p.id]) }
            }
            .padding(.horizontal, MB.Space.page)
            .padding(.bottom, MB.Space.page)
        }
        .background(palette.look.ground)
        .accessibilityIdentifier("city-place-list")
    }

    private func picture(_ p: CityPlaceRead) -> ArtShape? {
        store.memo("map.art.\(p.id).\(CityShared.shared.revision)") { CityMapPictures.art(p, slot: ArtSlot(side: CityPlan.footprint(p.place.side)), engine: $0) } ?? nil
    }

    private func row(_ p: CityPlaceRead, fit: String?) -> some View {
        let shape = RoundedRectangle(cornerRadius: palette.look.radii.control, style: .continuous)
        return Button { show(p.id) } label: {
            HStack(alignment: .center, spacing: MB.Space.s) {
            if let art = picture(p) { BuildingPicture(art: art, height: 64).frame(width: 64) }
            else if p.place.floorM2 == 0 { CityPlotThumb(id: p.place.id, narrow: p.place.area == .oldTown).frame(width: 64, height: 64) }
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                    Text(p.place.address).mbFace(14, 700).lineLimit(1).minimumScaleFactor(0.7)
                    Spacer(minLength: MB.Space.xs)
                    Text(CityMapText.figure(p, currency: summary.currency)).mbFace(14, 800, MB.ink, .figure).lineLimit(1).minimumScaleFactor(0.7).mbFixedUnlessLarge()
                }
                Text("\(p.place.area.name()), \(CityMapText.kind(p.place.kind).lowercased()), \(CityMapText.size(p))").mbFace(12, 500, MB.inkSoft).lineLimit(2)
                Text(CityMapText.state(p)).mbFace(12, 700, p.status == .mine ? MB.gain : MB.inkSoft).lineLimit(1).minimumScaleFactor(0.7)
                if let fit { Text(fit).mbFace(12, 700, MB.gain).lineLimit(1).minimumScaleFactor(0.7) }
            }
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
    @State private var tall = false
    @State private var natural: CGFloat = 0
    static let leastPeek: CGFloat = 220
    static func peek(screen: CGFloat) -> CGFloat { min(max(screen * 0.42, leastPeek), 360) }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: MBLandShape.sheet, style: .continuous)
        let most: CGFloat = UIScreen.main.bounds.height * 0.6
        let peek: CGFloat = Self.peek(screen: UIScreen.main.bounds.height)
        let height: CGFloat = min(natural == 0 ? peek : natural, tall ? max(most, peek) : peek)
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
        .onChange(of: selection) { tall = false }
    }

    private var grabber: some View {
        Button { tall.toggle() } label: {
            Capsule()
                .fill(MB.inkSoft.opacity(0.4))
                .frame(width: 36, height: 5)
                .frame(maxWidth: .infinity, minHeight: 24)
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
                    opened = false
                    selection = nil
                }
            }
        })
        .accessibilityLabel(tall ? "Show less" : "Show more")
        .accessibilityIdentifier("city-panel-grab")
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            if let id = selection, id.hasPrefix("walker|") {
                CityWalkerCard(selection: id, canOpen: choose == nil, close: { selection = nil })
            } else if let read = summary.read, let id = selection, choose == nil,
               let job = CityServicesModel.shared.job(at: id, in: CityKey(countryCode: read.countryCode, cityID: read.cityID)) {
                CityJobMapCard(job: job, map: read.neighbourhood()) { selection = nil }
            } else if let read = summary.read, let id = selection, let place = read.place(id) {
                CityPlacePanel(summary: summary, place: place, choose: choose, show: show, close: { selection = nil })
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
        HStack(alignment: .firstTextBaseline, spacing: MB.Space.l) {
            HStack(alignment: .firstTextBaseline, spacing: MB.Space.l) {
                count(places.filter { CityMapFilter.freePlots.keeps($0) }.count, "free plots")
                count(places.filter { CityMapFilter.freeBuildings.keeps($0) }.count, "free buildings")
                count(places.filter { $0.status == .mine }.count, "yours")
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("city-counts")
            Spacer(minLength: MB.Space.s)
            Button {
                opened = false
                selection = nil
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
        if !summary.shared { BuildNote(text: "Other players appear when the city is online.") }
        header
    }

    private func count(_ value: Int, _ words: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("\(value)").mbFace(19, 800, MB.ink, .figure)
            Text(words).mbFace(11, 600, MB.inkSoft)
        }
        .lineLimit(1)
    }
}
