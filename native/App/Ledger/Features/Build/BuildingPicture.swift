import SwiftUI
import GameCore
import Property
import Simulation

extension GameStore {
    func buildingPicture(_ ref: AssetRef, kind: BuildingKind, floors: Int, trying: String? = nil) -> ArtShape? {
        guard let engine, let place = engine.buildStyle(of: ref) else { return nil }
        if trying == nil, let looked = PlaceLooks.art(engine, ref: ref, country: place.country) { return looked }
        guard let composer = BuildingComposer.bundled else { return nil }
        let spot = cityKey(of: ref)
        let listed: String? = spot.flatMap { (s: (key: CityKey, placeID: String)) -> String? in
            CityShared.shared.town(s.key)?.browse.holders.first { $0.placeID == s.placeID }?.style
        }
        let base: String? = engine.cityPlace(of: ref)?.style ?? CityTuning.bundled.styles(country: place.country).first?.id
        let style: String = trying ?? CityHomePictures.worn(listed: listed, built: place.style, base: base) ?? ""
        let record = engine.state.holdings.record(ref)
        let used: String? = ref.kind == .building && record?.owner == engine.state.playerOwner
            ? record?.usedBy.flatMap { engine.state.company($0)?.type } : nil
        let trade: String? = used ?? BuildingArtKind.trade(kind)
        let seed: Int = CityHash.text(spot?.placeID ?? "\(place.country).\(ref.id)")
        let cityPlace: CityPlace? = engine.cityPlace(of: ref)
        let side: Int = cityPlace?.side ?? 2
        if kind == .house || kind == .mansion {
            let picks: [CityHomePictures.Choice] = CityHomePictures.ranked(country: place.country, floorM2: homeArea(ref, kind: kind, floors: floors, city: cityPlace),
                                                                           floors: floors, id: spot?.placeID ?? "\(place.country).\(ref.id)")
            let turn: Int = CityHomePictures.turn(style: style, base: base, country: place.country)
            return CityHomePictures.turned(picks, by: turn).lazy.compactMap { composer.home(country: $0.country, floorM2: CityHomePictures.sizes[$0.level - 1], side: side) }.first
        }
        let request = BuildingRequest(country: place.country, style: style, floors: floors, floorM2: cityPlace?.floorM2 ?? 0, side: side,
                                      seed: seed, tenants: trade.map { [$0] } ?? [])
        return composer.company(trade: trade, request: request) ?? composer.building(request, look: composer.look(request, near: []))
    }

    func houseLooks(_ ref: AssetRef, kind: BuildingKind, floors: Int) -> [HouseLook] {
        guard kind == .house || kind == .mansion, let engine else { return [] }
        var seen: Set<String> = []
        var looks: [HouseLook] = []
        for style: CityTuning.Style in engine.buildStyleChoices(plot: ref) {
            guard let art = buildingPicture(ref, kind: kind, floors: floors, trying: style.id), seen.insert(art.name).inserted else { continue }
            looks.append(HouseLook(style: style.id, art: art))
        }
        return looks
    }

    func homeArea(_ ref: AssetRef, kind: BuildingKind, floors: Int, city: CityPlace?) -> Int {
        if let built = city?.floorM2, built > 0 { return built }
        guard let land = engine?.state.plot(ref) ?? engine?.state.building(ref)?.plot else { return kind == .mansion ? 400 : 120 }
        return Int(BuildingSize.make(land, kind: kind, floors: floors).floorAreaM2)
    }
}

struct HouseLook: Identifiable {
    var style: String
    var art: ArtShape
    var id: String { style }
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
    @Environment(\.displayScale) private var scale
    @State private var loaded: (key: String, image: CGImage)?

    static func pixels(width: Double, height: Double, shown: CGFloat, scale: CGFloat) -> Int {
        let natural: Double = max(width, height)
        let aspect: Double = height > 0 ? max(1, width / height) : 1
        let needed: Double = (Double(shown * scale) * aspect).rounded(.up)
        return Int(min(natural, needed))
    }

    static let mostStretch: Double = 1.5

    static func longest(natural: Double, scale: CGFloat) -> CGFloat {
        CGFloat(natural * mostStretch) / max(1, scale)
    }

    private var wanted: Int { Self.pixels(width: art.width, height: art.height, shown: height, scale: scale) }

    private var key: String { "\(art.name)|\(art.wear)|\(wanted)" }

    private var shown: CGImage? {
        if let loaded, loaded.key == key { return loaded.image }
        return SpriteShelf.shared.held(art, pixels: wanted) ?? loaded?.image
    }

    var body: some View {
        ZStack {
            if let image = shown {
                Image(decorative: image, scale: 1).resizable().scaledToFit()
                    .frame(maxWidth: Self.longest(natural: art.width, scale: scale), maxHeight: Self.longest(natural: art.height, scale: scale))
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .task(id: key) {
            let asked: ArtShape = art
            let pixels: Int = wanted
            let name: String = key
            let made: CGImage? = await Task.detached { SpriteShelf.shared.image(asked, pixels: pixels) }.value
            loaded = made.map { (name, $0) }
        }
        .accessibilityHidden(true)
    }
}
