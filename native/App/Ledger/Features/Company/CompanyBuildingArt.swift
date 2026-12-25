import SwiftUI
import GameCore
import Property
import Simulation
import Businesses

struct PremisesArtBase: Equatable, Sendable {
    var trade: String
    var request: BuildingRequest
}

struct LookTiles: Decodable, Sendable {
    var roofs: [String: TileSprite]
    var nature: [String: TileSprite]

    static let bundled: LookTiles? = (try? Data(contentsOf: URL(fileURLWithPath: TileSet.folder + "/look.json")))
        .flatMap { try? JSONDecoder().decode(LookTiles.self, from: $0) }
}

struct PremisesLamp: Equatable, Sendable {
    var x: Double
    var y: Double
    var radius: Double
}

enum PremisesArt {
    static func composer(_ composer: BuildingComposer) -> BuildingComposer {
        guard let extra = LookTiles.bundled else { return composer }
        var set = composer.set
        set.roofs.merge(extra.roofs) { _, new in new }
        set.nature.merge(extra.nature) { _, new in new }
        return BuildingComposer(set: set)
    }

    static func scene(trade: String) -> ArtShape? {
        guard let plain = BuildingComposer.bundled, let key = plain.set.trades[trade]?.firm else { return nil }
        return composer(plain).firm(key, side: 4)
    }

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

    static func shape(_ base: PremisesArtBase, shown: PremisesLookShown, composer plain: BuildingComposer, month: Int) -> ArtShape {
        let composer: BuildingComposer = composer(plain)
        if let firm = composer.company(trade: base.trade, request: base.request) {
            return dressed(firm, shown: shown, composer: composer, bays: (2, 2), floors: 0, month: month)
        }
        var look = composer.look(base.request, near: [])
        if let wall = shown.wall, wall.family == look.family, let tone = wall.tone { look.tone = tone }
        if let roof = shown.roof?.art { look.roof = roof }
        let size = composer.footprint(floorM2: base.request.floorM2, floors: base.request.floors, side: base.request.side, seed: base.request.seed)
        return dressed(composer.building(base.request, look: look), shown: shown, composer: composer, bays: (size.left, size.right),
                       floors: base.request.floors, month: month)
    }

    private struct Dressing {
        var shape: ArtShape
        var composer: BuildingComposer
        var wall: [ArtPart] = []
        var ground: [(depth: Double, part: ArtPart)] = []

        private func part(_ key: String, _ x: Double, _ y: Double, flipped: Bool) -> ArtPart? {
            guard let tile = composer.set.nature[key], tile.anchor.count == 2, tile.size.count == 2 else { return nil }
            let across: Double = flipped ? tile.size[0] - tile.anchor[0] : tile.anchor[0]
            let scale: Double = key == "street.hedge" ? 0.45 : 1
            return ArtPart(file: tile.name(tone: 0), x: shape.anchorX + x - across * scale, y: shape.anchorY + y - tile.anchor[1] * scale,
                           width: tile.size[0] * scale, height: tile.size[1] * scale, flipped: flipped)
        }

        mutating func stand(_ key: String, side: Double, along: Double, out: Double) {
            let y: Double = -along / 2 + out / 2
            if let made = part(key, side * (along + out), y, flipped: false) { ground.append((y, made)) }
        }

        mutating func hang(_ key: String, side: Double, along: Double, height: Double) {
            if let made = part(key, side * along, -along / 2 - height, flipped: side > 0) { wall.append(made) }
        }
    }

