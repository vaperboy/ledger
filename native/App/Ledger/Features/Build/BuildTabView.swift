import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

struct BuildTabView: View {
    let tab: AppTab
    @Environment(GameStore.self) private var store

    var body: some View {
        NavigationStack(path: Binding(get: { store.path(for: tab) }, set: { store.setPath($0, for: tab) })) {
            BuildRootScreen()
                .id(store.rootToken(tab))
                .toolbar(.hidden, for: .navigationBar)
                .mbPhoneStyle(MBAppLook.land)
                .mbTabLive()
                .companyRouteDestinations()
        }
        .accessibilityIdentifier("build-tab")
    }
}

enum BuildRootSheet: String, Identifiable {
    case city, crew, rentals

    var id: String { rawValue }
    var title: String {
        switch self {
        case .city: return "Choose a city"
        case .crew: return "Builder crew"
        case .rentals: return "Rented out by the city"
        }
    }
}

struct BuildRootScreen: View {
    @Environment(GameStore.self) private var store
    @Environment(\.mbTabActive) private var tabActive
    @State private var sheet: BuildRootSheet?
    @State private var listed = false
    @State private var cityID = ""
    @State private var focus: String?
    @State private var filter: PropertyFilter = .all

    var body: some View {
        let towns: [String: CityTownState] = CityShared.shared.states
        let summary: BuildRootSummary = store.laterSummary("build.root", stamp: "\(CityShared.shared.revision)", live: tabActive) { (e: GameEngine) -> BuildRootSummary in BuildRootSummary.make(e, towns: towns) } ?? BuildRootSummary()
        Group {
            if listed && !summary.isEmpty {
                BuildPropertyList(summary: summary, filter: $filter, showMap: { listed = false }, crew: { sheet = .crew })
                    .buildPage()
                    .onAppear { store.mapShown = false }
            } else {
                CityBuildPage(summary: summary, cityID: cityID, focus: focus, showList: { listed = true }, pickCity: { sheet = .city }, showRecords: { let key = store.cityKey(summary.city(cityID).id); store.push(.cityRecords(countryCode: key.countryCode, cityID: key.cityID)) }, showRentals: { sheet = .rentals })
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .mbClearsTabBar { Color.clear }
                    .toolbar(.hidden, for: .navigationBar)
                    .navigationBarBackButtonHidden(true)
                    .swipeBackEnabled()
                    .onAppear { store.mapShown = true }
            }
        }
        .onAppear {
            takeFocus(summary)
            takeBuilt()
        }
        .modifier(BuiltHomeWatch(built: takeBuilt))
        .onChange(of: summary.places.count) { _, _ in takeFocus(summary) }
        .onChange(of: store.mapFocus) { _, _ in takeFocus(summary) }
        .mbSheet(item: $sheet, title: { (s: BuildRootSheet) -> String in s.title }, detent: .page) { (s: BuildRootSheet) in
            if s == .rentals {
                CityPlaceRows(places: summary.places.filter { $0.rentedByCity && $0.cityID == summary.city(cityID).id }, focus: focus)
            } else if s == .crew {
                BuilderCrewSheet()
            } else {
                BuildCityPicker(cities: cityChoices(summary), chosen: summary.city(cityID).id) { (id: String) in cityID = id }
            }
        }
    }

    private func takeBuilt() {
        guard let key = store.engine?.builtHome() else { return }
        store.act { (e: inout GameEngine) in e.clearBuiltHome() }
        store.openHouse(key)
    }

    static func placeCity(_ focus: String) -> String? {
        guard focus.hasPrefix("city:") else { return nil }
        let parts = focus.dropFirst(5).split(separator: ".")
        return parts.count > 2 ? String(parts[1]) : nil
    }

