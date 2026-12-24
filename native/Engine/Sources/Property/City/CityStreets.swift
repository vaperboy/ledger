import Foundation

public enum CityStreetPattern: String, Codable, Sendable, CaseIterable {
    case organic, blockperimeter, radial, grid, contour, culdesac, superblock, bigblock

    var jitter: Int {
        switch self {
        case .organic: return 180
        case .culdesac, .contour: return 100
        case .blockperimeter: return 60
        case .radial, .superblock, .bigblock, .grid: return 0
        }
    }

    var dropped: (along: Int, across: Int) {
        switch self {
        case .grid: return (0, 0)
        case .radial: return (10, 10)
        case .blockperimeter: return (8, 30)
        case .organic: return (25, 30)
        case .contour: return (5, 55)
        case .culdesac: return (10, 60)
        case .superblock: return (40, 40)
        case .bigblock: return (50, 55)
        }
    }

    var mainEvery: Int {
        switch self {
        case .superblock, .bigblock, .culdesac: return 4
        default: return 3
        }
    }
}

public enum CityJunction: String, Sendable, CaseIterable {
    case roundabout, lights, priority
}

public struct CityStreetPoint: Equatable, Sendable {
    public var x: Int
    public var y: Int
}

public struct CityStreetEdge: Equatable, Sendable {
    public var from: CityStreetPoint
    public var bend: CityStreetPoint
    public var to: CityStreetPoint
    public var main: Bool
    public var pattern: CityStreetPattern
}

public struct CityPlanSpot: Equatable, Sendable {
    public var x: Int
    public var y: Int
    public var side: Int
}

public struct CityPlanRect: Equatable, Sendable {
    public var x: Int
    public var y: Int
    public var width: Int
    public var depth: Int
}

public struct CityPlanJunction: Equatable, Sendable {
    public var at: CityStreetPoint
    public var kind: CityJunction
}

public struct CityPlan: Sendable {
    public static let cell = 1000
    public static let gap = 800
    public static let districtGap = 2200
    public static let river = 2600
    static let shapingBlocks = 24
    static let wavePeriod = 80_000

    public let road: CityTuning.Road
    let seed: Int
    public private(set) var spots: [String: CityPlanSpot] = [:]
    public private(set) var blocks: [CityPlanRect] = []
    public private(set) var parks: [CityPlanRect] = []
    public private(set) var edges: [CityStreetEdge] = []
    public private(set) var junctions: [CityPlanJunction] = []
    public private(set) var districts: [CityArea: CityPlanRect] = [:]
    public private(set) var bounds = CityPlanRect(x: 0, y: 0, width: 0, depth: 0)
    public private(set) var riverTop = 0
    public private(set) var bridges: [Int] = []

    private struct Block {
        var lots: [(id: String, lot: Int, side: Int)]
        var left: Int { lots.filter { $0.lot % 2 == 0 }.map(\.side).max() ?? 1 }
        var right: Int { lots.filter { $0.lot % 2 == 1 }.map(\.side).max() ?? 1 }
        var top: Int { lots.filter { $0.lot / 2 == 0 }.map(\.side).max() ?? 1 }
        var bottom: Int { lots.filter { $0.lot / 2 == 1 }.map(\.side).max() ?? 1 }
        var width: Int { (left + right) * CityPlan.cell }
        var depth: Int { (top + bottom) * CityPlan.cell }
    }

    private struct District {
        var rows: [[Block]]
        var width: Int
        var depth: Int
    }

    public init(countryCode: String, cityID: String, places: [(id: String, area: CityArea, block: Int, lot: Int, landM2: Int)], tuning: CityTuning = .bundled) {
        road = tuning.road(country: countryCode) ?? tuning.roads.min { $0.key < $1.key }!.value
        seed = CityHash.text("\(countryCode):\(cityID):\(tuning.rules.layoutVersion)")
        var grouped: [CityArea: [Int: Block]] = [:]
        for place in places {
            grouped[place.area, default: [:]][place.block, default: Block(lots: [])].lots.append((place.id, place.lot, CityPlace.side(landM2: place.landM2)))
        }
        let shaped: [CityArea: District] = grouped.mapValues { Self.shape($0) }
        let lanes: [[CityArea]] = [[.countryside], [.oldTown, .centre, .harbour], [.riverside, .suburbs]]
        let spans: [Int] = lanes.map { lane in lane.compactMap { shaped[$0]?.width }.reduce(0) { $0 + $1 + Self.districtGap } }
        let width = spans.max() ?? 0
        var y = 0
        for (number, lane) in lanes.enumerated() {
            var x = width - spans[number]
            var depth = 0
            if number == 2 {
                riverTop = y
                y += Self.river
            }
            for area in lane {
                guard let district = shaped[area] else { continue }
                districts[area] = CityPlanRect(x: x, y: y, width: district.width, depth: district.depth)
                lay(district, area: area, x: x, y: y)
                if number == 2 { bridges.append(x + district.width / 2) }
                x += district.width + Self.districtGap
                depth = max(depth, district.depth)
            }
            y += depth + Self.districtGap
        }
        bounds = CityPlanRect(x: 0, y: 0, width: width, depth: y)
        shareOut()
    }