    static func dressed(_ shape: ArtShape, shown: PremisesLookShown, composer: BuildingComposer, bays: (left: Int, right: Int),
                        floors: Int, month: Int) -> ArtShape {
        let bay: Double = BuildingComposer.bay
        var made = Dressing(shape: shape, composer: composer)
        let sides: [(side: Double, count: Int)] = [(-1, bays.left), (1, bays.right)]
        let decorations: [String] = shown.decorations(month: month)

        for (side, count) in sides {
            let end: Double = bay * Double(count)
            for i in 0..<count {
                let middle: Double = bay * (Double(i) + 0.5)
                if let plant = shown.plants?.art { made.stand(plant, side: side, along: middle, out: 6) }
                if let table = shown.tables?.art, table != "look.table.deck", (composer.set.nature[table]?.size.first ?? 0) <= bay || i % 2 == 0 {
                    made.stand(table, side: side, along: middle, out: 28)
                }
                if shown.lights?.art == "look.season.lights" || decorations.contains("look.season.lights") {
                    made.hang("look.season.lights", side: side, along: middle, height: bay)
                }
                for key in ["look.season.garland", "look.season.bunting"] where decorations.contains(key) {
                    made.hang(key, side: side, along: middle, height: bay)
                }
                if floors > 0 && decorations.contains("look.season.icicles") {
                    made.hang("look.season.icicles", side: side, along: middle, height: bay * Double(floors) - 10)
                }
            }
            if shown.tables?.art == "look.table.deck" {
                made.stand("look.table.deck", side: side, along: end / 2, out: 42)
                made.stand("look.table.two", side: side, along: end / 2, out: 43)
            }
            if let light = shown.lights?.art, light != "look.season.lights" { made.stand(light, side: side, along: end, out: 40) }
            if decorations.contains("look.season.snowpile") { made.stand("look.season.snowpile", side: side, along: end, out: 14) }
            if decorations.contains("look.season.pumpkins") { made.stand("look.season.pumpkins", side: side, along: end - 8, out: 20) }
            if decorations.contains("look.season.lanterns") { made.stand("look.season.lanterns", side: side, along: end - 4, out: 22) }
        }
        let right: Double = bay * Double(bays.right)
        if decorations.contains("look.season.snowman") { made.stand("look.season.snowman", side: 1, along: bay * 0.5, out: 34) }
        if decorations.contains("look.season.fir") { made.stand("look.season.fir", side: 1, along: right, out: 30) }
        if decorations.contains("look.season.stall") { made.stand("look.season.stall", side: 1, along: right + 24, out: 36) }
        if decorations.contains("look.season.blossom") { made.stand("look.season.blossom", side: -1, along: bay * 0.5, out: 30) }
        if decorations.contains("look.season.wreath") { made.hang("look.season.wreath", side: -1, along: bay * 0.5, height: bay * 0.6) }

        let added: [ArtPart] = made.wall + made.ground.sorted { $0.depth < $1.depth }.map(\.part)
        guard !added.isEmpty else { return shape }
        let parts: [ArtPart] = shape.parts + added
        let left: Double = min(0, parts.map(\.x).min() ?? 0)
        let top: Double = min(0, parts.map(\.y).min() ?? 0)
        let far: Double = max(shape.width, parts.map { $0.x + $0.width }.max() ?? 0)
        let bottom: Double = max(shape.height, parts.map { $0.y + $0.height }.max() ?? 0)
        var result = shape
        result.name = shape.name + "|" + [shown.tables?.id ?? "", shown.plants?.id ?? "", shown.lights?.id ?? "", decorations.joined(separator: ",")].joined(separator: "|")
        result.width = far - left
        result.height = bottom - top
        result.anchorX = shape.anchorX - left
        result.anchorY = shape.anchorY - top
        result.parts = parts.map { part in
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
        return result
    }

    static func lamps(_ shape: ArtShape) -> [PremisesLamp] {
        shape.parts.flatMap { (part: ArtPart) -> [PremisesLamp] in
            func at(_ across: Double, _ down: Double, _ radius: Double) -> PremisesLamp {
                PremisesLamp(x: part.x + part.width * across, y: part.y + part.height * down, radius: radius)
            }
            switch part.file {
            case "look.light.lamp.webp": return [at(0.5, 0.17, 18)]
            case "look.season.lights.webp": return [at(0.2, 0.5, 9), at(0.5, 0.66, 9), at(0.8, 0.82, 9)]
            case "look.season.lanterns.webp": return [at(0.55, 0.55, 14)]
            case "look.roof.bar.webp": return [at(0.5, 0.42, part.width * 0.22)]
            default: return []
            }
        }
    }
}

struct PremisesGlow: View {
    var art: ArtShape

    var body: some View {
        GeometryReader { proxy in
            let share: Double = min(proxy.size.width / max(art.width, 1), proxy.size.height / max(art.height, 1))
            let left: Double = (proxy.size.width - art.width * share) / 2
            let top: Double = (proxy.size.height - art.height * share) / 2
            ForEach(Array(PremisesArt.lamps(art).enumerated()), id: \.offset) { (_, lamp: PremisesLamp) in
                Circle()
                    .fill(RadialGradient(colors: [MB.brassHi.opacity(0.8), MB.brass.opacity(0.25), .clear], center: .center,
                                         startRadius: 0, endRadius: lamp.radius * share))
                    .frame(width: lamp.radius * 2 * share, height: lamp.radius * 2 * share)
                    .position(x: left + lamp.x * share, y: top + lamp.y * share)
            }
        }
        .blendMode(.plusLighter)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