    private func takeFocus(_ summary: BuildRootSummary) {
        if let id = store.mapFocus, let city = Self.placeCity(id), !summary.places.contains(where: { $0.id == id }) {
            store.mapFocus = nil
            focus = id
            cityID = city
            listed = false
            return
        }
        guard let id = store.mapFocus, let place = summary.places.first(where: { $0.id == id }) else { return }
        store.mapFocus = nil
        focus = id
        cityID = place.cityID
        listed = false
    }

    private func cityChoices(_ summary: BuildRootSummary) -> [BuildCityChoice] {
        var choices: [BuildCityChoice] = summary.cities.map { (c: PropertyCityView) -> BuildCityChoice in
            BuildCityChoice(id: c.id, name: c.name, detail: c.things.count == 1 ? "1 property" : "\(c.things.count) properties")
        }
        if !choices.contains(where: { $0.id == summary.homeCityID }) {
            choices.append(BuildCityChoice(id: summary.homeCityID, name: summary.homeCityName, detail: "Your home city"))
        }
        for place in summary.places where !choices.contains(where: { $0.id == place.cityID }) {
            choices.append(BuildCityChoice(id: place.cityID, name: place.cityName, detail: "Places for rent"))
        }
        return choices
    }
}

struct BuildCityChoice: Equatable, Identifiable {
    var id: String
    var name: String
    var detail: String
}

struct BuildCityPicker: View {
    var cities: [BuildCityChoice]
    var chosen: String
    var pick: (String) -> Void
    @Environment(\.popupClose) private var popupClose

    var body: some View {
        VStack(spacing: MB.Space.s) {
            ForEach(cities) { (c: BuildCityChoice) in
                MBChoiceRow(title: c.name, subtitle: c.detail, selected: c.id == chosen) {
                    pick(c.id)
                    popupClose?()
                }
                .accessibilityIdentifier("build-city-\(c.id)")
            }
        }
    }
}

struct CityDayLine: ScreenSummary {
    var text: String

    static func make(_ e: GameEngine) -> CityDayLine {
        let d = GameCalendar.date(week: e.state.week, dayOffset: e.state.day)
        let days: [String] = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
        let months: [String] = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
        var parts: [String] = ["\(days[d.weekday % 7]) \(d.day) \(months[d.month % 12])"]
        if Gates.isOpen(.weather, e.state, data: e.data) {
            let now = e.weatherForecast(countryCode: e.state.homeCountryCode).now
            parts += [WeatherText.word(now.kind).lowercased(), WeatherText.deg(now.temperature)]
        }
        return CityDayLine(text: parts.joined(separator: ", "))
    }
}

private struct BuiltHomeWatch: ViewModifier {
    let built: () -> Void
    @Environment(GameStore.self) private var store

    func body(content: Content) -> some View {
        content.onChange(of: store.engine?.builtHome()) { _, _ in built() }
    }
}

struct CityBuildPage: View {
    var summary: BuildRootSummary
    var cityID: String
    var focus: String?
    var showList: () -> Void
    var pickCity: () -> Void
    var showRecords: () -> Void
    var showRentals: () -> Void
    @Environment(GameStore.self) private var store
    @Environment(\.mbTabActive) private var tabActive
    @State private var latePage: LatePage?
    @State private var starterPlace: String?

    var body: some View {
        let city: PropertyCityView = summary.city(cityID)
        CityMapView(key: store.cityKey(city.id), panelHeader: AnyView(CityNeighbourPanel(town: store.cityKey(city.id), regular: AnyView(panel))), focus: starterPlace ?? cityFocus,
                    title: CityMapTitle(city: city.name, day: store.summary("map.day", live: tabActive) { (e: GameEngine) -> CityDayLine in CityDayLine.make(e) }?.text ?? "",
                                        pickCity: pickCity, showList: summary.isEmpty ? nil : showList),
                    idle: AnyView(NewPlayerHeadStart(key: store.cityKey(city.id), show: { (id: String) in starterPlace = id })))
            .modifier(LateGameMapRoutes(key: store.cityKey(city.id), page: $latePage))
    }

