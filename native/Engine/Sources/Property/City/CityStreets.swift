import Foundation

public enum CityStreetPattern: String, Codable, Sendable, CaseIterable {
    case organic, blockperimeter, radial, grid, contour, culdesac, superblock, bigblock

    var sway: (reach: Int, period: Int) {
        switch self {
        case .grid, .radial: return (0, 1)
        case .organic: return (22, 11_000)
        case .contour: return (24, 17_000)
        case .blockperimeter: return (17, 13_000)
        case .culdesac: return (14, 12_000)
        case .superblock: return (15, 15_000)
        case .bigblock: return (13, 17_000)
        }
    }

    var linkStep: Int {
        switch self {
        case .grid, .radial: return 6
        case .organic: return 8
        case .blockperimeter: return 7
        case .culdesac: return 7
        case .contour: return 12
        case .superblock: return 11
        case .bigblock: return 12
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

    public init(x: Int, y: Int, side: Int) {
        self.x = x
        self.y = y
        self.side = side
    }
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
    public private(set) var parks: [CityPlanRect] = []
    public private(set) var edges: [CityStreetEdge] = []
    public private(set) var junctions: [CityPlanJunction] = []
    public private(set) var districts: [CityArea: CityPlanRect] = [:]
    public private(set) var bounds = CityPlanRect(x: 0, y: 0, width: 0, depth: 0)
    public private(set) var riverTop = 0
    public private(set) var bridges: [Int] = []

    typealias Lot = (id: String, side: Int)

    struct District {
        var spots: [(id: String, spot: CityPlanSpot)] = []
        var parks: [CityPlanRect] = []
        var edges: [CityStreetEdge] = []
        var junctions: [CityStreetPoint] = []
        var exits: [(from: CityStreetPoint, toLeft: Bool)] = []
        var width = 0
        var depth = 0
    }

    public init(countryCode: String, cityID: String, places: [(id: String, area: CityArea, block: Int, lot: Int, landM2: Int)], tuning: CityTuning = .bundled) {
        road = tuning.road(country: countryCode) ?? tuning.roads.min { $0.key < $1.key }!.value
        seed = CityHash.text("\(countryCode):\(cityID):\(tuning.rules.layoutVersion)")
        var grouped: [CityArea: [(block: Int, lot: Int, id: String, side: Int)]] = [:]
        for place in places {
            grouped[place.area, default: []].append((place.block, place.lot, place.id, CityPlace.side(landM2: place.landM2)))
        }
        var ordered: [CityArea: [Lot]] = [:]
        var covered: [CityArea: Int] = [:]
        for (area, found) in grouped {
            let sorted = found.sorted { ($0.block, $0.lot) < ($1.block, $1.lot) }
            ordered[area] = sorted.map { (id: $0.id, side: $0.side) }
            covered[area] = sorted.filter { $0.block < Self.shapingBlocks }.reduce(0) { $0 + ($1.side + 1) * ($1.side + 1) }
        }
        var total = 0
        for value in covered.values { total += value }
        var across = 1
        while across * across < total * 3 { across += 1 }
        var shaped: [CityArea: District] = [:]
        for lane in Self.lanes {
            var sum = 0
            for area in lane { sum += covered[area] ?? 0 }
            let span = across - 2 * (lane.count - 1)
            var wide: [CityArea: Int] = [:]
            for area in lane {
                guard let lots = ordered[area] else { continue }
                let pattern = road.pattern(area)
                wide[area] = span * (covered[area] ?? 0) / max(sum, 1)
                shaped[area] = pattern == .radial ? ringed(lots, area: area) : banded(lots, wide: wide[area] ?? 0, pattern: pattern, area: area)
            }
            let square = lane.filter { road.pattern($0) != .radial && shaped[$0] != nil }
            guard square.count > 1 else { continue }
            var room = 0, broad = 0
            for area in square {
                room += (shaped[area]?.width ?? 0) / Self.cell * ((shaped[area]?.depth ?? 0) / Self.cell)
                broad += (shaped[area]?.width ?? 0) / Self.cell
            }
            let level = max(room / max(broad, 1), 1)
            for area in square {
                let even = (shaped[area]?.width ?? 0) / Self.cell * ((shaped[area]?.depth ?? 0) / Self.cell) / level
                shaped[area] = banded(ordered[area] ?? [], wide: even, pattern: road.pattern(area), area: area)
            }
        }
        arrange(shaped)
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

    private func draw(_ x: Int, _ y: Int, _ salt: Int) -> Int {
        CityHash.mix(CityHash.mix(CityHash.mix(seed, x + 100_000), y + 100_000), salt)
    }

    static let lanes: [[CityArea]] = [[.countryside], [.oldTown, .centre, .harbour], [.riverside, .suburbs]]

    public func wave(_ x: Int) -> Int {
        let period = Self.wavePeriod
        let step = ((x + CityHash.mix(seed, 2) % period) % period + period) % period
        let rise = min(step, period - step) * 2000 / period
        let smooth = rise * rise / 1000 * (3000 - 2 * rise) / 1000
        return road.curviness * 7 / 2 * (2 * smooth - 1000) / 1000
    }

    private static func segment(_ from: CityStreetPoint, _ bend: CityStreetPoint, _ to: CityStreetPoint, main: Bool, pattern: CityStreetPattern) -> CityStreetEdge {
        CityStreetEdge(from: from, bend: bend, to: to, main: main, pattern: pattern)
    }

    private static func straight(_ from: CityStreetPoint, _ to: CityStreetPoint, main: Bool, pattern: CityStreetPattern) -> CityStreetEdge {
        segment(from, CityStreetPoint(x: (from.x + to.x) / 2, y: (from.y + to.y) / 2), to, main: main, pattern: pattern)
    }

    private struct Row {
        var lots: [(lot: Lot, x: Int, setback: Int)] = []
        var parks: [(x: Int, width: Int)] = []
    }

    private func banded(_ lots: [Lot], wide: Int, pattern: CityStreetPattern, area: CityArea) -> District {
        let cell = Self.cell
        let half = Self.gap / 2
        let step = 250
        let widest = lots.map(\.side).max() ?? 1
        let width = max(wide, widest + 2, 9) * cell
        let linkStep = max(pattern.linkStep, widest + 2) * cell
        let straight = road.pattern(.centre) == .grid && pattern == .bigblock
        let reach = Double(straight ? 0 : road.curviness * pattern.sway.reach)
        let period = Double(pattern.sway.period)
        let reachColumns = width / step + 1
        var sky = [Int](repeating: 0, count: reachColumns)
        var found = District(width: width, depth: 0)
        var next = 0
        var band = 0
        var above: [(x: Int, y: Int, lower: Int, main: Bool, stub: Bool)] = []

        func sway(_ x: Int, _ band: Int) -> Int {
            guard reach > 0 else { return 0 }
            let phase: Double = pattern == .contour ? Double(band) * 0.4 : Double(draw(band, area.rawValue, 11) % 628) / 100
            let second: Double = Double(draw(band, area.rawValue, 12) % 628) / 100
            let turn: Double = 2 * Double.pi * Double(x) / period
            return Int(reach * (0.78 * sin(turn + phase) + 0.22 * sin(turn / 0.43 + second)))
        }

        func low(_ from: Int, _ to: Int, _ band: Int) -> Int {
            var best = sway(from, band)
            for x in stride(from: from, through: to, by: step) { best = min(best, sway(x, band)) }
            return min(best, sway(to, band))
        }

        func high(_ from: Int, _ to: Int, _ band: Int) -> Int {
            var best = sway(from, band)
            for x in stride(from: from, through: to, by: step) { best = max(best, sway(x, band)) }
            return max(best, sway(to, band))
        }

        func columns(_ from: Int, _ to: Int) -> ClosedRange<Int> {
            let first = min(max(from / step, 0), reachColumns - 1)
            return first...min(max((to - 1) / step, first), reachColumns - 1)
        }

        func fill(_ reserved: [ClosedRange<Int>], salt: Int) -> Row {
            var row = Row()
            var x = pattern == .grid ? 0 : draw(band, salt, 13) % 500
            var count = 0
            while next < lots.count {
                let lot = lots[next]
                let size = lot.side * cell
                if let block = reserved.first(where: { x < $0.upperBound && x + size > $0.lowerBound }) {
                    x = block.upperBound
                    continue
                }
                if x + size > width {
                    if row.lots.isEmpty { x = 0 } else { break }
                    if size > width { break }
                    continue
                }
                let mixed = draw(band * 2 + salt, count, 14 + area.rawValue * 32)
                row.lots.append((lot: lot, x: x, setback: pattern == .grid ? 0 : mixed % 120))
                next += 1
                count += 1
                x += size + (pattern == .grid ? 200 : 150 + mixed / 7 % 250)
                if pattern != .grid && mixed / 11 % 9 == 0 && x + 2 * cell < width {
                    row.parks.append((x: x, width: 1600))
                    x += 1800
                }
            }
            return row
        }

        func links(salt: Int) -> [(a: Int, b: Int, main: Bool, stub: Bool)] {
            var made: [(a: Int, b: Int, main: Bool, stub: Bool)] = []
            var x = linkStep
            var index = 0
            while x < width - 2 * cell {
                let mixed = draw(band, index, 15 + area.rawValue * 32)
                let at = pattern == .grid ? x : x + mixed % 1400
                let slant = pattern == .grid ? 0 : mixed / 13 % 1800 - 900
                let stub = pattern == .culdesac && (band + index) % 2 == 0
                made.append((a: at, b: stub ? at : min(max(at + slant, linkStep), width - cell), main: index % pattern.mainEvery == 0, stub: stub))
                x += linkStep + (pattern == .grid ? 0 : mixed / 17 % 2500)
                index += 1
            }
            return made
        }

        while next < lots.count {
            let arriving = above.map { min($0.x, $0.lower) - half - 500...max($0.x, $0.lower) + half + 500 }
            let upper = fill(arriving, salt: 0)
            var base = 0
            for column in 0..<reachColumns {
                base = max(base, sky[column] + half - sway(column * step, band))
            }
            for entry in upper.lots {
                let size = entry.lot.side * cell
                let top = columns(entry.x, entry.x + size).map { sky[$0] }.max() ?? 0
                base = max(base, top + (band == 0 ? 0 : 150) + size + entry.setback + half - low(entry.x, entry.x + size, band))
            }
            for park in upper.parks {
                let floor = columns(park.x, park.x + park.width).map { sky[$0] }.max() ?? 0
                let ceiling = base + low(park.x, park.x + park.width, band) - half
                if ceiling - floor > cell { found.parks.append(CityPlanRect(x: park.x, y: floor, width: park.width, depth: ceiling - floor)) }
            }
            let line = base
            let street = { (x: Int) -> Int in line + sway(x, band) }
            for entry in upper.lots {
                let size = entry.lot.side * cell
                let y = base + low(entry.x, entry.x + size, band) - half - entry.setback - size
                found.spots.append((entry.lot.id, CityPlanSpot(x: entry.x, y: y, side: entry.lot.side)))
            }

            let down = next < lots.count ? links(salt: 1) : []
            let held = down.map { min($0.a, $0.b) - half - 500...max($0.a, $0.b) + half + 500 }
            let lower = fill(held, salt: 1)
            for column in 0..<reachColumns {
                sky[column] = max(sky[column], street(column * step) + half)
            }
            for entry in lower.lots {
                let size = entry.lot.side * cell
                let y = base + high(entry.x, entry.x + size, band) + half + entry.setback
                found.spots.append((entry.lot.id, CityPlanSpot(x: entry.x, y: y, side: entry.lot.side)))
                for column in columns(entry.x, entry.x + size) { sky[column] = max(sky[column], y + size) }
            }

            let main = band % pattern.mainEvery == 0
            var marks: Set<Int> = [0, width]
            for link in above { marks.insert(link.lower) }
            for link in down { marks.insert(link.a) }
            if reach > 0 {
                for x in stride(from: 0, to: width, by: 1500) where !marks.contains(where: { abs($0 - x) < 500 }) { marks.insert(x) }
            }
            let stops = marks.sorted()
            for (from, to) in zip(stops, stops.dropFirst()) {
                let pieces = reach > 0 ? max(1, (to - from + 1499) / 1500) : 1
                for piece in 0..<pieces {
                    let x0 = from + (to - from) * piece / pieces, x1 = from + (to - from) * (piece + 1) / pieces
                    let middle = (x0 + x1) / 2
                    found.edges.append(Self.segment(CityStreetPoint(x: x0, y: street(x0)), CityStreetPoint(x: middle, y: street(middle)),
                                                    CityStreetPoint(x: x1, y: street(x1)), main: main, pattern: pattern))
                }
            }
            found.exits.append((from: CityStreetPoint(x: 0, y: street(0)), toLeft: true))
            found.exits.append((from: CityStreetPoint(x: width, y: street(width)), toLeft: false))
            for link in above where !link.stub {
                let from = CityStreetPoint(x: link.x, y: link.y), to = CityStreetPoint(x: link.lower, y: street(link.lower))
                let lean = pattern == .grid || straight ? 0 : (link.lower % 2 == 0 ? 420 : -420)
                let bend = CityStreetPoint(x: (from.x + to.x) / 2 + lean, y: (from.y + to.y) / 2)
                found.edges.append(Self.segment(from, bend, to, main: link.main, pattern: pattern))
                found.junctions.append(from)
                found.junctions.append(to)
            }
            above = []
            for link in down {
                let y = street(link.a)
                above.append((x: link.a, y: y, lower: link.b, main: link.main, stub: link.stub))
                if link.stub {
                    found.edges.append(Self.segment(CityStreetPoint(x: link.a, y: y), CityStreetPoint(x: link.a - 200, y: y + 900),
                                                    CityStreetPoint(x: link.a + 200, y: y + 1700), main: false, pattern: pattern))
                }
            }
            band += 1
        }

        var lowest = 0
        for edge in found.edges { lowest = max(lowest, edge.from.y, edge.bend.y, edge.to.y) }
        for entry in found.spots { lowest = max(lowest, entry.spot.y + entry.spot.side * cell) }
        found.depth = lowest
        return found
    }

    private func ringed(_ lots: [Lot], area: CityArea) -> District {
        let cell = Double(Self.cell)
        let half = Double(Self.gap / 2)
        let spokeCount = 5 + draw(area.rawValue, 1, 21) % 3
        let turn = Double(draw(area.rawValue, 2, 22) % 628) / 100
        var spokes: [Double] = []
        let apart: Double = 2 * Double.pi / Double(spokeCount)
        for number in 0..<spokeCount {
            let shake: Double = Double(draw(area.rawValue, number, 23) % 30 - 15) / 100
            spokes.append(turn + apart * Double(number) + shake)
        }
        var placed: [(x: Double, y: Double, size: Double)] = []
        var rings: [Double] = [2.4 * cell]
        var outermost = rings[0]
        var next = 0

        func clear(_ x: Double, _ y: Double, _ size: Double) -> Bool {
            for other in placed where abs(other.x - x) < (other.size + size) / 2 + 150 && abs(other.y - y) < (other.size + size) / 2 + 150 { return false }
            let nearX = max(abs(x) - size / 2, 0), nearY = max(abs(y) - size / 2, 0)
            let closest = (nearX * nearX + nearY * nearY).squareRoot()
            let cornerX = abs(x) + size / 2, cornerY = abs(y) + size / 2
            let furthest = (cornerX * cornerX + cornerY * cornerY).squareRoot()
            for ring in rings where closest < ring + half && furthest > ring - half { return false }
            for spoke in spokes {
                let ux = cos(spoke), uy = sin(spoke)
                let along = x * ux + y * uy
                if along <= 0 { continue }
                let off = abs(x * uy - y * ux)
                if off < (size / 2) * (abs(ux) + abs(uy)) + half { return false }
            }
            return true
        }

        func fill(ring: Double, outside: Bool, salt: Int) {
            var angle = turn + Double(salt) * 0.7
            let end = angle + 2 * Double.pi
            while next < lots.count && angle < end {
                let size = Double(lots[next].side) * cell
                let ux = cos(angle), uy = sin(angle)
                let lean = size * (abs(ux) + abs(uy))
                var distance = ring + half + 100 + lean / 2
                if !outside {
                    let inner = ring - half - 100
                    let root = lean * lean - 4 * (size * size / 2 - inner * inner)
                    if root <= 0 { return }
                    distance = (root.squareRoot() - lean) / 2
                    if distance <= size / 2 { return }
                }
                let x = distance * ux, y = distance * uy
                if clear(x, y, size) {
                    placed.append((x: x, y: y, size: size))
                    let cornerX = abs(x) + size / 2, cornerY = abs(y) + size / 2
                    outermost = max(outermost, (cornerX * cornerX + cornerY * cornerY).squareRoot())
                    next += 1
                    angle += (size + 150) / max(distance, cell)
                } else {
                    angle += 0.025
                }
            }
        }

        var number = 0
        while next < lots.count {
            fill(ring: rings[number], outside: true, salt: number * 2)
            if next >= lots.count { break }
            let coming = lots[next..<min(next + 16, lots.count)].map(\.side).max() ?? 1
            let radius = outermost + half + Double(coming) * cell * 1.45 + 500
            rings.append(radius)
            outermost = max(outermost, radius)
            number += 1
            fill(ring: radius, outside: false, salt: number * 2 + 1)
        }

        let edge = max(outermost, rings.last ?? 0) + half
        let extent = max(Int(edge.rounded(.up)), 4500)
        var found = District(width: extent * 2, depth: extent * 2)
        func at(_ radius: Double, _ angle: Double) -> CityStreetPoint {
            CityStreetPoint(x: extent + Int((radius * cos(angle)).rounded()), y: extent + Int((radius * sin(angle)).rounded()))
        }
        for (index, lot) in lots.enumerated() where index < placed.count {
            let spot = placed[index]
            found.spots.append((lot.id, CityPlanSpot(x: extent + Int((spot.x - spot.size / 2).rounded()), y: extent + Int((spot.y - spot.size / 2).rounded()), side: lot.side)))
        }
        let ordered = spokes.map { $0.truncatingRemainder(dividingBy: 2 * Double.pi) }.sorted()
        for (number, radius) in rings.enumerated() {
            for (index, spoke) in ordered.enumerated() {
                let until = index + 1 < ordered.count ? ordered[index + 1] : ordered[0] + 2 * Double.pi
                let pieces = max(1, Int(((until - spoke) * radius / 1500).rounded(.up)))
                for piece in 0..<pieces {
                    let a = spoke + (until - spoke) * Double(piece) / Double(pieces)
                    let b = spoke + (until - spoke) * Double(piece + 1) / Double(pieces)
                    found.edges.append(Self.segment(at(radius, a), at(radius, (a + b) / 2), at(radius, b), main: number % 2 == 0, pattern: .radial))
                }
                found.junctions.append(at(radius, spoke))
            }
        }
        for spoke in spokes {
            let stops = rings + [edge]
            for (from, to) in zip(stops, stops.dropFirst()) where to > from {
                found.edges.append(Self.straight(at(from, spoke), at(to, spoke), main: true, pattern: .radial))
            }
            let end = at(edge, spoke)
            found.exits.append((from: end, toLeft: cos(spoke) < 0))
        }
        found.parks.append(CityPlanRect(x: extent - 1100, y: extent - 1100, width: 2200, depth: 2200))
        return found
    }

    private mutating func arrange(_ shaped: [CityArea: District]) {
        let lanes = Self.lanes
        let spans: [Int] = lanes.map { lane in lane.compactMap { shaped[$0]?.width }.reduce(Self.districtGap) { $0 + $1 + Self.districtGap } }
        let width = spans.max() ?? 0
        let straightened = road.pattern(.centre) == .grid
        let sway = straightened ? 0 : min(road.curviness * 8, 520)
        let shape: CityStreetPattern = straightened ? .grid : .organic
        let half = Self.districtGap / 2

        func lift(_ x: Int, _ y: Int) -> Int { drift(x, 60 + y % 97) }

        func drift(_ along: Int, _ salt: Int) -> Int {
            guard sway > 0 else { return 0 }
            let phase = Double(draw(salt, 0, 31) % 628) / 100
            return Int(Double(sway) * sin(2 * Double.pi * Double(along) / 12_500 + phase))
        }

        var roads: [(y: Int, from: Int, to: Int, salt: Int, stops: Set<Int>)] = []
        var y = half
        var previousLeft = width
        for (number, lane) in lanes.enumerated() {
            let left = width - spans[number]
            var x = left + Self.districtGap
            var depth = 0
            if number == 2 {
                riverTop = y
                y += Self.river + 1800
            }
            let top = y
            var seams: [(x: Int, salt: Int)] = [(left + half, number * 8)]
            for (slot, area) in lane.enumerated() {
                guard let district = shaped[area] else { continue }
                districts[area] = CityPlanRect(x: x, y: top, width: district.width, depth: district.depth)
                let leftSeam = (x: x - half, salt: number * 8 + slot)
                let rightSeam = (x: x + district.width + half, salt: number * 8 + slot + 1)
                place(district, x: x, y: top)
                for exit in district.exits {
                    let from = CityStreetPoint(x: x + exit.from.x, y: top + exit.from.y)
                    let seam = exit.toLeft ? leftSeam : rightSeam
                    let to = CityStreetPoint(x: seam.x + drift(from.y, seam.salt), y: from.y)
                    edges.append(Self.straight(from, to, main: false, pattern: shape))
                    junctions.append(CityPlanJunction(at: to, kind: .priority))
                }
                if number == 2 { bridges.append(x + district.width / 2) }
                x += district.width + Self.districtGap
                seams.append((x - half, number * 8 + slot + 1))
                depth = max(depth, district.depth)
            }
            for area in lane {
                guard let box = districts[area], depth - box.depth > 2 * Self.cell else { continue }
                parks.append(CityPlanRect(x: box.x, y: top + box.depth + Self.cell / 2, width: box.width, depth: depth - box.depth - Self.cell))
            }
            let above = top - (number == 2 ? 900 : half)
            let below = top + depth + half
            for seam in seams {
                let marks = junctions.filter { abs($0.at.x - seam.x) <= sway && $0.at.y > above && $0.at.y < below }.map(\.at.y)
                var stops = Set(marks + [above, below])
                for step in stride(from: above, to: below, by: 1800) where !stops.contains(where: { abs($0 - step) < 600 }) { stops.insert(step) }
                let ordered = stops.sorted()
                func spot(_ at: Int) -> CityStreetPoint {
                    let x = seam.x + drift(at, seam.salt)
                    return CityStreetPoint(x: x, y: at == above || at == below ? at + lift(x, at) : at)
                }
                for (from, to) in zip(ordered, ordered.dropFirst()) {
                    edges.append(Self.segment(spot(from), spot((from + to) / 2), spot(to), main: true, pattern: shape))
                }
            }
            let ends = seams.map { (above: $0.x + drift(above, $0.salt), below: $0.x + drift(below, $0.salt)) }
            let reach = min(previousLeft, left) + half
            if number == 0 || number == 2 {
                roads.append((y: above, from: number == 2 ? min(left, previousLeft) + half : left + half, to: width - half, salt: 40 + number, stops: Set(ends.map(\.above))))
            } else {
                roads[roads.count - 1].from = min(roads[roads.count - 1].from, reach)
                roads[roads.count - 1].stops.formUnion(ends.map(\.above))
            }
            roads.append((y: below, from: left + half, to: width - half, salt: 50 + number, stops: Set(ends.map(\.below))))
            previousLeft = left
            y = top + depth + Self.districtGap
        }
        for lane in roads {
            var stops = lane.stops
            stops.insert(lane.from)
            stops.insert(lane.to)
            for x in stride(from: lane.from, to: lane.to, by: 1800) where !stops.contains(where: { abs($0 - x) < 700 }) { stops.insert(x) }
            let ordered = stops.sorted()
            func spot(_ x: Int) -> CityStreetPoint { CityStreetPoint(x: x, y: lane.y + lift(x, lane.y)) }
            for (from, to) in zip(ordered, ordered.dropFirst()) {
                edges.append(Self.segment(spot(from), spot((from + to) / 2), spot(to), main: true, pattern: shape))
            }
            for x in lane.stops.sorted() { junctions.append(CityPlanJunction(at: spot(x), kind: .priority)) }
        }
        var seen = Set<Int>()
        junctions = junctions.filter { seen.insert($0.at.y * 4_000_000 + $0.at.x).inserted }
        bounds = CityPlanRect(x: 0, y: 0, width: width, depth: y)
    }

    private mutating func place(_ district: District, x: Int, y: Int) {
        func moved(_ p: CityStreetPoint) -> CityStreetPoint { CityStreetPoint(x: p.x + x, y: p.y + y) }
        for entry in district.spots {
            spots[entry.id] = CityPlanSpot(x: entry.spot.x + x, y: entry.spot.y + y, side: entry.spot.side)
        }
        parks += district.parks.map { CityPlanRect(x: $0.x + x, y: $0.y + y, width: $0.width, depth: $0.depth) }
        edges += district.edges.map { Self.segment(moved($0.from), moved($0.bend), moved($0.to), main: $0.main, pattern: $0.pattern) }
        junctions += district.junctions.map { CityPlanJunction(at: moved($0), kind: .priority) }
    }
}
