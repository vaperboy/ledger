import SwiftUI
import GameCore
import Property
import Simulation
import Businesses

struct PremisesArtBase: Equatable, Sendable {
    var trade: String
    var request: BuildingRequest
}

enum PremisesArt {
    static func base(_ e: GameEngine, companyID: Int, building ref: AssetRef, country: String) -> PremisesArtBase? {
        guard let co = e.state.company(companyID) else { return nil }
        let place: CityPlace? = e.cityPlace(of: ref)
        let chosen: String? = e.buildStyle(of: ref)?.style
        let style: String = chosen ?? place?.style ?? CityTuning.bundled.styles(country: country).first?.id ?? ""
        let floors: Int = e.buildBuilding(ref.id)?.floors ?? place?.floors ?? 2
        let seed: Int = CityHash.text(e.state.cityPlaceID(of: ref) ?? "\(country).\(ref.id)")
        let request = BuildingRequest(country: country, style: style, floors: max(floors, 1), floorM2: place?.floorM2 ?? 0, side: place?.side ?? 2,
                                      seed: seed, tenants: [co.type])
        return PremisesArtBase(trade: co.type, request: request)
    }

    static func oneDesign(_ base: PremisesArtBase, composer: BuildingComposer) -> Bool {
        composer.company(trade: base.trade, request: base.request) != nil
    }

    static func family(_ base: PremisesArtBase, composer: BuildingComposer) -> String {
        composer.family(base.request)
    }

    static func shape(_ base: PremisesArtBase, shown: PremisesLookShown, composer: BuildingComposer) -> ArtShape {
        if let firm = composer.company(trade: base.trade, request: base.request) {
            return dressed(firm, shown: shown, composer: composer, bays: (2, 2))
        }
        var look = composer.look(base.request, near: [])
        if let wall = shown.wall, wall.family == look.family, let tone = wall.tone { look.tone = tone }
        if let roof = shown.roof?.art { look.roof = roof }
        let size = composer.footprint(floorM2: base.request.floorM2, floors: base.request.floors, side: base.request.side, seed: base.request.seed)
        return dressed(composer.building(base.request, look: look), shown: shown, composer: composer, bays: (size.left, size.right))
    }

    static func dressed(_ shape: ArtShape, shown: PremisesLookShown, composer: BuildingComposer, bays: (left: Int, right: Int)) -> ArtShape {
        var added: [ArtPart] = []
        let bay: Double = BuildingComposer.bay
        func put(_ key: String, _ x: Double, _ y: Double) {
            guard let tile = composer.set.nature[key], tile.anchor.count == 2, tile.size.count == 2 else { return }
            added.append(ArtPart(file: tile.name(tone: 0), x: shape.anchorX + x - tile.anchor[0], y: shape.anchorY + y - tile.anchor[1],
                                 width: tile.size[0], height: tile.size[1]))
        }
        if let plant = shown.plants?.art {
            for side in [-1.0, 1.0] {
                let count: Int = side < 0 ? bays.left : bays.right
                for i in stride(from: count - 1, through: 0, by: -1) {
                    let along: Double = bay * (Double(i) + 0.5)
                    put(plant, side * along, -along / 2 + bay / 4)
                }
            }
        }
        if let light = shown.lights?.art {
            put(light, -bay * Double(bays.left), -bay / 2 * Double(bays.left) + bay / 4)
            put(light, bay * Double(bays.right), -bay / 2 * Double(bays.right) + bay / 4)
            put(light, 0, bay / 2)
        }
        guard !added.isEmpty else { return shape }
        let parts: [ArtPart] = shape.parts + added
        let left: Double = min(0, parts.map(\.x).min() ?? 0)
        let top: Double = min(0, parts.map(\.y).min() ?? 0)
        let right: Double = max(shape.width, parts.map { $0.x + $0.width }.max() ?? 0)
        let bottom: Double = max(shape.height, parts.map { $0.y + $0.height }.max() ?? 0)
        var made = shape
        made.name = shape.name + "|\(shown.plants?.id ?? "")|\(shown.lights?.id ?? "")"
        made.width = right - left
        made.height = bottom - top
        made.anchorX = shape.anchorX - left
        made.anchorY = shape.anchorY - top
        made.parts = parts.map { part in
            var next = part
            next.x -= left
            next.y -= top
            if var sheen = next.sheen {
                sheen.x -= left
                sheen.y -= top
                next.sheen = sheen
            }
            return next
        }
        return made
    }
}