    private var cityFocus: String? {
        guard let focus, focus.hasPrefix("city:") else { return nil }
        return String(focus.dropFirst(5))
    }

    private func marked(_ city: String) -> [OfferedPlace] {
        summary.places.filter { $0.cityID == city && ($0.rentedByCity || $0.id == focus) }
    }

    private var isFirstCity: Bool {
        guard let e = store.engine else { return false }
        let key: CityKey = store.cityKey(summary.city(cityID).id)
        return e.data.countries.resolve(key.countryCode, orHome: e.state.homeCountryCode).cities.first?.id == key.cityID
    }

    private var held: Int {
        store.cityMapSummary(store.cityKey(summary.city(cityID).id))?.read?.places.filter { $0.status == .mine }.count ?? 0
    }

    private var panel: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            let shown: [OfferedPlace] = marked(summary.city(cityID).id)
            let focused: [OfferedPlace] = shown.filter { $0.id == focus }
            if !focused.isEmpty { CityPlaceRows(places: focused, focus: focus) }
            if shown.contains(where: { $0.rentedByCity }) {
                Button("Rented out by the city (\(shown.filter { $0.rentedByCity }.count))") { showRentals() }
                    .buttonStyle(BuildButtonStyle(kind: .outline))
                    .accessibilityIdentifier("build-city-rentals")
            }
            if !summary.isEmpty {
                worth
            } else if held == 0 {
                empty
            } else {
                BuildNote(text: held == 1 ? "You rent 1 place here." : "You rent \(held) places here.")
            }
            actions
            LateGameMapRow(showsWall: isFirstCity) { (p: LatePage) in latePage = p }
            Button("Built together") {
                MBHaptics.play(.tick)
                let key = store.cityKey(summary.city(cityID).id)
                store.push(.sharedBuild(.city(countryCode: key.countryCode, cityID: key.cityID)))
            }
            .buttonStyle(BuildButtonStyle(kind: .outline))
            .accessibilityIdentifier("build-together")
            Button("My home") {
                MBHaptics.play(.tick)
                store.openHouse()
            }
            .buttonStyle(BuildButtonStyle(kind: .outline))
            .accessibilityIdentifier("build-my-home")
        }
    }

    private var empty: some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text("You own no property yet.").mbFace(15, 800)
            BuildNote(text: "Tap a free place on the map to rent or buy it.")
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("build-empty")
    }

    private var worth: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .bottom, spacing: MB.Space.s) {
                total
                Spacer(minLength: MB.Space.s)
                flows(.trailing)
            }
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                total
                flows(.leading)
            }
        }
    }

    private var total: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Your property is worth").mbFace(11, 600, MB.inkSoft)
            Text(store.compact(summary.totalValue)).mbFace(19, 800, MB.ink, .figure).lineLimit(1).minimumScaleFactor(0.5)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("build-worth")
    }

    private func flows(_ alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: MB.Space.xxs) {
            Text("+\(store.buildMoney(summary.monthlyRent)) rent a month").mbFace(12, 700, MB.gain)
            if summary.dailyPayments > 0 { Text("\(store.buildMoney(summary.dailyPayments)) to pay a day").mbFace(12, 700) }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
    }

    private var actions: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: MB.Space.s) {
                buy
                rent
                records
            }
            VStack(spacing: MB.Space.s) {
                buy
                rent
                records
            }
        }
        .coachAnchor(.mapActions)
    }

    private var buy: some View {
        Button("Buy land") {
            MBHaptics.play(.tick)
            store.push(.findLand(nil))
        }
        .buttonStyle(BuildButtonStyle())
        .accessibilityIdentifier("build-buy-plot")
    }

    private var rent: some View {
        Button("Rent a place") {
            MBHaptics.play(.tick)
            store.push(.rentPlaces)
        }
        .buttonStyle(BuildButtonStyle(kind: .outline))
        .accessibilityIdentifier("build-rent-place")
    }

    private var records: some View {
        Button("City") {
            MBHaptics.play(.tick)
            showRecords()
        }
        .buttonStyle(BuildButtonStyle(kind: .outline))
        .accessibilityIdentifier("city-records-open")
    }
}

