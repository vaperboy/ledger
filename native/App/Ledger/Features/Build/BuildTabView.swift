import SwiftUI
import GameCore
import Countries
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
    @State private var sheet: BuildRootSheet?
    @State private var listed = false
    @State private var cityID = ""
    @State private var focus: String?
    @State private var filter: PropertyFilter = .all

    var body: some View {
        let summary: BuildRootSummary = store.summary("build.root") { (e: GameEngine) -> BuildRootSummary in BuildRootSummary.make(e) } ?? BuildRootSummary()
        Group {
            if listed && !summary.isEmpty {
                BuildPropertyList(summary: summary, filter: $filter, showMap: { listed = false }, crew: { sheet = .crew })
            } else {
                BuildOverviewMap(summary: summary, cityID: cityID, focus: focus, showList: { listed = true }, pickCity: { sheet = .city }, showRentals: { sheet = .rentals })
            }
        }
        .buildPage()
        .onAppear {
            takeFocus(summary)
            takeBuilt()
        }
        .onChange(of: store.engine?.builtHome()) { _, _ in takeBuilt() }
        .onChange(of: store.mapFocus) { _, _ in takeFocus(summary) }
        .mbSheet(item: $sheet, title: { (s: BuildRootSheet) -> String in s.title }, detent: .full) { (s: BuildRootSheet) in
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

    private func takeFocus(_ summary: BuildRootSummary) {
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

struct BuildTopControls: View {
    var cityName: String
    var showsList: Bool
    var pickCity: () -> Void
    var showList: () -> Void
    @Environment(\.mbPalette) private var palette

    var body: some View {
        HStack(spacing: MB.Space.s) {
            Button(action: pickCity) {
                HStack(spacing: MB.Space.snug) {
                    Text(cityName).mbFace(15, 800).lineLimit(1).minimumScaleFactor(0.7)
                    MBIconView(.chevronUpChevronDown, size: MB.Icon.s, color: MB.ink)
                }
                .padding(.horizontal, MB.Space.page)
                .frame(minHeight: MB.Space.touch)
                .background(RoundedRectangle(cornerRadius: MB.Radius.control, style: .continuous).fill(palette.surface))
                .mbMapShadow()
            }
            .buttonStyle(MBPressStyle())
            .accessibilityIdentifier("build-city")
            Spacer(minLength: MB.Space.s)
            HStack(spacing: 0) {
                MBAppTools(place: "Map")
                if showsList {
                    Button(action: showList) {
                        MBIconView(.list, size: MB.Icon.l, color: MB.ink)
                            .frame(width: MB.Space.touch, height: MB.Space.touch)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(MBPressStyle())
                    .accessibilityLabel("Show as a list")
                    .accessibilityIdentifier("build-show-list")
                }
            }
            .background(RoundedRectangle(cornerRadius: MB.Radius.control, style: .continuous).fill(palette.surface))
            .mbMapShadow()
        }
        .padding(.horizontal, MB.Space.page)
    }
}

struct BuildOverviewMap: View {
    var summary: BuildRootSummary
    var cityID: String
    var focus: String?
    var showList: () -> Void
    var pickCity: () -> Void
    var showRentals: () -> Void
    @Environment(GameStore.self) private var store
    @Environment(\.mbPalette) private var palette

    var body: some View {
        let city: PropertyCityView = summary.city(cityID)
        GeometryReader { (screen: GeometryProxy) in
            ScrollView {
                VStack(spacing: 0) {
                    BuildThingsMap(city: city, places: marked(city.id), focus: focus, open: open, group: { showList() }, rentals: showRentals)
                        .overlay(alignment: .top) {
                            BuildTopControls(cityName: city.name, showsList: !summary.isEmpty, pickCity: pickCity, showList: showList)
                                .padding(.top, max(screen.safeAreaInsets.top, MB.Space.l) + MB.Space.xs)
                        }
                    panel
                        .padding(.top, -MB.Space.stageSide)
                }
            }
            .scrollIndicators(.hidden)
            .ignoresSafeArea(edges: .top)
            .preference(key: MBBarBackingKey.self, value: palette.look.raised)
        }
    }

    private func marked(_ city: String) -> [CityPlace] {
        summary.places.filter { $0.cityID == city && ($0.rentedByCity || $0.id == focus) }
    }

    private func open(_ thing: PropertyThing) {
        MBHaptics.play(.tick)
        if case .building(let id) = thing.route, store.engine?.home(buildingID: id) != nil {
            store.openHome(buildingID: id)
        } else {
            store.push(thing.route)
        }
    }

    private var panel: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            let shown: [CityPlace] = marked(summary.city(cityID).id)
            let focused: [CityPlace] = shown.filter { $0.id == focus }
            if !focused.isEmpty { CityPlaceRows(places: focused, focus: focus) }
            if shown.contains(where: { $0.rentedByCity }) {
                Button("Rented out by the city (\(shown.filter { $0.rentedByCity }.count))") { showRentals() }
                    .buttonStyle(BuildButtonStyle(kind: .outline))
                    .accessibilityIdentifier("build-city-rentals")
            }
            if summary.isEmpty {
                empty
            } else {
                worth
                BuildThingRows(things: summary.highlights)
            }
            actions
            Button("My home") {
                MBHaptics.play(.tick)
                store.openHouse()
            }
            .buttonStyle(BuildButtonStyle(kind: .outline))
            .accessibilityIdentifier("build-my-home")
        }
        .padding(MB.Space.stageSide)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(alignment: .top) {
            UnevenRoundedRectangle(topLeadingRadius: MBLandShape.sheet, topTrailingRadius: MBLandShape.sheet, style: .continuous).fill(palette.look.raised).mbSheetShadow()
                .padding(.bottom, -MBLandShape.runOff)
        }
    }

    private var empty: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("You own no property yet.").mbFace(19, 800)
            BuildNote(text: "Buy a plot of land, build on it, then live there, work there or rent it out.")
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
            VStack(alignment: .leading, spacing: MB.Space.s) {
                total
                flows(.leading)
            }
        }
    }

    private var total: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Your property is worth").mbFace(12, 500, MB.inkSoft)
            Text(store.compact(summary.totalValue)).mbFace(29, 800, MB.ink, .figure).lineLimit(1).minimumScaleFactor(0.5)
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
            HStack(spacing: MB.Space.m) {
                buy
                rent
            }
            VStack(spacing: MB.Space.s) {
                buy
                rent
            }
        }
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
}

