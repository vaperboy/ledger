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

struct CityMapView: View {
    var key: CityKey
    var need: CityPlaceNeed? = nil
    var choose: ((CityPlaceChoice) -> Void)? = nil
    var panelHeader: AnyView? = nil
    var topInset: CGFloat = 0
    var focus: String? = nil
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online: OnlineSession?
    @State private var filter: CityMapFilter = .all
    @State private var layer: CityLayer?
    @State private var listed = false
    @State private var selection: String?
    @State private var aim = CityMapAim()
    @State private var drawn: CityMapScene?
    @State private var jobsOnly = false

    var body: some View {
        let hour: Int = Calendar.current.component(.hour, from: Date())
        let held: CityMapSummary? = store.cityMapSummary(key)
        let job: CitySceneJob? = held.flatMap { store.citySceneJob(key, summary: $0, filter: filter, need: need, hour: hour, layer: layer) }
        ZStack(alignment: .top) {
            if let held, let scene = drawn ?? CitySceneKeep.scene(key) {
                if listed {
                    CityPlaceList(summary: held, filter: filter, need: need, top: topInset + MB.Space.touch) { (id: String) in show(id) }
                } else {
                    CityMapSurface(scene: scene, selection: selection, aim: aim, pins: jobsOnly || filter == .all ? CityJobPin.pins(CityServicesModel.shared.jobs[key] ?? []) : []) { (id: String?) in pick(id) }
                        .accessibilityLabel("City map")
                }
                VStack(spacing: 0) {
                    CityFilterRow(filter: $filter, listed: $listed, jobsOnly: $jobsOnly, jobs: (CityServicesModel.shared.jobs[key] ?? []).count) { nextJob() }
                    if !listed { CityLayerRow(layer: $layer) }
                }
                .padding(.top, topInset)
                if !listed {
                    CityBottomPanel(summary: held, selection: $selection, legend: layer.flatMap(CityMapText.legend), header: panelHeader, choose: choose)
                        .frame(maxHeight: .infinity, alignment: .bottom)
                }
            }
        }
        .mbPlayerStyle(PlayerLook.forBackground(id: PlayerLook.equippedBackgroundID()))
        .mbLive(topics: [.city(key.text)], screen: .other) { await CityShared.shared.load(key) }
        .task(id: job?.stamp) {
            guard let job, let made = await CitySceneKeep.refresh(key, job: job) else { return }
            drawn = made
        }
        .onChange(of: key) { drawn = nil }
        .task(id: "flips." + key.text) {
            guard let online, online.isSignedIn else { return }
            await CityFlips.shared.load(country: key.countryCode, service: online.service)
        }
        .task(id: key) {
            selection = focus ?? selection
            aim = CityMapAim(placeID: focus ?? firstOwn(), serial: aim.serial + 1)
            store.act { (e: inout GameEngine) in e.settleCity() }
            await CityShared.shared.load(key)
            if CityShared.shared.town(key) != nil {
                await CityShared.shared.register(store)
                await store.cityRelink(key)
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

    private func nextJob() {
        let places: [String] = (CityServicesModel.shared.jobs[key] ?? []).map(\.placeID)
        guard !places.isEmpty else { return }
        let after: Int = selection.flatMap { places.firstIndex(of: $0) }.map { $0 + 1 } ?? 0
        filter = .all
        jobsOnly = true
        show(places[after % places.count])
    }

    private func firstOwn() -> String? {
        store.cityMapSummary(key)?.read?.places.first { $0.status == .mine }?.id
    }

    private func pick(_ id: String?) {
        if id != nil { MBHaptics.play(.tick) }
        if let id, id.hasPrefix("site:") {
            LandmarkShelf.shared.tapped = String(id.dropFirst(5))
            return
        }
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

struct CityFilterRow: View {
    @Binding var filter: CityMapFilter
    @Binding var listed: Bool
    @Binding var jobsOnly: Bool
    var jobs: Int
    var showJob: () -> Void

    var body: some View {
        MBHScroll {
            HStack(spacing: MB.Space.s) {
                BuildChip(title: listed ? "Map" : "List", selected: false, identifier: "city-list") { listed.toggle() }
                ForEach(CityMapFilter.allCases) { (f: CityMapFilter) in
                    BuildChip(title: CityMapText.title(f), selected: f == filter && !jobsOnly, identifier: "city-filter-\(f.rawValue)") {
                        jobsOnly = false
                        filter = f
                    }
                }
                if jobs > 0 {
                    BuildChip(title: "Jobs \(jobs)", selected: jobsOnly, identifier: "city-filter-jobs", action: showJob)
                }
            }
            .padding(.horizontal, MB.Space.page)
        }
        .padding(.vertical, MB.Space.xs)
    }
}

struct CityLayerRow: View {
    @Binding var layer: CityLayer?

    var body: some View {
        MBHScroll {
            HStack(spacing: MB.Space.s) {
                ForEach(CityLayer.allCases) { (l: CityLayer) in
                    BuildChip(title: CityMapText.layer(l), selected: l == layer, identifier: "city-layer-\(l.rawValue)") { layer = layer == l ? nil : l }
                }
            }
            .padding(.horizontal, MB.Space.page)
        }
        .padding(.bottom, MB.Space.xs)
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

    private func rank(_ p: CityPlaceRead) -> Int { p.status == .mine ? 0 : p.status == .free ? 1 : 2 }

    private func cost(_ p: CityPlaceRead) -> Int { p.offer?.price ?? (p.place.floorM2 == 0 ? p.price : p.monthlyRent) }

    var body: some View {
        let shown: [CityPlaceRead] = places
        let suits: [String: String] = fits
        ScrollView {
            LazyVStack(spacing: MB.Space.s) {
                Color.clear.frame(height: top)
                if shown.isEmpty { BuildNote(text: CityMapText.empty(filter)) }
                ForEach(shown) { (p: CityPlaceRead) in row(p, fit: suits[p.id]) }
            }
            .padding(.horizontal, MB.Space.page)
            .padding(.bottom, MB.Space.page)
        }
        .background(palette.player?.solid ?? palette.look.ground)
        .accessibilityIdentifier("city-place-list")
    }

    private func row(_ p: CityPlaceRead, fit: String?) -> some View {
        let shape = RoundedRectangle(cornerRadius: palette.look.radii.control, style: .continuous)
        return Button { show(p.id) } label: {
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                    Text(p.place.address).mbFace(14, 700).lineLimit(1)
                    Spacer(minLength: MB.Space.xs)
                    Text(CityMapText.figure(p, currency: summary.currency)).mbFace(14, 800, MB.ink, .figure).lineLimit(1).fixedSize()
                }
                Text("\(p.place.area.name()), \(CityMapText.kind(p.place.kind).lowercased()), \(CityMapText.size(p))").mbFace(12, 500, MB.inkSoft).lineLimit(2)
                Text(CityMapText.state(p)).mbFace(12, 700, p.status == .mine ? MB.gain : MB.inkSoft).lineLimit(1)
                if let fit { Text(fit).mbFace(12, 700, MB.gain).lineLimit(1) }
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

struct CityBottomPanel: View {
    var summary: CityMapSummary
    @Binding var selection: String?
    var legend: String?
    var header: AnyView?
    var choose: ((CityPlaceChoice) -> Void)?
    @Environment(\.mbPalette) private var palette

    var body: some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: MBLandShape.sheet, topTrailingRadius: MBLandShape.sheet, style: .continuous)
        VStack(alignment: .leading, spacing: MB.Space.s) {
            if let id = selection, id.hasPrefix("walker|") {
                CityWalkerCard(selection: id) { selection = nil }
            } else if let read = summary.read, let id = selection, choose == nil,
               let job = CityServicesModel.shared.job(at: id, in: CityKey(countryCode: read.countryCode, cityID: read.cityID)) {
                CityJobMapCard(job: job, map: read.neighbourhood()) { selection = nil }
            } else if let read = summary.read, let id = selection, let place = read.place(id) {
                CityPlacePanel(summary: summary, place: place, choose: choose) { selection = nil }
            } else {
                overview
            }
        }
        .padding(MB.Space.page)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(shape.fill(palette.player?.solid ?? palette.look.raised).mbSheetShadow())
    }

    @ViewBuilder private var overview: some View {
        let places: [CityPlaceRead] = summary.read?.places ?? []
        HStack(alignment: .firstTextBaseline, spacing: MB.Space.l) {
            count(places.filter { CityMapFilter.freePlots.keeps($0) }.count, "free plots")
            count(places.filter { CityMapFilter.freeBuildings.keeps($0) }.count, "free buildings")
            count(places.filter { $0.status == .mine }.count, "yours")
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("city-counts")
        if let legend {
            CityLegendPill(text: legend)
        }
        CityAreaNotices(summary: summary, selection: $selection)
        if !summary.shared { BuildNote(text: "Showing your own places and rentals. Other players appear when the city is online.") }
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
