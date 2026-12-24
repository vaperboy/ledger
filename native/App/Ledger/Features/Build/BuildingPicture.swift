import SwiftUI
import GameCore
import Property
import Simulation

enum CityMapPictures {
    static func art(_ read: CityPlaceRead, engine: GameEngine) -> ArtShape? {
        let index = BuildingArtIndex.bundled
        let country: String = String(read.id.split(separator: ".").first ?? "")
        let record = read.status == .mine ? engine.state.cityRecord(placeID: read.id) : nil
        var floors: Int = max(read.place.floors, 1)
        if let ref = record?.ref {
            if ref.kind == .plot {
                return engine.buildProjectProgress(onPlot: ref).flatMap { index.site(progress: $0) }.map { index.shape($0, floors: 0) }
            }
            if let built = engine.buildBuilding(ref.id) { floors = built.floors }
        }
        if read.place.floorM2 == 0 && record == nil { return nil }
        let owned: Bool = read.holder?.tenure == .own
        let chosen: String? = record.flatMap { engine.buildStyle(of: $0.ref)?.style }
        let working: String? = read.place.kind == .warehouse ? "wholesale" : read.place.kind == .farm ? "farm" : nil
        let sprite: ArtSprite? = index.company(trade: owned ? read.holder?.trade ?? working : working)
            ?? index.house(country: country, style: chosen ?? read.style, floors: floors, seed: CityHash.text(read.id))
        return sprite.map { index.shape($0, floors: floors) }
    }

    static func sign(_ read: CityPlaceRead, engine: GameEngine) -> String? {
        guard read.status != .free, read.holder?.tenure == .lease, let holder = read.holder else { return nil }
        let own: String? = holder.companyKey.flatMap { key in engine.state.companies.first { "own.\($0.id)" == key }?.name }
        return own ?? holder.company
    }
}

extension GameStore {
    func buildingPicture(_ ref: AssetRef, kind: BuildingKind, floors: Int) -> ArtShape? {
        guard let engine, let place = engine.buildStyle(of: ref) else { return nil }
        let index = BuildingArtIndex.bundled
        let spot = cityKey(of: ref)
        let listed: String? = spot.flatMap { (s: (key: CityKey, placeID: String)) -> String? in
            CityShared.shared.town(s.key)?.browse.holders.first { $0.placeID == s.placeID }?.style
        }
        let style: String = place.style ?? listed ?? engine.cityPlace(of: ref)?.style ?? CityTuning.bundled.styles(country: place.country).first?.id ?? ""
        let record = engine.state.holdings.record(ref)
        let trade: String? = ref.kind == .building && record?.owner == engine.state.playerOwner
            ? record?.usedBy.flatMap { engine.state.company($0)?.type } : nil
        let seed: Int = CityHash.text(spot?.placeID ?? "\(place.country).\(ref.id)")
        let sprite: ArtSprite? = index.company(trade: trade ?? BuildingArtKind.trade(kind))
            ?? index.house(country: place.country, style: style, floors: floors, seed: seed)
        return sprite.map { index.shape($0, floors: floors) }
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
        .task(id: "\(art.name).\(art.floors)") {
            let name: String = art.name
            let floors: Int = art.floors
            let pixels: Int = Int(max(art.width, art.height))
            image = await Task.detached { SpriteShelf.shared.image(name, floors: floors, pixels: pixels) }.value
        }
        .accessibilityHidden(true)
    }
}
