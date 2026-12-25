import Countries
import Foundation

public enum CityStreetPattern: String, Codable, Sendable, CaseIterable {
    case organic, blockperimeter, radial, grid, contour, culdesac, superblock, bigblock

    var sway: Double {
        switch self {
        case .grid, .radial: return 0
        case .organic: return 2.0
        case .contour: return 2.4
        case .blockperimeter: return 0.9
        case .culdesac: return 1.6
        case .superblock: return 0.6
        case .bigblock: return 0.8
        }
    }
}

public enum CityJunction: String, Sendable, CaseIterable {
    case roundabout, lights, priority
}

public struct CityStreetPoint: Equatable, Sendable {
    public var x: Int
    public var y: Int

    public init(x: Int, y: Int) {
        self.x = x
        self.y = y
    }
}

public struct CityStreetEdge: Equatable, Sendable {
    public var from: CityStreetPoint
    public var bend: CityStreetPoint
    public var to: CityStreetPoint
    public var main: Bool
    public var pattern: CityStreetPattern
    public var level: Int
}

public struct CityPlanSpot: Equatable, Sendable {
    public var x: Int
    public var y: Int
    public var side: Int
    public var turn: Int

    public init(x: Int, y: Int, side: Int, turn: Int = 0) {
        self.x = x
        self.y = y
        self.side = side
        self.turn = turn
    }
}

public struct CityPlanRect: Equatable, Sendable {
    public var x: Int
    public var y: Int
    public var width: Int
    public var depth: Int

    public init(x: Int, y: Int, width: Int, depth: Int) {
        self.x = x
        self.y = y
        self.width = width
        self.depth = depth
    }
}

public enum CityGroundKind: String, Sendable, CaseIterable {
    case water, island, hill, forest, square, park
}

public struct CityPlanGround: Equatable, Sendable {
    public var kind: CityGroundKind
    public var outline: [CityStreetPoint]

    public var rect: CityPlanRect {
        let xs = outline.map(\.x), ys = outline.map(\.y)
        let x = xs.min() ?? 0, y = ys.min() ?? 0
        return CityPlanRect(x: x, y: y, width: (xs.max() ?? 0) - x, depth: (ys.max() ?? 0) - y)
    }
}

public struct CityPlanJunction: Equatable, Sendable {
    public var at: CityStreetPoint
    public var kind: CityJunction
    public var arms: Int = 4
    public var star = false
    public var levels: [Int] = []
}

public struct CityPlanNeighbourhood: Equatable, Sendable {
    public var area: CityArea
    public var at: CityStreetPoint
    public var radius: Int
    public var name = ""
}

public struct CityPlan: Sendable {
    public static let cell = 1000
    public static let gap = 600
    public static let river = 2600
    static let span = 128.0

    public let type: CityPlanType
    public let road: CityTuning.Road
    public let geography: CityTuning.Geography
    let seed: Int
    public private(set) var spots: [String: CityPlanSpot] = [:]
    public private(set) var blocks: [CityPlanRect] = []
    public private(set) var parks: [CityPlanRect] = []
    public private(set) var grounds: [CityPlanGround] = []
    public private(set) var edges: [CityStreetEdge] = []
    public private(set) var junctions: [CityPlanJunction] = []
    public private(set) var rails: [[CityStreetPoint]] = []
    public private(set) var neighbourhoods: [CityPlanNeighbourhood] = []
    public private(set) var districts: [CityArea: CityPlanRect] = [:]
    public private(set) var bounds = CityPlanRect(x: 0, y: 0, width: 0, depth: 0)
    public private(set) var riverTop = 0
    public private(set) var bridges: [Int] = []
    public private(set) var crossings: [CityStreetPoint] = []
    private var banks: [String: Bool] = [:]
    private var placeTiles: [Int: [String]] = [:]
    private var edgeTiles: [Int: [Int]] = [:]
    public static let tile = 16_000

    private static func tileKeys(_ rect: CityPlanRect) -> [Int] {
        let columns = max(0, rect.x) / tile...max(0, rect.x + rect.width) / tile
        let rows = max(0, rect.y) / tile...max(0, rect.y + rect.depth) / tile
        return rows.flatMap { row in columns.map { row * 4096 + $0 } }
    }

