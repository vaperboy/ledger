import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif
import Property
import Simulation
import Businesses

enum CityMapShade: Equatable, Sendable {
    case plot, house, building, mine, taken, offer
}

struct CityMapItem: Equatable, Sendable {
    var id: String
    var area: CityArea
    var x: Double
    var y: Double
    var side: Double = 1
    var height: Double
    var floors: Int
    var shade: CityMapShade
    var lifted: Bool
    var free: Bool
    var landOnly: Bool
    var tone: Int
    var label: String
    var art: ArtShape? = nil
    var sign: String? = nil
    var faded = false
    var box: CGRect = .zero
    var turn: Double = 0
    var lawn: String = ""
    var dressing: [CityMapProp] = []
    var built: CityBuiltLot? = nil
    var works = false

    var middle: CityLotPoint { built?.base.middle ?? CityLotPoint(x: x + side / 2, y: y + side / 2) }
    var front: CityLotPoint { CityLotPoint(x: middle.x, y: built?.base.farY ?? y + side - CityMapMetrics.inset) }
}

struct CityMapProp: Equatable, Sendable {
    var art: ArtShape
    var x: Double
    var y: Double
    var box: CGRect = .zero
}

struct CityMapStanding: Equatable, Sendable {
    var art: ArtShape
    var frame: CGRect
}

struct CityLotDress {
    var lawn: String
    var pieces: [PremisesLookItem]
}

struct CityMapPerson: Equatable, Sendable {
    var x: Double
    var y: Double
    var coat: Int
}

struct CityMapRoad: Equatable, Sendable {
    var from: CGPoint
    var bend: CGPoint
    var to: CGPoint
    var main: Bool
    var bridge: Bool
}

struct CityMapJunction: Equatable, Sendable {
    var x: Double
    var y: Double
    var kind: CityJunction
}

struct CityMapLook: Equatable, Sendable {
    var yellowCentre = false
    var yellowEdge = false
    var cycleTracks = false
    var keepsLeft = false
}

enum CityMapDraw: Equatable, Sendable {
    case item(Int), prop(Int), person(Int)
}

struct CityMapRect: Equatable, Sendable {
    var x: Double
    var y: Double
    var width: Double
    var depth: Double
}

struct CityMapAreaLabel: Equatable, Sendable {
    var name: String
    var at: CGPoint
}

struct CityMapSite: Equatable, Sendable {
    var name: String
    var x: Double
    var y: Double
    var width: Double
    var depth: Double
    var art: ArtShape? = nil
    var opened: Bool = false
}

enum CityMapDetail: Int, Comparable, Sendable {
    case city, area, street

    static func of(zoom: Double, calm: CityMapCalm = .bundled) -> CityMapDetail { zoom < calm.middleFrom ? .city : zoom < calm.closeFrom ? .area : .street }

    static func pinRank(zoom: Double, calm: CityMapCalm = .bundled) -> Int? { calm.rankFrom.lastIndex { zoom >= $0 } }

    static func < (a: CityMapDetail, b: CityMapDetail) -> Bool { a.rawValue < b.rawValue }
}

enum CityMapPinKind: Equatable, Sendable {
    case plot, place, home, business, own
}

enum CityMapOwn: Equatable, Sendable {
    case home, business(CityVanMark?), site, place

    var kind: CityMapPinKind {
        switch self {
        case .home: return .home
        case .business: return .business
        case .site, .place: return .own
        }
    }
}

struct CityMapTag: Equatable, Sendable {
    var at: CGPoint
    var text: String
    var tone: CityMapTagRead.Tone
}

extension CityMapScene {
    func spot(_ item: CityMapItem) -> CGPoint {
        let at: CGPoint = terrain.project(item.middle.x, item.middle.y)
        return CGPoint(x: at.x, y: at.y - CGFloat(item.height * CityMapMetrics.unit))
    }
}

struct CityMapPin: Equatable, Sendable {
    var at: CGPoint
    var text: String
    var kind: CityMapPinKind
    var rank: Int
    var placeID: String = ""
    var own: CityMapOwn? = nil
    var cost: Double = 0
    var name: String = ""
    var able = true
    var tone: Int? = nil

    static func first(_ a: CityMapPin, _ b: CityMapPin, money: Double) -> Bool {
        func order(_ pin: CityMapPin) -> Int { pin.kind == .home ? 0 : pin.own != nil ? 1 : pin.cost <= money ? 2 : 3 }
        return (order(a), a.cost, a.placeID) < (order(b), b.cost, b.placeID)
    }

    static func ranked(_ found: [CityMapPin]) -> [CityMapPin] {
        let spacing: [CGSize] = [CGSize(width: 300, height: 180), CGSize(width: 170, height: 95), CGSize(width: 110, height: 55)]
        var held: [[Int: [CGPoint]]] = [[:], [:], [:]]
        func key(_ column: Int, _ row: Int) -> Int { column &+ row &* 100_000 }
        func free(_ at: CGPoint, _ level: Int) -> Bool {
            let size: CGSize = spacing[level]
            let column = Int((at.x / size.width).rounded(.down)), row = Int((at.y / size.height).rounded(.down))
            for c in (column - 1)...(column + 1) {
                for r in (row - 1)...(row + 1) {
                    for other in held[level][key(c, r)] ?? [] where abs(other.x - at.x) < size.width && abs(other.y - at.y) < size.height { return false }
                }
            }
            return true
        }
        func keep(_ at: CGPoint, _ level: Int) {
            let size: CGSize = spacing[level]
            held[level][key(Int((at.x / size.width).rounded(.down)), Int((at.y / size.height).rounded(.down))), default: []].append(at)
        }
        return found.map { pin in
            var next = pin
            if pin.own != nil || pin.kind == .home || pin.kind == .business {
                next.rank = 0
            } else {
                next.rank = (0..<3).first { level in (level..<3).allSatisfy { free(pin.at, $0) } } ?? 3
            }
            if next.rank < 3 { for level in next.rank..<3 { keep(pin.at, level) } }
            return next
        }
    }
}

struct CityMapHeat: Equatable, Sendable {
    var at: CGPoint
    var value: Double

    static func tone(_ value: Double, calm: CityMapCalm = .bundled) -> Int { value >= calm.good ? 0 : value < calm.bad ? 2 : 1 }

    static func zones(_ cells: [CityMapHeat], radius: CGFloat = CGFloat(CityMapCalm.bundled.washRadius)) -> [CityMapHeat] {
        let most: Int = cells.count / 3
        var kept: [CityMapHeat] = []
        for cell in cells.sorted(by: { (abs($1.value - 0.5), $0.at.y, $0.at.x) < (abs($0.value - 0.5), $1.at.y, $1.at.x) }) where tone(cell.value) != 1 {
            if kept.count >= most { break }
            let clear: Bool = kept.allSatisfy { hypot((cell.at.x - $0.at.x) / 2, cell.at.y - $0.at.y) >= radius }
            if clear { kept.append(cell) }
        }
        return kept
    }

    static func tones(_ spots: [CGPoint], cells: [CityMapHeat], wide: CGFloat = 160) -> [Int] {
        guard !cells.isEmpty else { return [] }
        func key(_ column: Int, _ row: Int) -> Int { column &+ row &* 100_000 }
        var held: [Int: [CityMapHeat]] = [:]
        for cell in cells { held[key(Int((cell.at.x / wide).rounded(.down)), Int((cell.at.y / wide).rounded(.down))), default: []].append(cell) }
        return spots.map { (spot: CGPoint) -> Int in
            let column = Int((spot.x / wide).rounded(.down)), row = Int((spot.y / wide).rounded(.down))
            var sum: Double = 0, count: Double = 0
            for c in (column - 1)...(column + 1) {
                for r in (row - 1)...(row + 1) {
                    for cell in held[key(c, r)] ?? [] where hypot(cell.at.x - spot.x, cell.at.y - spot.y) <= wide {
                        sum += cell.value
                        count += 1
                    }
                }
            }
            return count > 0 ? tone(sum / count) : -1
        }
    }