    private mutating func shareOut() {
        let order = junctions.indices.sorted { (draw(junctions[$0].at.x, junctions[$0].at.y, 7), $0) < (draw(junctions[$1].at.x, junctions[$1].at.y, 7), $1) }
        let round = (order.count * road.roundabouts + 50) / 100
        let lit = (order.count * road.lights + 50) / 100
        for (rank, index) in order.enumerated() where rank < round + lit {
            junctions[index].kind = rank < round ? .roundabout : .lights
        }
    }

    private static func shape(_ found: [Int: Block]) -> District {
        let ordered = found.keys.sorted().map { found[$0]! }
        let shaping = ordered.prefix(shapingBlocks)
        let covered = shaping.reduce(0) { $0 + ($1.width + gap) / cell * (($1.depth + gap) / cell) }
        var side = 1
        while side * side < covered * 2 { side += 1 }
        let limit = max(side * cell, shaping.map(\.width).max() ?? cell)
        var rows: [[Block]] = []
        var used = 0
        for block in ordered {
            if rows.isEmpty || used + block.width > limit {
                rows.append([])
                used = 0
            }
            rows[rows.count - 1].append(block)
            used += block.width + gap
        }
        let width = max(limit, rows.map { row in row.reduce(-gap) { $0 + $1.width + gap } }.max() ?? 0)
        let depth = rows.reduce(-gap) { $0 + (($1.map(\.depth).max() ?? 0) + gap) }
        return District(rows: rows, width: width, depth: max(depth, 0))
    }

    private func draw(_ x: Int, _ y: Int, _ salt: Int) -> Int {
        CityHash.mix(CityHash.mix(CityHash.mix(seed, x + 100_000), y + 100_000), salt)
    }

    public func wave(_ x: Int) -> Int {
        let period = Self.wavePeriod
        let step = ((x + CityHash.mix(seed, 2) % period) % period + period) % period
        let rise = min(step, period - step) * 2000 / period
        let smooth = rise * rise / 1000 * (3000 - 2 * rise) / 1000
        return road.curviness * 7 / 2 * (2 * smooth - 1000) / 1000
    }

    private mutating func lay(_ district: District, area: CityArea, x left: Int, y top: Int) {
        let pattern = road.pattern(area)
        let bends = pattern != .grid
        let half = Self.gap / 2
        func lift(_ x: Int) -> Int { bends ? wave(x) : 0 }
        func point(_ x: Int, _ y: Int) -> CityStreetPoint { CityStreetPoint(x: x, y: y + lift(x)) }
        func edge(_ from: CityStreetPoint, _ to: CityStreetPoint, main: Bool, sway: Int) {
            let bend = CityStreetPoint(x: (from.x + to.x) / 2 + (from.x == to.x ? sway : 0), y: (from.y + to.y) / 2)
            edges.append(CityStreetEdge(from: from, bend: bend, to: to, main: main, pattern: pattern))
        }
        var y = top
        for (r, row) in district.rows.enumerated() {
            let tall = row.map(\.depth).max() ?? 0
            let slide = bends ? draw(r, area.rawValue, 3) % (road.curviness * 7 + 1) : 0
            var x = left + slide
            for (c, block) in row.enumerated() {
                let drop = lift(x + block.width / 2)
                blocks.append(CityPlanRect(x: x, y: y + drop, width: block.width, depth: block.depth))
                for lot in block.lots {
                    let size = lot.side * Self.cell
                    let px = lot.lot % 2 == 0 ? x : x + block.width - size
                    let py = lot.lot / 2 == 0 ? y : y + block.depth - size
                    spots[lot.id] = CityPlanSpot(x: px, y: py + drop, side: lot.side)
                }
                if tall - block.depth >= 2 * Self.cell + half {
                    parks.append(CityPlanRect(x: x, y: y + block.depth + half + drop, width: block.width, depth: tall - block.depth - half))
                }
                let mainRow = r % pattern.mainEvery == 0
                edge(point(x - half, y - half), point(x + block.width + half, y - half), main: mainRow, sway: 0)
                let mainColumn = c % pattern.mainEvery == 0
                if mainColumn || draw(r, c, 4 + area.rawValue * 8) % 100 >= pattern.dropped.across {
                    edge(point(x - half, y - half), point(x - half, y + tall + half), main: mainColumn, sway: bends ? road.curviness * ((r + c) % 2 == 0 ? 2 : -2) : 0)
                }
                if mainRow && mainColumn {
                    junctions.append(CityPlanJunction(at: point(x - half, y - half), kind: .priority))
                }
                if c == row.count - 1 { edge(point(x + block.width + half, y - half), point(x + block.width + half, y + tall + half), main: false, sway: 0) }
                if r == district.rows.count - 1 { edge(point(x - half, y + tall + half), point(x + block.width + half, y + tall + half), main: false, sway: 0) }
                x += block.width + Self.gap
            }
            y += tall + Self.gap
        }
    }
}
