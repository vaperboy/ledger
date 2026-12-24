import CoreGraphics
import Foundation
import Property
import Simulation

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
}

struct CityMapProp: Equatable, Sendable {
    var name: String
    var x: Double
    var y: Double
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

struct CityMapDecor: Equatable, Sendable {
    var rect: CityMapRect
    var kind: Int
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
}

struct CityMapLight: Equatable, Sendable {
    var evening = false
    var winter = false

    static func at(hour: Int, month: Int) -> CityMapLight {
        CityMapLight(evening: hour >= 19 || hour < 6, winter: month == 12 || month <= 2)
    }
}

enum CityMapMetrics {
    static let unit: Double = 22
    static let river: Double = Double(CityPlan.river) / 1000
    static let inset: Double = 0.07
    static let margin: Double = 140

    static func height(floors: Int, landOnly: Bool, house: Bool) -> Double {
        if landOnly { return 0.04 }
        if house { return 0.25 + 0.3 * Double(min(max(floors, 1), 3)) }
        return 0.2 + 0.32 * Double(min(max(floors, 1), 12))
    }

    static let flatHeight: Double = 0.07
    static let spriteSide: Double = 1 - 2 * inset

    static var spriteScale: Double { spriteSide * 2 * unit / BuildingArtIndex.footprint }

    static func scale(art: ArtShape) -> Double {
        art.cells > 1 && art.width < Double(art.cells) * BuildingArtIndex.footprint * 0.9 ? spriteScale * Double(art.cells) * BuildingArtIndex.footprint / art.width : spriteScale
    }

    static func height(art: ArtShape) -> Double { max(0.1, art.anchorY * scale(art: art) / unit - spriteSide) }

    static func hash(_ a: Int, _ b: Int) -> Int { abs((a &* 73_856_093) ^ (b &* 19_349_663)) }
}

final class CityMapScene: Sendable {
    let items: [CityMapItem]
    let index: [String: Int]
    let blocks: [CityMapRect]
    let decor: [CityMapDecor]
    let labels: [CityMapAreaLabel]
    let sites: [CityMapSite]
    let props: [CityMapProp]
    let people: [CityMapPerson]
    let order: [CityMapDraw]
    let roads: [CityMapRoad]
    let junctions: [CityMapJunction]
    let northBank: [CGPoint]
    let southBank: [CGPoint]
    let look: CityMapLook
    let origin: CGPoint
    let size: CGSize
    let seaFrom: Double
    let light: CityMapLight
    let filtering: Bool
    let serial: Int