    public func placeIDs(in rect: CityPlanRect) -> [String] {
        Self.tileKeys(rect).flatMap { placeTiles[$0] ?? [] }
    }

    public func edges(in rect: CityPlanRect) -> [CityStreetEdge] {
        Set(Self.tileKeys(rect).flatMap { edgeTiles[$0] ?? [] }).sorted().map { edges[$0] }
    }

    private mutating func index(_ names: [String]) {
        for (id, spot) in spots.sorted(by: { $0.key < $1.key }) {
            placeTiles[max(0, spot.y) / Self.tile * 4096 + max(0, spot.x) / Self.tile, default: []].append(id)
        }
        for (number, edge) in edges.enumerated() {
            let box = CityPlanRect(x: min(edge.from.x, edge.to.x), y: min(edge.from.y, edge.to.y), width: abs(edge.to.x - edge.from.x), depth: abs(edge.to.y - edge.from.y))
            for key in Self.tileKeys(box) { edgeTiles[key, default: []].append(number) }
        }
        guard !names.isEmpty else { return }
        var used: Set<Int> = []
        for number in neighbourhoods.indices {
            var choice = CityHash.mix(seed, number) % names.count
            while used.contains(choice) && used.count < names.count { choice = (choice + 1) % names.count }
            used.insert(choice)
            neighbourhoods[number].name = names[choice]
        }
    }

    private static let kept = CityPlanCache()
    private static let book = try? CountryBook.bundled()

    private typealias Lot = (id: String, area: CityArea, block: Int, lot: Int, landM2: Int)

    private static func whole(_ countryCode: String, _ cityID: String, _ places: [Lot], tuning: CityTuning) -> (lots: [Lot], opening: [CityArea: Int]) {
        guard let found = book?.countries.first(where: { $0.code == countryCode })?.cities.first(where: { $0.id == cityID }) else { return (places, [:]) }
        let city = CityProfile(countryCode: countryCode, city: found)
        var lots = places
        var seen = Set(places.map(\.id))
        var opening: [CityArea: Int] = [:]
        for area in CityArea.allCases {
            opening[area] = CityLayout.initialBlocks(city, area, tuning: tuning)
            for place in CityLayout.places(city, area, blocks: 0..<CityLayout.borderBlocks(city, area, tuning: tuning), tuning: tuning) where seen.insert(place.id).inserted {
                lots.append((id: place.id, area: place.area, block: place.block, lot: place.lot, landM2: place.landM2))
            }
        }
        return (lots, opening)
    }

    public static func footprint(_ side: Int) -> Int { side <= 2 ? side : 3 + (side - 3) / 3 }

    public init(countryCode: String, cityID: String, places: [(id: String, area: CityArea, block: Int, lot: Int, landM2: Int)], tuning: CityTuning = .bundled) {
        let key = "\(countryCode):\(cityID):\(tuning.rules.layoutVersion):\(places.count):\(places.reduce(0) { CityHash.mix($0, CityHash.text($1.id) &+ $1.landM2) })"
        if let found = Self.kept.plan(key) {
            self = found
            return
        }
        self.init(laying: places, countryCode: countryCode, cityID: cityID, tuning: tuning)
        Self.kept.keep(self, key)
    }

    private init(laying places: [(id: String, area: CityArea, block: Int, lot: Int, landM2: Int)], countryCode: String, cityID: String, tuning: CityTuning) {
        road = tuning.road(country: countryCode) ?? tuning.roads.min { $0.key < $1.key }!.value
        var found = tuning.geography[countryCode] ?? CityTuning.Geography(shore: "river", hills: 20, forest: 20)
        if CityZones.isInland(country: countryCode, city: cityID, tuning: tuning) && found.shore == "sea" { found.shore = "river" }
        geography = found
        seed = CityHash.text("\(countryCode):\(cityID):\(tuning.rules.layoutVersion)")
        let chosen = (tuning.plans["\(countryCode):\(cityID)"] ?? CityPlanType.villages.rawValue).split(separator: "-").map(String.init)
        type = chosen.first.flatMap(CityPlanType.init(rawValue:)) ?? .villages
        guard !places.isEmpty else { return }
        var planner = CityPlanner(type: type, water: chosen.count > 1 ? chosen[1] : "", seed: seed, road: road, geography: found)
        let full = Self.whole(countryCode, cityID, places, tuning: tuning)
        let scale = max(1, (Double(full.lots.count) / 1400).squareRoot())
        var maker = CityMaker(seed: seed, road: road, scheme: planner.make(scale: scale), scale: scale)
        func later(_ place: Lot) -> Int { place.block < (full.opening[place.area] ?? Int.max) ? 0 : 1 }
        for place in full.lots.sorted(by: { (later($0), $0.block, $0.area.rawValue, $0.lot) < (later($1), $1.block, $1.area.rawValue, $1.lot) }) {
            maker.settle(id: place.id, area: place.area, block: place.block, side: Self.footprint(CityPlace.side(landM2: place.landM2)))
        }
        finish(maker, wanted: Set(places.map(\.id)))
        index(tuning.hoodNames[countryCode] ?? [])
    }