struct BuildThingsMap: View {
    var city: PropertyCityView
    var places: [CityPlace]
    var focus: String?
    var open: (PropertyThing) -> Void
    var group: () -> Void
    var rentals: () -> Void
    @Environment(GameStore.self) private var store

    var body: some View {
        BuildCityMap(city: city.id, tint: BuildMapTint(selected: places.first { $0.id == focus }?.district))
            .frame(maxWidth: .infinity)
            .aspectRatio(BuildMapLayout.size, contentMode: .fit)
            .overlay {
                GeometryReader { (geo: GeometryProxy) in
                    markers(scale: geo.size.width / BuildMapLayout.size.width)
                }
            }
    }

    private func markers(scale: CGFloat) -> some View {
        let items: [BuildMapItem] = city.things.map { (t: PropertyThing) -> BuildMapItem in
            BuildMapItem(id: t.id, district: t.district, family: String(describing: t.shape))
        }
        let offered: [BuildMapItem] = places.map { (p: CityPlace) -> BuildMapItem in BuildMapItem(id: p.id, district: p.district, family: "rental") }
        let found: [BuildMapMarker] = BuildMapLayout.markers(items + offered, city: city.id)
        return ZStack {
            ForEach(BuildMapLayout.districts(city: city.id), id: \.name) { (d: BuildMapDistrict) in
                BuildMapLabel(title: d.name)
                    .position(x: d.labelAt.x * scale, y: d.labelAt.y * scale)
                    .accessibilityHidden(true)
            }
            ForEach(found) { (marker: BuildMapMarker) in
                markerButton(marker)
                    .modifier(BuildRise())
                    .position(x: marker.point.x * scale, y: marker.point.y * scale)
            }
        }
    }

    @ViewBuilder private func markerButton(_ marker: BuildMapMarker) -> some View {
        if let thing = city.things.first(where: { $0.id == marker.itemIDs.first }) {
            Button {
                if marker.count > 1 { group() } else { open(thing) }
            } label: {
                VStack(spacing: 0) {
                    IsoThing(shape: thing.shape)
                        .overlay(alignment: .topTrailing) { if marker.count > 1 { badge(marker.count) } }
                    if marker.count == 1, case .building(let progress, _) = thing.status {
                        BuildMapLabel(title: "\(Figures.percent(progress, decimals: 0)) built")
                    }
                }
                .frame(minWidth: MB.Space.touch, minHeight: MB.Space.touch)
                .contentShape(Rectangle())
            }
            .buttonStyle(MBPressStyle())
            .accessibilityLabel(marker.count > 1 ? "\(marker.count) properties in \(marker.district)" : "\(thing.title), \(thing.line)")
            .accessibilityIdentifier(thing.id)
        } else if let place = places.first(where: { $0.id == marker.itemIDs.first }) {
            Button {
                MBHaptics.play(.tick)
                if marker.count > 1 { rentals() } else { store.openApp(.airStay, request: .airStayListing(place.id)) }
            } label: {
                IsoThing(shape: .flats)
                    .opacity(0.55)
                    .overlay(alignment: .topTrailing) { if marker.count > 1 { badge(marker.count) } }
                    .frame(minWidth: MB.Space.touch, minHeight: MB.Space.touch)
                    .contentShape(Rectangle())
            }
            .buttonStyle(MBPressStyle())
            .accessibilityLabel(marker.count > 1 ? "\(marker.count) places for rent in \(marker.district)" : "For rent, \(place.title)")
            .accessibilityIdentifier("build-rental-\(place.id)")
        }
    }

    private func badge(_ count: Int) -> some View {
        Text("\(count)")
            .mbFace(11, 800, MBLandTone.halo, .figure)
            .padding(.horizontal, MB.Space.snug)
            .padding(.vertical, MB.Space.xxs)
            .background(Capsule().fill(MBLandTone.label))
            .dynamicTypeSize(...DynamicTypeSize.large)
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
