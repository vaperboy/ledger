import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

struct OfferedPlace: Equatable, Sendable, Identifiable {
    var id: String
    var cityID: String
    var cityName: String
    var title: String
    var district: String
    var squareMetres: Double
    var price: Double
    var isSale: Bool
    var rentedByCity: Bool

    static func all(_ e: GameEngine, towns: [String: CityTownState] = [:]) -> [OfferedPlace] {
        e.placeDirectory(towns: towns).map { (o: PlaceMarket.Offer) -> OfferedPlace in
            OfferedPlace(id: o.id, cityID: o.cityID, cityName: o.cityName, title: o.title,
                      district: o.fromCity ? o.listing.name : BuildMapLayout.district(of: o.listing.building, city: o.cityID),
                      squareMetres: o.listing.squareMetres, price: o.price, isSale: o.isSale, rentedByCity: o.fromCity)
        }
    }
}

struct CityPlaceRows: View {
    var places: [OfferedPlace]
    var focus: String?
    @Environment(GameStore.self) private var store
    @Environment(\.popupClose) private var popupClose

    var body: some View {
        VStack(spacing: 0) {
            ForEach(places) { (p: OfferedPlace) in
                Button { open(p) } label: {
                    HStack(spacing: MB.Space.m) {
                        VStack(alignment: .leading, spacing: MB.Space.xxs) {
                            Text(p.title).mbText(.bodyStrong, color: MB.ink)
                            Text("\(p.district) \u{00B7} \(BuildText.size(p.squareMetres)) \u{00B7} \(store.buildMoney(p.price))\(p.isSale ? "" : " a month")")
                                .mbText(.caption, color: MB.inkSoft)
                        }
                        .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: MB.Space.s)
                        if p.id == focus { MBStatusPill(text: "This one", state: .live) }
                        MBIconView(.chevron, size: 14, color: MB.inkFaint)
                    }
                    .padding(.vertical, MB.Space.s)
                    .frame(maxWidth: .infinity, minHeight: MB.Space.touch)
                    .contentShape(Rectangle())
                }
                .buttonStyle(MBRowButtonStyle())
                .overlay(alignment: .bottom) { MBHairline() }
                .accessibilityIdentifier("build-place-\(p.id)")
            }
        }
    }

    private func open(_ p: OfferedPlace) {
        MBHaptics.play(.tick)
        popupClose?()
        store.openApp(.airStay, request: .airStayListing(p.id))
    }
}

struct PublishedPlaceCard: View {
    var row: MarketListingRow
    @Environment(GameStore.self) private var store

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Published for rent").mbFace(14, 700)
            BuildNote(text: "\(store.unitPrice(row.unitPrice)) a month, waiting for a tenant. \(TradeWords.daysLeft(row.daysLeft))")
            Button("Open in AirStay") {
                MBHaptics.play(.tick)
                store.openApp(.airStay, request: .airStayLetting(row.id))
            }
            .buttonStyle(BuildButtonStyle())
            .accessibilityIdentifier("build-open-listing")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension GameStore {
    func cityListingRequest(_ place: CityPlaceRead) -> AppRequest? {
        if let offer = place.offer {
            let listed: Bool = engine?.placeOffer(id: offer.offerID, towns: CityShared.shared.states) != nil
            return !offer.isSale && listed ? .airStayListing(offer.offerID) : nil
        }
        guard place.status == .mine, let ref = engine?.state.cityRecord(placeID: place.id)?.ref,
              engine?.state.holdings.record(ref)?.usedBy == nil, let row = publishedListing(ref) else { return nil }
        return .airStayLetting(row.id)
    }

    func publishedListing(_ ref: AssetRef) -> MarketListingRow? {
        engine?.myPlaceListings().first { $0.assets.contains(ref) }
    }
}