struct BuildThingRows: View {
    var things: [PropertyThing]
    @Environment(GameStore.self) private var store
    @Environment(\.mbPalette) private var palette

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(things.enumerated()), id: \.element.id) { (index: Int, thing: PropertyThing) in
                if index > 0 { Rectangle().fill(palette.hair).frame(height: MB.Stroke.hair) }
                row(thing)
            }
        }
    }

    private func tint(_ thing: PropertyThing) -> Color {
        if thing.frozen { return MB.loss }
        switch thing.status {
        case .building: return MB.caution
        case .business, .livedIn: return MB.ink
        default: return MB.gain
        }
    }

    private func row(_ thing: PropertyThing) -> some View {
        Button {
            MBHaptics.play(.tick)
            store.push(thing.route)
        } label: {
            HStack(spacing: MB.Space.l) {
                IsoThing(shape: thing.shape)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(thing.title).mbFace(14, 700).lineLimit(2)
                    Text(thing.line).mbFace(12, 500, MB.inkSoft).lineLimit(2)
                }
                Spacer(minLength: MB.Space.xs)
                Text(thing.figure(money: { (v: Double) -> String in store.buildMoney(v) })).mbFace(13, 700, tint(thing), .figure).lineLimit(1).minimumScaleFactor(0.6)
            }
            .padding(.vertical, MB.Space.s)
            .frame(maxWidth: .infinity, minHeight: 62, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(thing.id)
    }
}

struct BuildPropertyList: View {
    var summary: BuildRootSummary
    @Binding var filter: PropertyFilter
    var showMap: () -> Void
    var crew: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            header
            chips
            MBScroll {
                ForEach(PropertyGroup.allCases, id: \.self) { (g: PropertyGroup) in
                    section(g)
                }
                if summary.builders > 0 {
                    Button("Builder crew, \(summary.builders)", action: crew)
                        .buttonStyle(BuildButtonStyle(kind: .outline))
                        .accessibilityIdentifier("build-crew")
                }
            }
        }
    }

    private var header: some View {
        HStack(spacing: MB.Space.s) {
            Text("Your property")
                .mbFace(19, 800, MB.ink, .title)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: MB.Space.s)
            MBAppTools(place: "Map")
            Button(action: showMap) {
                MBIconView(.pin, size: MB.Icon.l, color: MB.ink)
                    .frame(width: MB.Space.touch, height: MB.Space.touch)
                    .contentShape(Rectangle())
            }
            .buttonStyle(MBPressStyle())
            .accessibilityLabel("Show on the map")
            .accessibilityIdentifier("build-show-map")
        }
        .padding(.horizontal, MB.Space.page)
        .padding(.top, MB.Space.s)
    }

    private var chips: some View {
        MBHScroll {
            HStack(spacing: MB.Space.s) {
                ForEach(PropertyFilter.allCases, id: \.self) { (f: PropertyFilter) in
                    BuildChip(title: "\(f.rawValue) \(summary.things.filter { f.keeps($0) }.count)", selected: f == filter, identifier: "build-filter-\(f.rawValue)") { filter = f }
                }
            }
            .padding(.horizontal, MB.Space.page)
        }
        .padding(.vertical, MB.Space.s)
    }

    @ViewBuilder private func section(_ group: PropertyGroup) -> some View {
        let things: [PropertyThing] = summary.things.filter { $0.group == group && filter.keeps($0) }
        if !things.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                Text(group.rawValue).mbFace(13, 700, MB.inkSoft).accessibilityAddTraits(.isHeader)
                BuildThingRows(things: things)
            }
        }
    }
}
