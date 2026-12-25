import SwiftUI
import GameCore
import Businesses
import Simulation

struct FoundingMapPage: View {
    static let coachRoom: CGFloat = 112
    static let pickArea: CGFloat = 220

    @Environment(GameStore.self) private var store
    var need: CityPlaceNeed
    var tradeID: String
    var size: Double
    var chosen: (FoundingPlace) -> Void
    var back: () -> Void
    var asList: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            if store.tutorialStep?.isFounding == true { Color.clear.frame(height: Self.coachRoom) }
            header
            CityPlacePicker(need: need) { (choice: CityPlaceChoice) in pick(choice) }
                .overlay(alignment: .bottom) {
                    Color.clear
                        .frame(maxWidth: .infinity)
                        .frame(height: Self.pickArea)
                        .allowsHitTesting(false)
                        .coachAnchor(.cityPicker)
                }
        }
        .mbClearsTabBar { MBGround() }
        .toolbar(.hidden, for: .navigationBar)
        .navigationBarBackButtonHidden(true)
    }

    private var header: some View {
        HStack(spacing: MB.Space.s) {
            MBRoundButton(icon: .back, label: "Back", size: 32) { back() }
                .coachAnchor(.back)
                .accessibilityIdentifier("back-button")
            Text("Pick a place").mbText(.name, color: MB.ink).lineLimit(1).minimumScaleFactor(0.7).accessibilityAddTraits(.isHeader)
            Spacer(minLength: MB.Space.s)
            Button("Show as a list") { asList() }
                .buttonStyle(MBQuietButtonStyle())
                .accessibilityIdentifier("founding-map-list")
        }
        .padding(.horizontal, MB.Space.page)
        .padding(.vertical, MB.Space.xs)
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
                            asList: { onMap = false })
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