    public static let crossingReach = 8000

    public func bankCrossing() -> CityStreetPoint? {
        let middle = (x: bounds.width / 2, y: bounds.depth / 2)
        return crossings.min { (abs($0.x - middle.x) + abs($0.y - middle.y), $0.x, $0.y) < (abs($1.x - middle.x) + abs($1.y - middle.y), $1.x, $1.y) }
    }

    public func nearRiverCrossing(_ id: String) -> Bool {
        guard banks[id] != nil, let spot = spots[id], let crossing = bankCrossing() else { return false }
        let half = spot.side * Self.cell / 2
        return abs(spot.x + half - crossing.x) + abs(spot.y + half - crossing.y) <= Self.crossingReach
    }

    public func across(_ a: String, _ b: String) -> Bool { banks[a] != nil && banks[b] != nil && banks[a] != banks[b] }

    private mutating func finish(_ maker: CityMaker, wanted: Set<String>) {
        let land = maker.land
        let plots = maker.plots.filter { wanted.contains($0.id) }
        var low = CityVector.zero, high = CityVector.zero
        var farthest = 0.0
        for plot in plots {
            low = CityVector(x: min(low.x, plot.centre.x), y: min(low.y, plot.centre.y))
            high = CityVector(x: max(high.x, plot.centre.x), y: max(high.y, plot.centre.y))
            farthest = max(farthest, plot.centre.length)
        }
        let margin = 11.0
        low = low - CityVector(x: margin, y: margin)
        high = high + CityVector(x: margin, y: margin)
        func point(_ v: CityVector) -> CityStreetPoint {
            CityStreetPoint(x: Int(((v.x - low.x) * Double(Self.cell)).rounded()), y: Int(((v.y - low.y) * Double(Self.cell)).rounded()))
        }
        func inside(_ v: CityVector) -> Bool { v.x >= low.x && v.y >= low.y && v.x <= high.x && v.y <= high.y }
        bounds = CityPlanRect(x: 0, y: 0, width: point(high).x, depth: point(high).y)
        let main = land.rivers.first { !$0.canal }
        for plot in plots {
            let size = Int(plot.size) * Self.cell
            let middle = point(plot.centre)
            spots[plot.id] = CityPlanSpot(x: middle.x - size / 2, y: middle.y - size / 2, side: Int(plot.size), turn: plot.turn)
            if let flow = land.flow(plot.centre) { banks[plot.id] = flow.side > 0 }
            blocks.append(CityPlanRect(x: middle.x - size / 2, y: middle.y - size / 2, width: size, depth: size))
        }
        for hood in maker.hoods where plots.contains(where: { ($0.centre - hood.site.at).length < hood.site.radius + 2 }) {
            let radius = Int(hood.site.radius * Double(Self.cell))
            neighbourhoods.append(CityPlanNeighbourhood(area: hood.site.area, at: point(hood.site.at), radius: radius))
            if districts[hood.site.area] == nil {
                let middle = point(hood.site.at)
                districts[hood.site.area] = CityPlanRect(x: middle.x - radius, y: middle.y - radius, width: 2 * radius, depth: 2 * radius)
            }
        }
        var busy: Set<Int> = []
        func square(_ v: CityVector) -> Int { (Int((v.x / 6).rounded(.down)) + 100) * 1000 + Int((v.y / 6).rounded(.down)) + 100 }
        for plot in plots {
            for dx in [-6.0, 0, 6] { for dy in [-6.0, 0, 6] { busy.insert(square(plot.centre + CityVector(x: dx, y: dy))) } }
        }
        for street in maker.streets {
            let pattern: CityStreetPattern = street.level <= 2 ? road.pattern(.centre) : road.pattern(.suburbs)
            var points = street.points
            if street.level == 2 || street.level == 3 {
                guard let first = points.firstIndex(where: { busy.contains(square($0)) }), let last = points.lastIndex(where: { busy.contains(square($0)) }) else { continue }
                points = Array(points[first...last])
            }
            for (from, to) in zip(points, points.dropFirst()) where inside(from) && inside(to) {
                if street.level > 3 {
                    let steps = max(1, Int(((to - from).length / 4).rounded(.up)))
                    if !(0...steps).contains(where: { busy.contains(square(from + (to - from) * (Double($0) / Double(steps)))) }) { continue }
                }
                edges.append(CityStreetEdge(from: point(from), bend: point((from + to) * 0.5), to: point(to), main: street.level <= 2, pattern: pattern, level: street.level))
            }
        }
        for water in land.waters {
            grounds.append(CityPlanGround(kind: .water, outline: water.map(point)))
        }
        func seen(_ blob: CityBlob) -> Bool {
            let at = land.warp.apply(blob.at), reach = blob.radius * 2 * land.warp.scale
            return at.x + reach > low.x && at.x - reach < high.x && at.y + reach > low.y && at.y - reach < high.y
        }
        func drawn(_ kind: CityGroundKind, _ blobs: [CityBlob]) -> [CityPlanGround] {
            blobs.filter(seen).map { CityPlanGround(kind: kind, outline: $0.outline.map { point(land.warp.apply($0)) }) }
        }
        grounds += drawn(.island, land.islands)
        grounds += drawn(.hill, land.hills)
        grounds += drawn(.forest, land.forests.filter { blob in !plots.contains { blob.holds(land.warp.undo($0.centre)) } })
        for open in maker.openings {
            let outline = open.blob.outline.map(point)
            grounds.append(CityPlanGround(kind: open.kind, outline: outline))
            if open.kind == .park { parks.append(CityPlanGround(kind: .park, outline: outline).rect) }
        }
        let line = maker.rail.filter(inside).map(point)
        if line.count > 1 { rails = [line] }
        var kept: [Int] = []
        for node in maker.nodes where inside(node.at) && node.at.length < farthest + 8 {
            let at = point(node.at)
            junctions.append(CityPlanJunction(at: at, kind: .priority, arms: node.star ? 8 : 4, star: node.star, levels: [node.levels.0, node.levels.1]))
            kept.append(node.levels.0)
        }
        crossings = maker.crossings.map(point)
        bridges = maker.bridges.map(point).map(\.x)
        riverTop = main.map { point(land.warp.apply($0.line[$0.line.count / 2])).y - Self.river / 2 } ?? 0
        shareOut(main: kept.map { $0 <= 2 })
    }

    private mutating func shareOut(main: [Bool]) {
        let order = junctions.indices.sorted { (main[$0] ? 0 : 1, draw(junctions[$0].at.x, junctions[$0].at.y, 7), $0) < (main[$1] ? 0 : 1, draw(junctions[$1].at.x, junctions[$1].at.y, 7), $1) }
        let round = (order.count * road.roundabouts + 50) / 100
        let lit = (order.count * road.lights + 50) / 100
        for (rank, index) in order.enumerated() where rank < round + lit {
            junctions[index].kind = rank < round ? .roundabout : .lights
        }
    }

    private func draw(_ x: Int, _ y: Int, _ salt: Int) -> Int {
        CityHash.mix(CityHash.mix(CityHash.mix(seed, x + 100_000), y + 100_000), salt)
    }
}

private final class CityPlanCache: @unchecked Sendable {
    private let lock = NSLock()
    private var plans: [String: CityPlan] = [:]

    func plan(_ key: String) -> CityPlan? {
        lock.lock()
        defer { lock.unlock() }
        return plans[key]
    }

    func keep(_ plan: CityPlan, _ key: String) {
        lock.lock()
        defer { lock.unlock() }
        if plans.count >= 8 { plans.removeAll() }
        plans[key] = plan
    }
}