    static func best(_ cells: [CityMapHeat], labels: [CityMapAreaLabel]) -> String? {
        var sums: [String: (value: Double, count: Int)] = [:]
        for cell in cells {
            guard let near = labels.min(by: { hypot($0.at.x - cell.at.x, $0.at.y - cell.at.y) < hypot($1.at.x - cell.at.x, $1.at.y - cell.at.y) }) else { continue }
            let held = sums[near.name] ?? (0, 0)
            sums[near.name] = (held.value + cell.value, held.count + 1)
        }
        return sums.filter { $0.value.count >= 3 }
            .max { (a, b) -> Bool in
                let left: Double = a.value.value / Double(a.value.count), right: Double = b.value.value / Double(b.value.count)
                return left == right ? a.key > b.key : left < right
            }?.key
    }

    static func cells(_ found: [(at: CGPoint, value: Double)], wide: CGFloat = 110) -> [CityMapHeat] {
        var sums: [Int: (x: CGFloat, y: CGFloat, value: Double, count: Int)] = [:]
        for one in found {
            let key: Int = Int((one.at.x / wide).rounded(.down)) &+ Int((one.at.y / (wide / 2)).rounded(.down)) &* 100_000
            let held = sums[key] ?? (0, 0, 0, 0)
            sums[key] = (held.x + one.at.x, held.y + one.at.y, held.value + one.value, held.count + 1)
        }
        return sums.keys.sorted().compactMap { key in
            sums[key].map { CityMapHeat(at: CGPoint(x: $0.x / CGFloat($0.count), y: $0.y / CGFloat($0.count)), value: $0.value / Double($0.count)) }
        }
    }
}

struct CityMapLight: Equatable, Sendable {
    var evening = false
    var winter = false

    static let seasonsShown = false

    static func at(hour: Int, month: Int) -> CityMapLight {
        if !seasonsShown { return CityMapLight() }
        return CityMapLight(evening: hour >= 19 || hour < 6, winter: month == 12 || month <= 2)
    }
}

enum CityMapMetrics {
    static let unit: Double = 22
    static let river: Double = Double(CityPlan.river) / 1000
    static let tall: Double = 2.2
    static let inset: Double = 0.07
    static let margin: Double = 140
    static let furniture: Double = 0.78

    static func height(floors: Int, landOnly: Bool, house: Bool) -> Double {
        if landOnly { return 0.04 }
        if house { return 0.25 + 0.3 * Double(min(max(floors, 1), 3)) }
        return 0.2 + 0.32 * Double(min(max(floors, 1), 12))
    }

    static let flatHeight: Double = 0.07
    static let spriteScale: Double = BuildingArtIndex.pointsPerPixel

    static func height(art: ArtShape, side: Double = 1) -> Double { max(0.1, art.anchorY * art.scale / unit - min(art.width * art.scale / (2 * unit), side)) }

    static func hash(_ a: Int, _ b: Int) -> Int { abs((a &* 73_856_093) ^ (b &* 19_349_663)) }
}

final class CityMapScene: Sendable {
    let items: [CityMapItem]
    let index: [String: Int]
    let ground: [CityMapPatch]
    let streetGround: [CityMapPatch]
    let waterways: [CityMapPatch]
    let terrain: CityTerrain
    let heart: CGPoint
    let labels: [CityMapAreaLabel]
    var sites: [CityMapSite]
    let props: [CityMapProp]
    let people: [CityMapPerson]
    let houses: Set<String>
    let order: [CityMapDraw]
    let roads: [CityMapRoad]
    let junctions: [CityMapJunction]
    let look: CityMapLook
    let origin: CGPoint
    let size: CGSize
    let light: CityMapLight
    let filtering: Bool
    let serial: Int
    let pins: [CityMapPin]
    let heat: [CityMapHeat]
    let searching: Bool
    let streetNames: [CityMapStreetName]
    let matchCounts: [String: Int]
    let openSpots: [CGPoint]
    let roadTones: [Int]
    let zones: [CityMapHeat]
    let priceTones: [String: Int]
    let bestArea: String?
    let built: CGRect
    let layer: CityLayer?
    var traffic: [CityMapTrafficLine] = []
    var planned: [CityMapTrafficLine] = []
    var bare = false
    var tags: [CityMapTag] = []
    var takenRoads: [CityMapRoad] = []
    var overview: CGImage?