    init(places: [CityPlaceRead], filtering: Bool, matches: (CityPlaceRead) -> Bool, price: (CityPlaceRead) -> String,
         light: CityMapLight, serial: Int, art: (CityPlaceRead) -> ArtShape? = { _ in nil },
         sign: (CityPlaceRead) -> String? = { _ in nil }) {
        let named: [String] = places.first?.id.split(separator: ".").map(String.init) ?? []
        let plan = CityPlan(countryCode: named.first ?? "NO", cityID: named.count > 1 ? named[1] : "",
                            places: places.map { (id: $0.place.id, area: $0.place.area, block: $0.place.block, lot: $0.place.lot, landM2: $0.place.landM2) })
        var made: [CityMapItem] = places.map { (read: CityPlaceRead) -> CityMapItem in
            let place = read.place
            let lifted: Bool = !filtering || matches(read)
            let landOnly: Bool = place.floorM2 == 0
            let shade: CityMapShade
            switch read.status {
            case .mine: shade = .mine
            case .taken: shade = read.offer != nil || read.forSaleByPlayer ? .offer : .taken
            case .free: shade = landOnly ? .plot : place.kind == .house ? .house : .building
            }
            let picture: ArtShape? = lifted ? art(read) : nil
            let full: Double = picture.map { CityMapMetrics.height(art: $0) }
                ?? CityMapMetrics.height(floors: place.floors, landOnly: landOnly, house: place.kind == .house)
            let spot: CityPlanSpot = plan.spots[place.id] ?? CityPlanSpot(x: 0, y: 0, side: 1)
            return CityMapItem(id: place.id, area: place.area, x: Double(spot.x) / 1000, y: Double(spot.y) / 1000, side: Double(spot.side),
                               height: lifted ? full : min(full, CityMapMetrics.flatHeight), floors: max(place.floors, 1), shade: shade, lifted: lifted,
                               free: read.status == .free, landOnly: landOnly, tone: place.block &* 7 &+ place.lot &* 3 &+ place.area.rawValue,
                               label: lifted && (read.status != .taken || read.offer != nil) ? price(read) : "", art: picture, sign: lifted && picture != nil ? sign(read) : nil)
        }
        made.sort { (a: CityMapItem, b: CityMapItem) -> Bool in (a.x + a.y + a.side, a.x) < (b.x + b.y + b.side, b.x) }

        func metres(_ rect: CityPlanRect) -> CityMapRect {
            CityMapRect(x: Double(rect.x) / 1000, y: Double(rect.y) / 1000, width: Double(rect.width) / 1000, depth: Double(rect.depth) / 1000)
        }
        let whole: CityMapRect = metres(plan.bounds)
        let sea: Double = whole.width + 2
        let bank: Double = Double(plan.riverTop) / 1000
        let sites3: [CityMapSite] = [
            CityMapSite(name: "Bridge site", x: -1.1, y: bank, width: 0.9, depth: CityMapMetrics.river),
            CityMapSite(name: "Stadium site", x: -7, y: bank + 0.2, width: 3.2, depth: CityMapMetrics.river - 0.4),
            CityMapSite(name: "Airport site", x: sea + 2.5, y: -3, width: 5, depth: 3),
        ]

        var corners: [CGPoint] = []
        for x in [-8.0, sea + 4] {
            for y in [-4.0, whole.depth + 4] { corners.append(CityMapScene.project(x, y, 0)) }
        }
        for item in made { corners.append(CityMapScene.project(item.x, item.y, item.height)) }
        for site in sites3 { corners.append(CityMapScene.project(site.x + site.width, site.y + site.depth, 0)) }
        let minX: Double = corners.map { Double($0.x) }.min() ?? 0
        let maxX: Double = corners.map { Double($0.x) }.max() ?? 0
        let minY: Double = corners.map { Double($0.y) }.min() ?? 0
        let maxY: Double = corners.map { Double($0.y) }.max() ?? 0
        let shift = CGPoint(x: CityMapMetrics.margin - minX, y: CityMapMetrics.margin - minY)

        for i in made.indices {
            let item = made[i]
            let parts: [CGPoint] = CityMapScene.silhouette(item).map { CGPoint(x: $0.x + shift.x, y: $0.y + shift.y) }
            let xs = parts.map(\.x), ys = parts.map(\.y)
            made[i].box = CGRect(x: xs.min() ?? 0, y: ys.min() ?? 0, width: (xs.max() ?? 0) - (xs.min() ?? 0), height: (ys.max() ?? 0) - (ys.min() ?? 0))
        }

        var names: [CityMapAreaLabel] = []
        for area in CityArea.allCases {
            guard let district = plan.districts[area] else { continue }
            let box: CityMapRect = metres(district)
            let at = CityMapScene.project(box.x + box.width / 2, box.y + box.depth / 2, 1.6)
            names.append(CityMapAreaLabel(name: area.name(), at: CGPoint(x: at.x + shift.x, y: at.y + shift.y)))
        }

        let fronts: [Int] = made.indices.filter { made[$0].height > 0.3 }
        for plot in made where plot.free && plot.landOnly && plot.lifted {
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
        var greens: [CityMapDecor] = []
        let cars: [String] = ["prop.hatch", "prop.sedan", "prop.van", "prop.hatch", "prop.bus"]
        let trees: [String] = ["prop.maple", "prop.birch", "prop.spruce", "prop.cherry"]
        let kerb: Double = plan.road.driveSide == "left" ? -0.17 : 0.17
        func world(_ p: CityStreetPoint) -> CGPoint { CGPoint(x: Double(p.x) / 1000, y: Double(p.y) / 1000) }
        for edge in plan.edges {
            let lane = CityMapRoad(from: world(edge.from), bend: world(edge.bend), to: world(edge.to), main: edge.main, bridge: false)
            lanes.append(lane)
            let mixed: Int = CityMapMetrics.hash(edge.from.x &+ edge.to.y, edge.from.y &+ edge.to.x &* 3)
            let along: Bool = abs(lane.to.x - lane.from.x) >= abs(lane.to.y - lane.from.y)
            let aside: (x: Double, y: Double) = along ? (x: 0, y: kerb) : (x: -kerb, y: 0)
            func beside(_ share: Double, _ far: Double) -> (x: Double, y: Double) {
                (x: lane.from.x + (lane.to.x - lane.from.x) * share + aside.x * far, y: lane.from.y + (lane.to.y - lane.from.y) * share + aside.y * far)
            }
            if mixed % 4 == 0 {
                let at = beside(0.3 + Double(mixed % 5) / 10, 1)
                furniture.append(CityMapProp(name: cars[mixed / 4 % cars.count], x: at.x, y: at.y))
            }
            if !edge.main && mixed / 3 % 100 < plan.road.trees / 2 {
                let at = beside(0.2 + Double(mixed % 7) / 12, -2)
                furniture.append(CityMapProp(name: trees[mixed / 7 % trees.count], x: at.x, y: at.y))
            }
            for walker in 0..<(mixed % 3) {
                let at = beside(Double((mixed >> walker) % 17) / 18, walker == 0 ? 2 : -2)
                walkers.append(CityMapPerson(x: at.x, y: at.y, coat: (mixed >> walker) % 4))
            }
        }
        for junction in plan.junctions {
            let at: CGPoint = world(junction.at)
            crossings.append(CityMapJunction(x: at.x, y: at.y, kind: junction.kind))
            furniture.append(CityMapProp(name: "prop.lamp", x: at.x - 0.35, y: at.y - 0.35))
            if junction.kind == .priority && CityMapMetrics.hash(junction.at.x, junction.at.y) % 3 == 0 {
                furniture.append(CityMapProp(name: "prop.busshelter", x: at.x + 0.4, y: at.y - 0.4))
            }
        }
        for x in plan.bridges {
            let at: Double = Double(x) / 1000
            lanes.append(CityMapRoad(from: CGPoint(x: at, y: bank - 1.2), bend: CGPoint(x: at, y: bank + CityMapMetrics.river / 2),
                                     to: CGPoint(x: at, y: bank + CityMapMetrics.river + 0.6), main: true, bridge: true))
        }
        for park in plan.parks {
            let rect: CityMapRect = metres(park)
            let mixed: Int = CityMapMetrics.hash(park.x, park.y)
            let kind: Int = mixed % 4
            greens.append(CityMapDecor(rect: rect, kind: kind))
            let trail: Int = max(1, Int(rect.width / 1.4))
            for i in 0..<min(trail, 6) {
                furniture.append(CityMapProp(name: trees[(mixed >> i) % trees.count], x: rect.x + 0.5 + Double(i) * 1.3, y: rect.y + rect.depth / 2))
            }
            if kind == 1 && rect.width >= 3 { furniture.append(CityMapProp(name: "prop.bench", x: rect.x + rect.width - 0.6, y: rect.y + rect.depth - 0.3)) }
        }
        var north: [CGPoint] = []
        var south: [CGPoint] = []
        for step in stride(from: -12.0, through: sea + 8, by: 4) {
            let lift: Double = Double(plan.wave(Int(step * 1000))) / 1000
            north.append(CGPoint(x: step, y: bank - 0.3 + lift))
            south.append(CGPoint(x: step, y: bank + CityMapMetrics.river - 1.1 + lift))
        }
        var drawn: [(depth: Double, what: CityMapDraw)] = []
        drawn += made.indices.map { (depth: made[$0].x + made[$0].y + made[$0].side, what: CityMapDraw.item($0)) }
        drawn += furniture.indices.map { (depth: furniture[$0].x + furniture[$0].y, what: CityMapDraw.prop($0)) }
        drawn += walkers.indices.map { (depth: walkers[$0].x + walkers[$0].y, what: CityMapDraw.person($0)) }

        items = made
        props = furniture
        people = walkers
        order = drawn.enumerated().sorted { ($0.element.depth, $0.offset) < ($1.element.depth, $1.offset) }.map(\.element.what)
        index = Dictionary(made.enumerated().map { ($0.element.id, $0.offset) }, uniquingKeysWith: { first, _ in first })
        roads = lanes
        junctions = crossings
        northBank = north
        southBank = south
        look = CityMapLook(yellowCentre: plan.road.centreLine == "yellow", yellowEdge: plan.road.edgeLine == "yellow", cycleTracks: plan.road.cycleTracks)
        blocks = plan.blocks.map(metres)
        decor = greens
        labels = names
        sites = sites3
        origin = shift
        size = CGSize(width: maxX - minX + 2 * CityMapMetrics.margin, height: maxY - minY + 2 * CityMapMetrics.margin)
        seaFrom = sea
        self.light = light
        self.filtering = filtering
        self.serial = serial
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
        let x0: Double = item.x + CityMapMetrics.inset, x1: Double = item.x + item.side - CityMapMetrics.inset
        let y0: Double = item.y + CityMapMetrics.inset, y1: Double = item.y + item.side - CityMapMetrics.inset
        let h: Double = item.height
        return [project(x0, y0, h), project(x1, y0, h), project(x1, y0, 0), project(x1, y1, 0), project(x0, y1, 0), project(x0, y1, h)]
    }

    func outline(_ id: String) -> [CGPoint] {
        guard let at = index[id] else { return [] }
        return CityMapScene.silhouette(items[at]).map { CGPoint(x: $0.x + origin.x, y: $0.y + origin.y) }
    }

    func centre(_ id: String) -> CGPoint? {
        guard let at = index[id] else { return nil }
        return point(items[at].x + items[at].side / 2, items[at].y + items[at].side / 2, items[at].height / 2)
    }

    func hit(_ at: CGPoint, slack: CGFloat) -> String? {
        for item in items.reversed() where item.box.contains(at) {
            if CityMapScene.contains(outline(item.id), at) { return item.id }
        }
        var best: (distance: CGFloat, id: String)?
        for item in items where item.box.insetBy(dx: -slack, dy: -slack).contains(at) {
            guard let middle = centre(item.id) else { continue }
            let distance: CGFloat = hypot(middle.x - at.x, middle.y - at.y)
            if distance <= slack && distance < (best?.distance ?? .greatestFiniteMagnitude) { best = (distance, item.id) }
        }
        return best?.id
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
