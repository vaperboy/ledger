import SwiftUI
import GameCore
import Businesses
import Simulation

struct FoundingMapPage: View {
    static let coachRoom: CGFloat = 112
    static let pickArea: CGFloat = 220

    @Environment(GameStore.self) private var store
    @State private var choosingCity = false
    var need: CityPlaceNeed
    var tradeID: String
    var size: Double
    var chosen: (FoundingPlace) -> Void
    var back: () -> Void
    var asList: () -> Void
    var headline = "Places that fit you"
    var city = ""
    var cities: [CityChoice] = []
    var pickCity: (String) -> Void = { _ in }

    var body: some View {
        VStack(spacing: 0) {
            if store.tutorialStep?.isFounding == true { Color.clear.frame(height: Self.coachRoom) }
            header
            if choosingCity { cityRow }
            CityPlacePicker(need: need) { (choice: CityPlaceChoice) in pick(choice) }
                .overlay(alignment: .bottom) {
                    Color.clear
                        .frame(maxWidth: .infinity)
                        .frame(height: Self.pickArea)
                        .allowsHitTesting(false)
                        .coachAnchor(.cityPicker)
                }
            list
        }
        .mbClearsTabBar { MBGround() }
        .toolbar(.hidden, for: .navigationBar)
        .navigationBarBackButtonHidden(true)
    }

    private var cityRow: some View {
        WrapRow(spacing: MB.Space.s) {
            ForEach(cities.filter(\.choosable)) { (c: CityChoice) in
                MBChip(title: c.name, isSelected: c.name == city) {
                    choosingCity = false
                    pickCity(c.id)
                }
                .accessibilityIdentifier("founding-map-city-" + c.id)
            }
        }
        .padding(.horizontal, MB.Space.page)
        .padding(.bottom, MB.Space.xs)
    }

    private var header: some View {
        HStack(spacing: MB.Space.s) {
            MBRoundButton(icon: .back, label: "Back", size: 32) { back() }
                .coachAnchor(.back)
                .accessibilityIdentifier("back-button")
            Text("Pick a place").mbText(.name, color: MB.ink).lineLimit(1).minimumScaleFactor(0.7).accessibilityAddTraits(.isHeader)
            Spacer(minLength: MB.Space.s)
            Text(FoundCompanyScreen.stepLine(.place)).mbText(.caption, color: MB.inkSoft)
            if !cities.isEmpty {
                Button {
                    MBHaptics.play(.tick)
                    choosingCity.toggle()
                } label: {
                    HStack(spacing: MB.Space.xxs) {
                        Text(city).mbText(.buttonS, color: MB.ink).lineLimit(1).minimumScaleFactor(0.7)
                        MBIconView(.chevronUpChevronDown, size: MB.Icon.s, color: MB.ink)
                    }
                    .frame(minHeight: MB.Space.touch)
                    .contentShape(Rectangle())
                }
                .buttonStyle(MBPressStyle())
                .accessibilityIdentifier("founding-map-city")
            }
        }
        .padding(.horizontal, MB.Space.page)
        .padding(.vertical, MB.Space.xs)
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text(headline).mbText(.cardTitle, color: MB.ink).fixedSize(horizontal: false, vertical: true)
            Text("The prices are rent for a month. Tap one to look.").mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            Button("See them in a list") { asList() }
                .buttonStyle(MBSecondaryButtonStyle(size: .large))
                .accessibilityIdentifier("founding-map-list")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, MB.Space.page)
        .padding(.vertical, MB.Space.s)
        .background(MBInk(MB.ground))
    }

    private func pick(_ choice: CityPlaceChoice) {
        guard let e = store.engine else { return }
        let spot: FoundingPlace = e.foundingPlace(placeID: choice.placeID, cityID: choice.cityID, countryCode: choice.countryCode, address: choice.address,
                                                  monthlyRent: choice.monthlyRent, price: choice.price)
        if let why = e.foundingPlaceRefusal(spot, tradeID: tradeID, size: size) {
            MBHaptics.play(.refuse)
            store.tell("", why, tone: "warn")
            return
        }
        MBHaptics.play(.select)
        MBSound.play(.select)
        chosen(spot)
    }
}

extension FoundCompanyScreen {
    var mapNeed: CityPlaceNeed? {
        guard let e = store.engine, summary?.plan?.premisesKind == .place, let trade = e.data.catalog[draft.tradeID],
              let use = PremisesExtras.wantedPlaceKind(trade) else { return nil }
        return CityPlaceNeed(trade: draft.tradeID, use: use, cityID: draft.cityID, countryCode: e.homeCountry.code)
    }

    private var mapHeadline: String {
        let free: Int = summary?.plan?.options.filter { $0.unavailable == nil }.count ?? 0
        let name: String = (store.engine?.data.catalog[draft.tradeID]?.name ?? "business").lowercased()
        return free > 0 ? "\(free) free \(free == 1 ? "place fits" : "places fit") a \(name)" : "Tap a place on the map"
    }

    @ViewBuilder var foundingMap: some View {
        if let e = store.engine, let need = mapNeed, let size = draft.size(e) {
            FoundingMapPage(need: need, tradeID: draft.tradeID, size: size,
                            chosen: { (spot: FoundingPlace) in
                                draft.pick = .onMap(spot, buy: false)
                                onMap = false
                            },
                            back: {
                                onMap = false
                                withAnimation(MBMotion.enter) { step = .about }
                            },
                            asList: { onMap = false },
                            headline: mapHeadline,
                            city: summary?.cityName ?? "",
                            cities: summary?.cities ?? [],
                            pickCity: { (id: String) in pickCity(id) })
        }
    }
}

struct FoundingMapDoor: View {
    var open: () -> Void

    var body: some View {
        Button("Choose on the city map") { MBHaptics.play(.tick); open() }
            .buttonStyle(MBSecondaryButtonStyle())
            .accessibilityIdentifier("founding-on-map")
    }
}