    init(places: [CityPlaceRead], filtering: Bool, matches: (CityPlaceRead) -> Bool, price: (CityPlaceRead) -> String,
         light: CityMapLight, serial: Int, art: (CityPlaceRead, ArtSlot) -> ArtShape? = { _, _ in nil },
         sign: (CityPlaceRead) -> String? = { _ in nil }, composer: BuildingComposer? = BuildingComposer.bundled, layer: CityLayer? = nil,
         life: CityMapLife? = nil, added: [CityAddition] = [], money: Double = .greatestFiniteMagnitude,
         dress: (CityPlaceRead) -> CityLotDress? = { _ in nil }, searching: Bool = false, owns: [String: CityMapOwn] = [:],
         names: [String: String] = [:]) {
        let named: [String] = places.first?.id.split(separator: ".").map(String.init) ?? []
        let plan = CityMapScene.plan(places)
        let country: String = named.first ?? ""
        func spotOf(_ read: CityPlaceRead) -> CityPlanSpot { plan.spots[read.place.id] ?? CityPlanSpot(x: 0, y: 0, side: 1) }
        let ordered: [CityPlaceRead] = CityMapScene.ordered(places, plan: plan)
        let rooms: [String: CityLotRoom] = CityMapScene.rooms(places, plan: plan)
        let arts: [String: ArtShape] = CityMapScene.arts(ordered, plan: plan, rooms: rooms, art: art)
        var made: [CityMapItem] = ordered.map { (read: CityPlaceRead) -> CityMapItem in
            let place = read.place
            let spot: CityPlanSpot = spotOf(read)
            let full3: ArtShape? = arts[place.id]
            let room: CityLotRoom = rooms[place.id] ?? CityLotRoom(spot)
            let lifted: Bool = !filtering || matches(read)
            let landOnly: Bool = place.floorM2 == 0
            let shade: CityMapShade
            switch read.status {
            case .mine: shade = .mine
            case .taken: shade = read.offer != nil || read.forSaleByPlayer ? .offer : .taken
            case .free: shade = landOnly ? .plot : place.kind == .house ? .house : .building
            }
            let works: Bool = landOnly && (full3?.name.hasPrefix(CityMapScene.sitePrefix) ?? false)
            let stands: Bool = !landOnly || full3 != nil && !works
            let picture: ArtShape? = full3.map { works ? CityMapScene.siteArt($0, id: place.id, narrow: place.area == .oldTown, spot: spot)
                : CityMapScene.settled($0, room: room) }
            let base: (wide: Double, deep: Double) = picture.map(CityMapScene.base) ?? CityMapScene.plainBase(floorM2: place.floorM2, floors: place.floors, room: room)
            let full: Double = picture.map { CityMapMetrics.height(art: $0, side: Double(spot.side)) }
                ?? CityMapMetrics.height(floors: place.floors, landOnly: landOnly, house: place.kind == .house)
            return CityMapItem(id: place.id, area: place.area, x: Double(spot.x) / 1000, y: Double(spot.y) / 1000, side: Double(spot.side),
                               height: lifted || picture != nil ? full : min(full, CityMapMetrics.flatHeight), floors: max(place.floors, 1), shade: shade, lifted: lifted,
                               free: read.status == .free, landOnly: landOnly, tone: place.block &* 7 &+ place.lot &* 3 &+ place.area.rawValue,
                               label: lifted && (read.status != .taken || read.offer != nil) ? price(read) : "", art: picture, sign: lifted && picture != nil ? sign(read) : nil,
                               turn: Double(spot.turn),
                               built: stands ? CityLots.lot(place.id, width: base.wide, depth: base.deep, in: room) : nil, works: works)
        }
        made.sort { (a: CityMapItem, b: CityMapItem) -> Bool in (a.x + a.y + a.side, a.x) < (b.x + b.y + b.side, b.x) }

        func metres(_ rect: CityPlanRect) -> CityMapRect {
            CityMapRect(x: Double(rect.x) / 1000, y: Double(rect.y) / 1000, width: Double(rect.width) / 1000, depth: Double(rect.depth) / 1000)
        }
        let whole: CityMapRect = metres(plan.bounds)
        let bank: Double = Double(plan.riverTop) / 1000
        var ground3 = CityTerrain(country: country, width: whole.width, depth: whole.depth, bank: bank, river: CityMapMetrics.river, composer: composer)
        let land: CityLand = ground3.land
        let sites3: [CityMapSite] = [
            CityMapSite(name: "Bridge site", x: -1.1, y: bank, width: 0.9, depth: CityMapMetrics.river),
            CityMapSite(name: "Stadium site", x: -7, y: bank - 5, width: 3.2, depth: 2.2),
            CityMapSite(name: "Airport site", x: -12, y: whole.depth * 0.65, width: 5, depth: 3),
        ]
        func tile(_ key: String, _ scale: Double) -> ArtShape? { composer.flatMap { $0.sprite($0.set.nature[key], name: key, scale: scale) } }
        func cut(_ name: String) -> ArtShape? {
            if name.hasPrefix("tree.") { return tile(name, CityMapMetrics.spriteScale * 1.4 * CityMapMetrics.furniture) }
            guard let drawn = BuildingArtIndex.bundled.sprite(name) else { return tile(name, BuildingComposer.pointsPerPixel * CityMapMetrics.furniture) }
            var art: ArtShape = BuildingArtIndex.bundled.shape(drawn)
            art.scale *= CityMapMetrics.furniture
            return art
        }

        let across: Double = (whole.width + whole.depth) * CityMapMetrics.unit + 2 * CityMapMetrics.margin
        let down: Double = (whole.width + whole.depth) * CityMapMetrics.unit * 0.5
        let wideness: Double = max(across, 1600)
        let tallness: Double = max(wideness * CityMapMetrics.tall, down + 1400)
        let shift = CGPoint(x: (wideness - across) / 2 + CityMapMetrics.margin + whole.depth * CityMapMetrics.unit, y: (tallness - down) / 2)
        ground3.origin = shift
        ground3.clear = sites3.map { CityMapRect(x: $0.x, y: $0.y, width: $0.width, depth: $0.depth) }
        func outline(_ points: [CityStreetPoint]) -> CityMapOutline {
            CityMapOutline(points.map { CGPoint(x: Double($0.x) / 1000, y: Double($0.y) / 1000) })
        }
        var water = CityMapWater()
        var grounds: [CityMapGround] = []
        for found in plan.grounds where found.outline.count > 2 {
            switch found.kind {
            case .water: water.bodies.append(CityMapWaterBody(outline: outline(found.outline)))
            case .island: water.islands.append(outline(found.outline))
            case .hill: grounds.append(CityMapGround(kind: .hill, outline: outline(found.outline)))
            case .forest: grounds.append(CityMapGround(kind: .forest, outline: outline(found.outline)))
            case .square: grounds.append(CityMapGround(kind: .square, outline: outline(found.outline)))
            case .park: grounds.append(CityMapGround(kind: .park, outline: outline(found.outline)))
            }
        }
        ground3.flood(water.bodies.isEmpty ? ground3.natural(length: max(wideness, tallness) / CityMapMetrics.unit) : water)
        for i in made.indices {
            let item = made[i]
            let yard: [CGPoint] = (item.built?.outline ?? []).map { CityMapScene.project($0.x, $0.y, 0) }
            let parts: [CGPoint] = (CityMapScene.silhouette(item) + yard).map { CGPoint(x: $0.x + shift.x, y: $0.y + shift.y) }
            let xs = parts.map(\.x), ys = parts.map(\.y)
            var box = CGRect(x: xs.min() ?? 0, y: ys.min() ?? 0, width: (xs.max() ?? 0) - (xs.min() ?? 0), height: (ys.max() ?? 0) - (ys.min() ?? 0))
            if let art = item.art {
                let front: CityLotPoint = CityMapScene.front(item, art)
                let at: CGPoint = CityMapScene.project(front.x, front.y, 0)
                box = box.union(CityMapScene.frame(art, anchoredAt: CGPoint(x: at.x + shift.x, y: at.y + shift.y)))
            }
            made[i].box = box
        }

        let nature: [String: TileSprite] = composer.map { PremisesArt.composer($0).set.nature } ?? [:]
        let reads: [String: CityPlaceRead] = Dictionary(places.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for i in made.indices where made[i].built == nil && !made[i].works {
            let item = made[i]
            guard let composer, let read = reads[item.id], let chosen = dress(read) else { continue }
            let polygon: [PlotPoint] = PlotArt.polygon(id: item.id, squareMetres: Double(read.place.landM2), narrow: item.area == .oldTown)
            let metres: Double = max(Double(read.place.landM2), 60).squareRoot()
            let side: Double = item.side - 2 * CityMapMetrics.inset
            let spots: [PlotSpot] = PlotLayout.place(polygon: polygon, pieces: chosen.pieces, seed: item.id)
            made[i].lawn = chosen.lawn
            made[i].dressing = spots.sorted { $0.x + $0.y < $1.x + $1.y }.prefix(24).compactMap { (spot: PlotSpot) -> CityMapProp? in
                let scale: Double = CityMapMetrics.spriteScale * (spot.tile.hasPrefix("tree.") ? 1.4 : 1.1) * CityMapMetrics.furniture
                guard let art = composer.sprite(nature[spot.tile], name: spot.tile, scale: scale) else { return nil }
                let world = CityMapScene.turn(item, item.x + CityMapMetrics.inset + side * spot.x / metres, item.y + CityMapMetrics.inset + side * spot.y / metres)
                let at: CGPoint = CityMapScene.project(world.x, world.y, 0)
                return CityMapProp(art: art, x: world.x, y: world.y, box: CityMapScene.frame(art, anchoredAt: CGPoint(x: at.x + shift.x, y: at.y + shift.y)))
            }
        }

        let core: CityPlanNeighbourhood? = plan.neighbourhoods.first { $0.area == .centre } ?? plan.neighbourhoods.first { $0.area == .oldTown } ?? plan.neighbourhoods.first
        let middle: CityStreetPoint = core?.at ?? CityStreetPoint(x: plan.bounds.width / 2, y: plan.bounds.depth / 2)
        let hoods: [(label: CityMapAreaLabel, middle: CGPoint, radius: Double)] = plan.neighbourhoods.map { hood in
            let x: Double = Double(hood.at.x) / 1000, y: Double = Double(hood.at.y) / 1000
            let at: CGPoint = CityMapScene.project(x, y, 1.6)
            return (label: CityMapAreaLabel(name: hood.name.isEmpty ? hood.area.name() : hood.name, at: CGPoint(x: at.x + shift.x, y: at.y + shift.y)),
                    middle: CGPoint(x: x, y: y), radius: Double(hood.radius) / 1000)
        }
        let districts: [CityMapAreaLabel] = CityMapAreaLabel.chosen(hoods, built: made.filter { !$0.landOnly }.map { CGPoint(x: $0.x + $0.side / 2, y: $0.y + $0.side / 2) },
                                                                heart: CGPoint(x: Double(middle.x) / 1000, y: Double(middle.y) / 1000))

        let fronts: [Int] = made.indices.filter { made[$0].built != nil && made[$0].height > 0.3 }
        for plot in made where plot.free && plot.built == nil {
            let middle: CGPoint = CityMapScene.project(plot.x + plot.side / 2, plot.y + plot.side / 2, 0)
            let at = CGPoint(x: middle.x + shift.x, y: middle.y + shift.y)
            for i in fronts where made[i].x + made[i].y + made[i].side > plot.x + plot.y + plot.side && made[i].box.insetBy(dx: 4, dy: 0).contains(at) {
                made[i].faded = true
            }
        }

        var furniture: [CityMapProp] = []
        var walkers: [CityMapPerson] = []
        var lanes: [CityMapRoad] = []
        var crossings: [CityMapJunction] = []
        let cars: [String] = ["hatchback", "family", "estate", "van", "electric", "suv", "saloon"]
        let trees: [ArtShape] = land.trees.compactMap(cut)
        let lamp: ArtShape? = cut("prop.lamp"), bench: ArtShape? = cut("prop.bench"), bus: ArtShape? = cut("prop.bus")
        let kiosk: ArtShape? = tile("street.kiosk", CityMapMetrics.spriteScale * 1.4 * CityMapMetrics.furniture)
        let soft: Bool = [plan.road.pattern(.centre), plan.road.pattern(.riverside), plan.road.pattern(.suburbs)].contains(.radial)
        let shelter: ArtShape? = tile("street.busstop", CityMapMetrics.spriteScale * 1.4 * CityMapMetrics.furniture)
        let keepLeft: Bool = plan.road.driveSide == "left"
        func world(_ p: CityStreetPoint) -> CGPoint {
            let x: Double = Double(p.x) / 1000, y: Double = Double(p.y) / 1000
            if !soft { return CGPoint(x: x, y: y) }
            return CGPoint(x: x + (ground3.noise(x, y, 3.5, 71) - 0.5) * 0.3, y: y + (ground3.noise(x, y, 3.5, 72) - 0.5) * 0.3)
        }
        func add(_ art: ArtShape?, _ x: Double, _ y: Double) {
            if let art { furniture.append(CityMapProp(art: art, x: x, y: y)) }
        }
        for edge in CityMapScene.streets(plan.edges, items: made) {
            let lane = CityMapRoad(from: world(edge.from), bend: world(edge.bend), to: world(edge.to), main: edge.main, bridge: false)
            lanes.append(lane)
            let mixed: Int = CityMapMetrics.hash(edge.from.x &+ edge.to.y, edge.from.y &+ edge.to.x &* 3)
            let dx: Double = lane.to.x - lane.from.x, dy: Double = lane.to.y - lane.from.y
            let length: Double = max((dx * dx + dy * dy).squareRoot(), 0.001)
            func beside(_ share: Double, _ far: Double) -> (x: Double, y: Double) {
                let forward: Bool = abs(dx) >= abs(dy) ? dx >= 0 : dy >= 0
                let turn: Double = forward ? 1 : -1
                let ux: Double = dx / length * turn, uy: Double = dy / length * turn
                let out: Double = far * (keepLeft ? -1 : 1)
                return (x: lane.from.x + dx * share - uy * out, y: lane.from.y + dy * share + ux * out)
            }
            if mixed % 9 == 0, let composer {
                let onY: Bool = abs(dy) > abs(dx)
                let coming: Bool = mixed / 9 % 2 == 0
                let file: String = "car.\(cars[mixed / 18 % cars.count]).\(coming ? "se" : "nw")"
                let at = beside(0.3 + Double(mixed % 5) / 10, coming ? 0.17 : -0.17)
                add(composer.sprite(composer.set.cars[file], name: file, flipped: onY, scale: BuildingComposer.pointsPerPixel * CityMapMetrics.furniture), at.x, at.y)
            }
            if !trees.isEmpty && mixed / 3 % 100 < plan.road.trees {
                let kind: Int = mixed / 7 % trees.count
                for share in [0.18, 0.5, 0.82] where share * length > 0.6 {
                    let at = beside(share, -0.45)
                    add(trees[kind], at.x, at.y)
                }
            }
            if life == nil && mixed / 5 % 4 == 0 {
                let at = beside(Double(mixed % 17) / 18, mixed % 2 == 0 ? 0.34 : -0.34)
                walkers.append(CityMapPerson(x: at.x, y: at.y, coat: mixed / 11 % 4))
                if mixed / 23 % 11 == 0 && edge.main { add(bus, at.x, at.y) }
            }
        }
        for junction in plan.junctions {
            let at: CGPoint = world(junction.at)
            crossings.append(CityMapJunction(x: at.x, y: at.y, kind: junction.kind))
            add(lamp, at.x - 0.35, at.y - 0.35)
            if junction.kind == .priority && CityMapMetrics.hash(junction.at.x, junction.at.y) % 5 == 0 { add(shelter, at.x + 0.4, at.y - 0.4) }
        }
        for index in lanes.indices where ground3.water(Double(lanes[index].bend.x), Double(lanes[index].bend.y)) { lanes[index].bridge = true }
        var plots: [CityPlotGround] = []
        for item in made {
            let wide: Double = CityLots.reach(side: item.side, turn: item.turn)
            plots.append(CityPlotGround(x: item.x + (item.side - wide) / 2, y: item.y + (item.side - wide) / 2, side: wide, area: item.area, empty: item.built == nil))
        }
        var zones: [(area: CityArea, rect: CityMapRect)] = []
        for hood in plan.neighbourhoods {
            let reach: Double = Double(hood.radius) / 1000
            zones.append((area: hood.area, rect: CityMapRect(x: Double(hood.at.x) / 1000 - reach, y: Double(hood.at.y) / 1000 - reach, width: 2 * reach, depth: 2 * reach)))
        }
        let street = CityStreetscape(terrain: ground3, plots: plots, lanes: lanes, districts: zones, soft: grounds.map(\.outline))
        var greens: [CityMapPatch] = []
        let leafy: [String: ArtShape] = Dictionary(uniqueKeysWithValues: Set(land.trees).compactMap { key in cut(key).map { (key, $0) } })
        for one in street.trees { add(leafy[one.key], one.x, one.y) }
        for one in street.benches { add(bench, one.x, one.y) }
        for one in street.kiosks { add(kiosk, one.x, one.y) }
        for one in street.cars {
            if let composer {
                let file: String = "car.\(cars[one.pick % cars.count]).\(one.pick % 2 == 0 ? "se" : "nw")"
                add(composer.sprite(composer.set.cars[file], name: file, flipped: true, scale: BuildingComposer.pointsPerPixel * CityMapMetrics.furniture), one.x, one.y)
            }
        }
        let cell: Double = CityMapCalm.bundled.crowdCell
        let traffic: [CityMapProp] = CityMapCrowdLimit.thin(furniture.filter { $0.art.name.hasPrefix("car.") }, cell: cell, most: CityMapCalm.bundled.carsPerCell) { (x: $0.x, y: $0.y) }
        furniture = furniture.filter { !$0.art.name.hasPrefix("car.") } + traffic
        if let life {
            let placed: [String: CityMapItem] = Dictionary(made.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            walkers += life.people(placed)
            if let composer {
                for van in life.vans {
                    guard let from = placed[van.placeID], let to = placed[van.toPlaceID] else { continue }
                    let share: Double = Double(van.progressPercent) / 100
                    let aimX: Double = from.x + (to.x - from.x) * share, aimY: Double = from.y + from.side + (to.y + to.side - from.y - from.side) * share
                    var best: (far: Double, lane: CityMapRoad)?
                    for lane in lanes {
                        let dx: Double = Double(lane.bend.x) - aimX, dy: Double = Double(lane.bend.y) - aimY
                        let far: Double = dx * dx + dy * dy
                        if far < (best?.far ?? .greatestFiniteMagnitude) { best = (far, lane) }
                    }
                    guard let lane = best?.lane else { continue }
                    let onY: Bool = abs(lane.to.y - lane.from.y) > abs(lane.to.x - lane.from.x)
                    let file: String = "car.van.\(van.id % 2 == 0 ? "se" : "nw")"
                    add(composer.sprite(composer.set.cars[file], name: file, flipped: onY, scale: BuildingComposer.pointsPerPixel * CityMapMetrics.furniture),
                        Double(lane.bend.x) + (onY ? 0.17 : 0), Double(lane.bend.y) + (onY ? 0 : 0.17))
                }
            }
        }
        walkers = CityMapCrowdLimit.thin(walkers, cell: cell, most: CityMapCalm.bundled.peoplePerCell) { (x: $0.x, y: $0.y) }
        for one in added {
            guard let item = made.first(where: { $0.id == one.placeID }) else { continue }
            if one.kind == "tram" {
                add(shelter ?? bus, item.x + item.side + 0.3, item.y + item.side / 2)
            } else {
                for step in 0..<3 where !trees.isEmpty { add(trees[step % trees.count], item.x + item.side + 0.3, item.y + Double(step) * 0.5) }
                add(bench, item.x + item.side + 0.3, item.y + item.side)
            }
        }
        let peaks: [ArtShape] = land.foothills.compactMap { cut($0) }
        for area in grounds {
            let xs: [Double] = area.outline.points.map { Double($0.x) }, ys: [Double] = area.outline.points.map { Double($0.y) }
            guard let left = xs.min(), let right = xs.max(), let top = ys.min(), let bottom = ys.max() else { continue }
            let middle: CGPoint = CityMapScene.centroid(area.outline.points)
            func ring(_ share: Double) -> [CGPoint] {
                area.outline.points.map { ground3.project(Double(middle.x) + (Double($0.x) - Double(middle.x)) * share, Double(middle.y) + (Double($0.y) - Double(middle.y)) * share) }
            }
            if area.kind == .square {
                greens.append(CityMapPatch(ring(1), CityLandTones.lawn, alpha: 0.7))
                greens.append(CityMapPatch(ring(0.62), CityLandTones.square))
            } else if area.kind == .park {
                greens.append(CityMapPatch(ring(1), CityLandTones.lawn, alpha: 0.7))
            } else {
                for (share, alpha) in [(1.0, 0.12), (0.93, 0.14), (0.85, 0.16)] { greens.append(CityMapPatch(ring(share), CityLandTones.forestFloor, alpha: alpha)) }
            }
            let step: Double = max(area.kind == .hill ? 1.6 : area.kind == .square ? 1.4 : 0.9, (right - left) / 40, (bottom - top) / 40)
            for i in 0..<min(max(Int((right - left) / step), 1), 40) {
                for j in 0..<min(max(Int((bottom - top) / step), 1), 40) {
                    let spread: Int = CityMapMetrics.hash(Int(left * 10) &+ i &* 7, Int(top * 10) &+ j &* 13)
                    let px: Double = left + step * (Double(i) + 0.3 + Double(spread % 5) / 10)
                    let py: Double = top + step * (Double(j) + 0.3 + Double(spread / 5 % 5) / 10)
                    if !area.outline.contains(px, py) || street.holds(px, py, reach: area.kind == .hill ? 1.2 : 0) { continue }
                    switch area.kind {
                    case .hill: if !peaks.isEmpty { add(peaks[spread / 25 % peaks.count], px, py) }
                    case .square: if spread % 3 == 0 { add(bench, px, py) }
                    case .forest, .park: if !trees.isEmpty && (area.kind == .forest || spread % 2 == 0) { add(trees[spread / 25 % trees.count], px, py) }
                    }
                }
            }
        }
        for i in furniture.indices {
            let at: CGPoint = CityMapScene.project(furniture[i].x, furniture[i].y, 0)
            furniture[i].box = CityMapScene.frame(furniture[i].art, anchoredAt: CGPoint(x: at.x + shift.x, y: at.y + shift.y))
        }
        var drawn: [(depth: Double, what: CityMapDraw)] = []
        drawn += made.indices.map { (depth: made[$0].x + made[$0].y + made[$0].side, what: CityMapDraw.item($0)) }
        drawn += furniture.indices.map { (depth: furniture[$0].x + furniture[$0].y, what: CityMapDraw.prop($0)) }
        drawn += walkers.indices.map { (depth: walkers[$0].x + walkers[$0].y, what: CityMapDraw.person($0)) }

        items = made
        props = furniture
        people = walkers
        houses = Set(places.filter { $0.place.residents() > 0 }.map(\.id))
        self.order = drawn.enumerated().sorted { ($0.element.depth, $0.offset) < ($1.element.depth, $1.offset) }.map(\.element.what)
        index = Dictionary(made.enumerated().map { ($0.element.id, $0.offset) }, uniquingKeysWith: { first, _ in first })
        roads = lanes
        junctions = crossings
        look = CityMapLook(yellowCentre: plan.road.centreLine == "yellow", yellowEdge: plan.road.edgeLine == "yellow", cycleTracks: plan.road.cycleTracks, keepsLeft: keepLeft)
        ground = greens
        streetGround = street.patches
        terrain = ground3
        heart = ground3.project(Double(middle.x) / 1000, Double(middle.y) / 1000)
        var tracks: [CityMapPatch] = []
        for line in plan.rails where line.count > 1 {
            let points: [CGPoint] = line.map { ground3.project(Double($0.x) / 1000, Double($0.y) / 1000) }
            tracks.append(CityMapPatch(points, CityLandTones.gravel, width: 9))
            tracks.append(CityMapPatch(points, CityLandTones.asphalt, width: 4))
            tracks.append(CityMapPatch(points, CityLandTones.gravel, width: 2))
        }
        waterways = ground3.waterways() + tracks
        let judged: [String: Double] = layer.map { $0 == .traffic ? [:] : CityInsight.heat($0, places: places, money: money) } ?? [:]
        var toned: [String: Int] = [:]
        if layer == .prices {
            for item in made where item.free { toned[item.id] = judged[item.id].map { CityMapHeat.tone($0) } }
        }
        priceTones = toned
        var found: [CityMapPin] = []
        var open: [CGPoint] = []
        for item in made where item.lifted && (item.shade == .mine || item.shade == .offer || item.free) {
            let own: CityMapOwn? = item.shade == .mine ? owns[item.id] ?? (item.sign == nil ? .place : .business(nil)) : nil
            let kind: CityMapPinKind = own?.kind ?? (item.landOnly ? .plot : .place)
            let at: CGPoint = ground3.project(item.middle.x, item.middle.y)
            let cost: Double = reads[item.id].map { Double($0.asked) } ?? 0
            let named: String = own.map { names[item.id] ?? CityMapScene.ownName($0, landOnly: item.landOnly) } ?? ""
            found.append(CityMapPin(at: CGPoint(x: at.x, y: at.y - CGFloat(item.height * CityMapMetrics.unit)), text: item.label, kind: kind, rank: 2,
                                    placeID: item.id, own: own, cost: cost, name: named, able: cost <= money, tone: toned[item.id]))
            if own == nil { open.append(at) }
        }
        openSpots = open
        pins = CityMapPin.ranked(found.sorted { CityMapPin.first($0, $1, money: money) })
        heat = CityMapHeat.cells(made.compactMap { (item: CityMapItem) -> (at: CGPoint, value: Double)? in
            judged[item.id].map { (at: ground3.project(item.middle.x, item.middle.y), value: $0) }
        })
        self.zones = CityMapHeat.zones(heat)
        roadTones = CityMapHeat.tones(lanes.map { ground3.project(Double($0.bend.x), Double($0.bend.y)) }, cells: heat)
        bestArea = CityMapHeat.best(heat, labels: districts)
        self.searching = searching
        var counted: [String: Int] = [:]
        if searching {
            for spot in open {
                if let near = districts.min(by: { hypot($0.at.x - spot.x, $0.at.y - spot.y) < hypot($1.at.x - spot.x, $1.at.y - spot.y) }) { counted[near.name, default: 0] += 1 }
            }
        }
        matchCounts = counted
        streetNames = CityMapStreetNames.find(made.compactMap { (item: CityMapItem) -> (address: String, at: CGPoint)? in
            reads[item.id].map { (address: $0.place.address, at: ground3.project(item.middle.x, item.middle.y)) }
        })
        built = made.reduce(CGRect.null) { $0.union($1.box) }
        self.layer = layer
        labels = districts
        sites = sites3
        origin = shift
        size = CGSize(width: wideness, height: tallness)
        self.light = light
        self.filtering = filtering
        self.serial = serial
    }

    static func roadsBy(_ spots: [CGPoint], roads: [CityMapRoad], most: Int = 3, at: (CGPoint) -> CGPoint) -> [CityMapRoad] {
        spots.flatMap { (spot: CGPoint) -> [CityMapRoad] in
            Array(roads.sorted { (a: CityMapRoad, b: CityMapRoad) -> Bool in
                let one: CGPoint = at(a.bend), two: CGPoint = at(b.bend)
                return hypot(one.x - spot.x, one.y - spot.y) < hypot(two.x - spot.x, two.y - spot.y)
            }.prefix(most))
        }
    }

    static func ownName(_ own: CityMapOwn, landOnly: Bool) -> String {
        switch own {
        case .home: return "Home"
        case .business: return "Your business"
        case .site: return "Your site"
        case .place: return landOnly ? "Your plot" : "Your place"
        }
    }

    static func plan(_ places: [CityPlaceRead]) -> CityPlan {
        let named: [String] = places.first?.id.split(separator: ".").map(String.init) ?? []
        return CityPlan(countryCode: named.first ?? "", cityID: named.count > 1 ? named[1] : "",
                        places: places.map { (id: $0.place.id, area: $0.place.area, block: $0.place.block, lot: $0.place.lot, landM2: $0.place.landM2) })
    }

    static func rooms(_ places: [CityPlaceRead], plan: CityPlan) -> [String: CityLotRoom] {
        CityLots.rooms(plan, built: Set(places.filter { $0.place.floorM2 > 0 || $0.status == .mine }.map(\.id)))
    }

    static func ordered(_ places: [CityPlaceRead], plan: CityPlan) -> [CityPlaceRead] {
        func spotOf(_ read: CityPlaceRead) -> CityPlanSpot { plan.spots[read.place.id] ?? CityPlanSpot(x: 0, y: 0, side: 1) }
        return places.sorted { (a: CityPlaceRead, b: CityPlaceRead) -> Bool in
            let p = spotOf(a), q = spotOf(b)
            return (p.y, p.x, a.id) < (q.y, q.x, b.id)
        }
    }

    static func streets(_ edges: [CityStreetEdge], items: [CityMapItem], calm: CityMapCalm = .bundled) -> [CityStreetEdge] {
        func cell(_ x: Double, _ y: Double) -> Int { Int((x / calm.streetReach).rounded(.down)) &+ Int((y / calm.streetReach).rounded(.down)) &* 100_000 }
        func spot(_ point: CityStreetPoint) -> Int { point.x &+ point.y &* 1_000_003 }
        var busy: Set<Int> = []
        for item in items {
            for column in -1...1 {
                for row in -1...1 { busy.insert(cell(item.x + item.side / 2 + Double(column) * calm.streetReach, item.y + item.side / 2 + Double(row) * calm.streetReach)) }
            }
        }
        let kept: [Bool] = CityMapStreets.kept(edges.map { (edge: CityStreetEdge) -> (from: Int, to: Int, main: Bool, near: Bool) in
            (from: spot(edge.from), to: spot(edge.to), main: edge.main, near: busy.contains(cell(Double(edge.bend.x) / 1000, Double(edge.bend.y) / 1000)))
        })
        return zip(edges, kept).filter(\.1).map(\.0)
    }

    static func arts(_ ordered: [CityPlaceRead], plan: CityPlan, rooms known: [String: CityLotRoom]? = nil, art: (CityPlaceRead, ArtSlot) -> ArtShape?) -> [String: ArtShape] {
        let rooms: [String: CityLotRoom] = known ?? rooms(ordered, plan: plan)
        var looks: [Int: [(x: Double, y: Double, look: BuildingLook)]] = [:]
        var found: [String: ArtShape] = [:]
        for read in ordered {
            let spot: CityPlanSpot = plan.spots[read.place.id] ?? CityPlanSpot(x: 0, y: 0, side: 1)
            let cx: Double = Double(spot.x) / 1000 + Double(spot.side) / 2, cy: Double = Double(spot.y) / 1000 + Double(spot.side) / 2
            let key: Int = Int(cx / 6) + Int(cy / 6) * 4096
            var near: [BuildingLook] = []
            for column in -1...1 {
                for row in -1...1 {
                    for other in looks[key + column + row * 4096] ?? [] where abs(other.x - cx) < 4.5 && abs(other.y - cy) < 4.5 { near.append(other.look) }
                }
            }
            guard let made = art(read, ArtSlot(side: spot.side, near: near, room: rooms[read.place.id] ?? CityLotRoom(spot))) else { continue }
            if let look = made.look { looks[key, default: []].append((x: cx, y: cy, look: look)) }
            found[read.place.id] = made
        }
        return found
    }

    static func frame(_ art: ArtShape, anchoredAt at: CGPoint) -> CGRect {
        CGRect(x: Double(at.x) - art.anchorX * art.scale, y: Double(at.y) - art.anchorY * art.scale, width: art.width * art.scale, height: art.height * art.scale)
    }

    static let sitePrefix = "building.site."
    static let composed: [String] = ["h|", "f|", "b|"]

    static func scaled(_ art: ArtShape) -> ArtShape {
        guard composed.contains(where: art.name.hasPrefix) else { return art }
        var out: ArtShape = art
        out.scale = BuildingComposer.pointsPerPixel * CityLots.drawingScale
        return out
    }

    static func base(_ art: ArtShape) -> (wide: Double, deep: Double) {
        (art.anchorX * art.scale / CityMapMetrics.unit, (art.width - art.anchorX) * art.scale / CityMapMetrics.unit)
    }

    static func settled(_ art: ArtShape, room: CityLotRoom) -> ArtShape {
        let out: ArtShape = scaled(art), base = base(out)
        return CityLots.fits(width: base.wide, depth: base.deep, in: room) ? out : fitted(out, side: CityLots.widest(in: room))
    }

    static func plainBase(floorM2: Int, floors: Int, room: CityLotRoom) -> (wide: Double, deep: Double) {
        let bays: Double = (Double(max(floorM2, 1)) / Double(max(floors, 1))).squareRoot() / BuildingComposer.bayMetres
        let bay: Double = BuildingComposer.bay * BuildingComposer.pointsPerPixel * CityLots.drawingScale / CityMapMetrics.unit
        let side: Double = min(max(bays, 2) * bay, CityLots.widest(in: room))
        return (side, side)
    }

    static func siteArt(_ art: ArtShape, id: String, narrow: Bool, spot: CityPlanSpot) -> ArtShape {
        let inset: Double = CityMapMetrics.inset, side: Double = Double(spot.side) - 2 * inset
        let angle: Double = Double(spot.turn) * .pi / 180
        let shape: [CGPoint] = lotShape(id, narrow: narrow).map { CGPoint(x: ($0.0 - 0.5) * side, y: ($0.1 - 0.5) * side) }
        let middle: CGPoint = centroid(shape)
        func inside(_ x: Double, _ y: Double) -> Bool {
            contains(shape, CGPoint(x: Double(middle.x) + x * cos(angle) + y * sin(angle), y: Double(middle.y) + y * cos(angle) - x * sin(angle)))
        }
        var out: ArtShape = art
        for _ in 0..<24 {
            let base = base(out)
            let half: (x: Double, y: Double) = (base.wide / 2, base.deep / 2)
            let marks: [Double] = [-1, -0.5, 0, 0.5, 1]
            if marks.allSatisfy({ inside(half.x * $0, half.y) && inside(half.x * $0, -half.y) && inside(half.x, half.y * $0) && inside(-half.x, half.y * $0) }) { break }
            out.scale *= 0.94
        }
        return out
    }

    static func centroid(_ shape: [CGPoint]) -> CGPoint {
        var twice: Double = 0, x: Double = 0, y: Double = 0
        for index in shape.indices {
            let a: CGPoint = shape[index], b: CGPoint = shape[(index + 1) % shape.count]
            let part: Double = Double(a.x) * Double(b.y) - Double(b.x) * Double(a.y)
            twice += part
            x += (Double(a.x) + Double(b.x)) * part
            y += (Double(a.y) + Double(b.y)) * part
        }
        return abs(twice) < 1e-9 ? .zero : CGPoint(x: x / (3 * twice), y: y / (3 * twice))
    }

    static func plotShape(_ item: CityMapItem) -> [CGPoint] {
        let x: Double = item.x + CityMapMetrics.inset, y: Double = item.y + CityMapMetrics.inset, side: Double = item.side - 2 * CityMapMetrics.inset
        return lotShape(item.id, narrow: item.area == .oldTown).map { share -> CGPoint in
            let turned = turn(item, x + side * share.0, y + side * share.1)
            return CGPoint(x: turned.x, y: turned.y)
        }
    }

    static func front(_ item: CityMapItem, _ art: ArtShape) -> CityLotPoint {
        if let built = item.built { return CityLotPoint(x: built.base.farX, y: built.base.farY) }
        let middle: CGPoint = centroid(plotShape(item)), base = base(art)
        return CityLotPoint(x: Double(middle.x) + base.wide / 2, y: Double(middle.y) + base.deep / 2)
    }

    static func ground(_ item: CityMapItem) -> CityLotBox? { item.art == nil ? nil : item.built?.base }

    static func fitted(_ art: ArtShape, side: Double) -> ArtShape {
        let wide: Double = max(art.anchorX, art.width - art.anchorX) * art.scale
        let room: Double = side * CityMapMetrics.unit
        guard wide > room else { return art }
        var out: ArtShape = art
        out.scale = art.scale * room / wide
        return out
    }

    static func project(_ x: Double, _ y: Double, _ z: Double) -> CGPoint {
        let a: Double = CityMapMetrics.unit
        return CGPoint(x: (x - y) * a, y: (x + y) * a * 0.5 - z * a)
    }

    func point(_ x: Double, _ y: Double, _ z: Double = 0) -> CGPoint {
        let p: CGPoint = CityMapScene.project(x, y, z)
        return CGPoint(x: p.x + origin.x, y: p.y + origin.y)
    }

    static func silhouette(_ item: CityMapItem) -> [CGPoint] {
        if let base = ground(item) {
            let rise: Double = item.height
            return [project(base.x, base.y, rise), project(base.farX, base.y, rise), project(base.farX, base.y, 0),
                    project(base.farX, base.farY, 0), project(base.x, base.farY, 0), project(base.x, base.farY, rise)]
        }
        let x0: Double = item.x + CityMapMetrics.inset, x1: Double = item.x + item.side - CityMapMetrics.inset
        let y0: Double = item.y + CityMapMetrics.inset, y1: Double = item.y + item.side - CityMapMetrics.inset
        let h: Double = item.height
        func at(_ x: Double, _ y: Double, _ z: Double) -> CGPoint {
            let turned = turn(item, x, y)
            return project(turned.x, turned.y, z)
        }
        return [at(x0, y0, h), at(x1, y0, h), at(x1, y0, 0), at(x1, y1, 0), at(x0, y1, 0), at(x0, y1, h)]
    }

    static func turn(_ item: CityMapItem, _ x: Double, _ y: Double) -> (x: Double, y: Double) {
        if item.turn == 0 { return (x, y) }
        let cx: Double = item.x + item.side / 2, cy: Double = item.y + item.side / 2
        let angle: Double = item.turn * .pi / 180, along: Double = cos(angle), across: Double = sin(angle)
        return (cx + (x - cx) * along - (y - cy) * across, cy + (x - cx) * across + (y - cy) * along)
    }

    static let lotShapes: [[(Double, Double)]] = [
        [(0.02, 0.04), (0.98, 0.04), (0.84, 0.96), (0.12, 0.96)],
        [(0.04, 0.04), (0.96, 0.18), (0.96, 0.96), (0.34, 0.84)],
        [(0.04, 0.04), (0.96, 0.04), (0.96, 0.52), (0.54, 0.54), (0.52, 0.96), (0.04, 0.96)],
        [(0.18, 0.06), (0.98, 0.04), (0.82, 0.94), (0.02, 0.96)],
        [(0.08, 0.12), (0.62, 0.02), (0.98, 0.3), (0.88, 0.94), (0.06, 0.82)],
        [(0.2, 0.02), (0.72, 0.05), (0.8, 0.98), (0.26, 0.95)],
    ]

    static func lotShape(_ id: String, narrow: Bool, built: Bool = false) -> [(Double, Double)] {
        var mixed: UInt64 = 1_469_598_103_934_665_603
        for byte in id.utf8 { mixed = (mixed ^ UInt64(byte)) &* 1_099_511_628_211 }
        let pick = Int(mixed % UInt64(narrow ? 3 : 5))
        let shape = built ? lotShapes[[0, 1, 3][Int(mixed % 3)]] : narrow ? lotShapes[[5, 0, 3][pick]] : lotShapes[pick]
        return mixed & (1 << 40) == 0 ? shape : shape.reversed().map { (1 - $0.0, $0.1) }
    }

    func lot(_ item: CityMapItem) -> [CGPoint] {
        if let built = item.built { return built.outline.map { point($0.x, $0.y) } }
        return CityMapScene.plotShape(item).map { point(Double($0.x), Double($0.y)) }
    }

    func footprint(_ id: String) -> [CGPoint] {
        let walker: [Substring] = id.split(separator: "|")
        if walker.count == 3 && walker[0] == "walker", let number = Int(walker[1]), people.indices.contains(number) {
            let feet: CGPoint = point(people[number].x, people[number].y)
            return (0..<24).map { (turn: Int) -> CGPoint in
                let angle: Double = Double(turn) / 24 * 2 * Double.pi
                return CGPoint(x: Double(feet.x) + 6 * cos(angle), y: Double(feet.y) - 4 + 9 * sin(angle))
            }
        }
        guard let at = index[id] else { return [] }
        return lot(items[at])
    }

    static let picturedFrom: CGFloat = 0.2
    static let leastProp: CGFloat = 12

    func standing(on id: String) -> [CityMapStanding] {
        guard let at = index[id], let first = order.firstIndex(of: .item(at)) else { return [] }
        let ground: [CGPoint] = lot(items[at])
        let xs: [CGFloat] = ground.map(\.x), ys: [CGFloat] = ground.map(\.y)
        let zone = CGRect(x: xs.min() ?? 0, y: ys.min() ?? 0, width: (xs.max() ?? 0) - (xs.min() ?? 0), height: (ys.max() ?? 0) - (ys.min() ?? 0))
        return order[first...].compactMap { (what: CityMapDraw) -> CityMapStanding? in
            switch what {
            case .item(let i):
                guard items[i].box.intersects(zone), let art = items[i].art else { return nil }
                let front: CityLotPoint = CityMapScene.front(items[i], art)
                let frame: CGRect = CityMapScene.frame(art, anchoredAt: point(front.x, front.y))
                return frame.intersects(zone) ? CityMapStanding(art: art, frame: frame) : nil
            case .prop(let i):
                return props[i].box.width >= CityMapScene.leastProp && props[i].box.intersects(zone) ? CityMapStanding(art: props[i].art, frame: props[i].box) : nil
            case .person: return nil
            }
        }
    }

    func floats(_ site: CityMapSite) -> Bool {
        let marks: [Double] = [0.1, 0.5, 0.9]
        return marks.contains { across in marks.contains { down in terrain.water(site.x + site.width * across, site.y + site.depth * down) } }
    }

    func ring(_ id: String, radius: Double) -> CGRect? {
        guard let at = index[id] else { return nil }
        let middle: CGPoint = point(items[at].middle.x, items[at].middle.y)
        let wide: Double = radius * CityMapMetrics.unit * 2.0.squareRoot()
        return CGRect(x: Double(middle.x) - wide, y: Double(middle.y) - wide / 2, width: wide * 2, height: wide)
    }

    func outline(_ id: String) -> [CGPoint] {
        guard let at = index[id] else { return [] }
        return CityMapScene.silhouette(items[at]).map { CGPoint(x: $0.x + origin.x, y: $0.y + origin.y) }
    }

    func centre(_ id: String) -> CGPoint? {
        guard let at = index[id] else { return nil }
        return point(items[at].middle.x, items[at].middle.y, items[at].height / 2)
    }

    func walker(_ at: CGPoint, slack: CGFloat) -> String? {
        var best: (distance: CGFloat, index: Int)?
        for (number, person) in people.enumerated() {
            let feet: CGPoint = point(person.x, person.y)
            let distance: CGFloat = hypot(feet.x - at.x, feet.y - 4 - at.y)
            if distance <= slack && distance < (best?.distance ?? .greatestFiniteMagnitude) { best = (distance, number) }
        }
        guard let best else { return nil }
        let person = people[best.index]
        func gap(_ item: CityMapItem) -> Double { abs(item.x + item.side / 2 - person.x) + abs(item.y + item.side / 2 - person.y) }
        guard let home = items.filter({ houses.contains($0.id) }).min(by: { gap($0) < gap($1) }) else { return nil }
        return "walker|\(best.index)|\(home.id)"
    }

    func hit(_ at: CGPoint, slack: CGFloat) -> String? {
        for item in items.reversed() where item.box.contains(at) {
            if CityMapScene.contains(outline(item.id), at) || item.art != nil && CityMapScene.contains(lot(item), at) { return item.id }
        }
        var best: (distance: CGFloat, id: String)?
        for item in items where item.box.insetBy(dx: -slack, dy: -slack).contains(at) {
            guard let middle = centre(item.id) else { continue }
            let distance: CGFloat = hypot(middle.x - at.x, middle.y - at.y)
            if distance <= slack && distance < (best?.distance ?? .greatestFiniteMagnitude) { best = (distance, item.id) }
        }
        if let found = best?.id { return found }
        for site in sites {
            guard let art = site.art else { continue }
            if CityMapScene.frame(art, anchoredAt: point(site.x + site.width, site.y + site.depth)).contains(at) {
                return "site:" + String(site.name.prefix { $0 != " " }).lowercased()
            }
        }
        return nil
    }

    static func contains(_ polygon: [CGPoint], _ point: CGPoint) -> Bool {
        var inside = false
        var previous: Int = polygon.count - 1
        for index in polygon.indices {
            let a: CGPoint = polygon[index]
            let b: CGPoint = polygon[previous]
            if (a.y > point.y) != (b.y > point.y), point.x < (b.x - a.x) * (point.y - a.y) / (b.y - a.y) + a.x { inside.toggle() }
            previous = index
        }
        return inside
    }
}

enum CityMapStreetNames {
    static func street(_ address: String) -> String {
        address.split(separator: " ").filter { word in !word.contains(where: \.isNumber) }.joined(separator: " ")
            .trimmingCharacters(in: CharacterSet(charactersIn: ", "))
    }

    static func find(_ places: [(address: String, at: CGPoint)], least: Int = 4) -> [CityMapStreetName] {
        var held: [String: [CGPoint]] = [:]
        for place in places {
            let name: String = street(place.address)
            if !name.isEmpty { held[name, default: []].append(place.at) }
        }
        return held.filter { $0.value.count >= least }
            .sorted { ($0.value.count, $1.key) > ($1.value.count, $0.key) }
            .map { (name: String, spots: [CGPoint]) -> CityMapStreetName in
                let count = CGFloat(spots.count)
                let middle = CGPoint(x: spots.map(\.x).reduce(0, +) / count, y: spots.map(\.y).reduce(0, +) / count)
                let near: CGPoint = spots.min { hypot($0.x - middle.x, $0.y - middle.y) < hypot($1.x - middle.x, $1.y - middle.y) } ?? middle
                var xx: CGFloat = 0, yy: CGFloat = 0, xy: CGFloat = 0
                for spot in spots {
                    xx += (spot.x - middle.x) * (spot.x - middle.x)
                    yy += (spot.y - middle.y) * (spot.y - middle.y)
                    xy += (spot.x - middle.x) * (spot.y - middle.y)
                }
                return CityMapStreetName(name: name, at: CGPoint(x: near.x, y: near.y + 16), angle: Double(0.5 * atan2(2 * xy, xx - yy)))
            }
    }
}

enum CityMapCrowdLimit {
    static func thin<Thing>(_ things: [Thing], cell: Double, most: Int, at: (Thing) -> (x: Double, y: Double)) -> [Thing] {
        var held: [Int: Int] = [:]
        return things.filter { (thing: Thing) -> Bool in
            let spot = at(thing)
            let key: Int = Int((spot.x / cell).rounded(.down)) &+ Int((spot.y / cell).rounded(.down)) &* 100_000
            held[key, default: 0] += 1
            return held[key, default: 0] <= most
        }
    }
}
