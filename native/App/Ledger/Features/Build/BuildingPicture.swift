import SwiftUI
import GameCore
import Property
import Simulation

extension GameStore {
    func buildingPicture(_ ref: AssetRef, kind: BuildingKind, floors: Int) -> ArtShape? {
        guard let engine, let place = engine.buildStyle(of: ref) else { return nil }
        if let looked = PlaceLooks.art(engine, ref: ref, country: place.country) { return looked }
        guard let composer = BuildingComposer.bundled else { return nil }
        let spot = cityKey(of: ref)
        let listed: String? = spot.flatMap { (s: (key: CityKey, placeID: String)) -> String? in
            CityShared.shared.town(s.key)?.browse.holders.first { $0.placeID == s.placeID }?.style
        }
        let style: String = place.style ?? listed ?? engine.cityPlace(of: ref)?.style ?? CityTuning.bundled.styles(country: place.country).first?.id ?? ""
        let record = engine.state.holdings.record(ref)
        let used: String? = ref.kind == .building && record?.owner == engine.state.playerOwner
            ? record?.usedBy.flatMap { engine.state.company($0)?.type } : nil
        let trade: String? = used ?? BuildingArtKind.trade(kind)
        let seed: Int = CityHash.text(spot?.placeID ?? "\(place.country).\(ref.id)")
        let cityPlace: CityPlace? = engine.cityPlace(of: ref)
        let side: Int = cityPlace?.side ?? 2
        if kind == .house || kind == .mansion {
            return composer.home(country: place.country, floorM2: cityPlace?.floorM2 ?? (kind == .mansion ? 400 : 120), side: side)
        }
        let request = BuildingRequest(country: place.country, style: style, floors: floors, floorM2: cityPlace?.floorM2 ?? 0, side: side,
                                      seed: seed, tenants: trade.map { [$0] } ?? [])
        return composer.company(trade: trade, request: request) ?? composer.building(request, look: composer.look(request, near: []))
    }
}

enum BuildingArtKind {
    static func trade(_ kind: BuildingKind) -> String? {
        switch kind {
        case .hotel: return "hotel"
        case .casino: return "casino"
        case .restaurant: return "restaurant"
        case .factory, .dataCentre: return "factory"
        case .warehouse: return "wholesale"
        case .farm: return "farm"
        case .parking: return "parking"
        case .house, .apartments, .mansion, .shop, .office: return nil
        }
    }
}

struct BuildingPicture: View {
    var art: ArtShape
    var height: CGFloat = 180
    @State private var image: CGImage?

    var body: some View {
        ZStack {
            if let image {
                Image(decorative: image, scale: 1).resizable().scaledToFit()
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .task(id: art.name) {
            let wanted: ArtShape = art
            let pixels: Int = Int(max(art.width, art.height))
            image = await Task.detached { SpriteShelf.shared.image(wanted, pixels: pixels) }.value
        }
        .accessibilityHidden(true)
    }
}
