import SwiftUI
import GameCore
import Property
import Simulation

enum CityMapPictures {
    static func styled(_ kind: CityPlaceKind) -> Bool { [.shopBuilding, .office, .house].contains(kind) }

    static func art(_ read: CityPlaceRead, engine: GameEngine) -> CityMapArt? {
        var name: String?
        if read.status == .mine, let ref = engine.state.cityRecord(placeID: read.id)?.ref, ref.kind == .building,
           let built = engine.buildBuilding(ref.id) {
            name = buildingName(style: read.style, kind: built.kind, floors: built.floors, trade: read.holder?.trade)
        } else {
            name = BuildingArt.name(style: styled(read.place.kind) ? read.style : nil, floors: max(read.place.floors, 1),
                                    trade: read.status == .free ? nil : read.holder?.trade)
        }
        return name.flatMap { (n: String) -> CityMapArt? in SpriteShelf.shared.aspect(n).map { CityMapArt(name: n, aspect: $0) } }
    }

    static func buildingName(style: String?, kind: BuildingKind, floors: Int, trade: String?) -> String? {
        let townhouse: Bool = [.house, .apartments, .mansion, .shop, .restaurant, .office, .casino].contains(kind)
        return BuildingArt.name(style: townhouse ? style : nil, floors: max(floors, 1), trade: trade ?? (kind == .hotel ? "hotel" : nil))
    }
}

extension GameStore {
    func buildingPicture(_ ref: AssetRef, kind: BuildingKind, floors: Int) -> String? {
        guard let engine else { return nil }
        let place: CityPlace? = engine.cityPlace(of: ref)
        let spot = cityKey(of: ref)
        let chosen: String? = spot.flatMap { (s: (key: CityKey, placeID: String)) -> String? in
            CityShared.shared.town(s.key)?.browse.holders.first { $0.placeID == s.placeID }?.style
        }
        let trade: String? = engine.state.holdings.record(ref)?.usedBy.flatMap { engine.state.company($0)?.type }
        return CityMapPictures.buildingName(style: chosen ?? place?.style, kind: kind, floors: floors, trade: trade)
    }
}

struct BuildingPicture: View {
    var art: String
    var height: CGFloat = 180

    var body: some View {
        GeometryReader { (space: GeometryProxy) in
            ArtImage(source: ArtIndex.url(art).map { ArtSource.file($0) }, size: CGSize(width: space.size.width, height: height),
                     contentMode: .fit, shape: .rounded(0)) { EmptyView() }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}
