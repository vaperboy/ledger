import Foundation

public enum CityStreetPattern: String, Codable, Sendable, CaseIterable {
    case organic, blockperimeter, radial, grid, contour, culdesac, superblock, bigblock

    var bend: (reach: Int, slope: Int) {
        switch self {
        case .grid: return (0, 20)
        case .radial: return (3, 45)
        case .organic: return (9, 60)
        case .contour: return (10, 55)
        case .blockperimeter: return (6, 45)
        case .culdesac: return (8, 55)
        case .superblock: return (5, 35)
        case .bigblock: return (4, 30)
        }
    }

    var linkStep: Int {
        switch self {
        case .grid, .radial: return 6
        case .organic, .blockperimeter, .culdesac: return 7
        case .contour, .superblock, .bigblock: return 9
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
    case water, hill, forest, square, park
}

public struct CityPlanGround: Equatable, Sendable {
    public var kind: CityGroundKind
    public var rect: CityPlanRect
}

public struct CityPlanJunction: Equatable, Sendable {
    public var at: CityStreetPoint
    public var kind: CityJunction
}

public struct CityPlan: Sendable {
    public static let cell = 1000
    public static let gap = 600
    public static let river = 2600
    static let shapingBlocks = 24
    static let wavePeriod = 24_000
    static let column = 500
    static let window = 8
    static let lanes: [[CityArea]] = [[.countryside], [.harbour], [.oldTown, .centre], [.riverside, .suburbs]]

    public let road: CityTuning.Road
    public let geography: CityTuning.Geography
    let seed: Int
    public private(set) var spots: [String: CityPlanSpot] = [:]
    public private(set) var blocks: [CityPlanRect] = []
    public private(set) var parks: [CityPlanRect] = []
    public private(set) var grounds: [CityPlanGround] = []
    public private(set) var edges: [CityStreetEdge] = []
    public private(set) var junctions: [CityPlanJunction] = []
    public private(set) var districts: [CityArea: CityPlanRect] = [:]
    public private(set) var bounds = CityPlanRect(x: 0, y: 0, width: 0, depth: 0)
    public private(set) var riverTop = 0
    public private(set) var bridges: [Int] = []

    private struct Lot {
        var id: String
        var area: CityArea
        var side: Int
        var block: Int
    }

    private struct Placed {
        var lot: Lot
        var x: Int
        var setback: Int
        var turn: Int
    }

    public static func footprint(_ side: Int) -> Int { side <= 2 ? side : 3 + (side - 3) / 3 }

    public init(countryCode: String, cityID: String, places: [(id: String, area: CityArea, block: Int, lot: Int, landM2: Int)], tuning: CityTuning = .bundled) {
        road = tuning.road(country: countryCode) ?? tuning.roads.min { $0.key < $1.key }!.value
        var found = tuning.geography[countryCode] ?? CityTuning.Geography(shore: "river", hills: 20, forest: 20)
        if CityZones.isInland(country: countryCode, city: cityID, tuning: tuning) && found.shore == "sea" { found.shore = "river" }
        geography = found
        seed = CityHash.text("\(countryCode):\(cityID):\(tuning.rules.layoutVersion)")
        var queues: [CityArea: [Lot]] = [:]
        for place in places.sorted(by: { ($0.area.rawValue, $0.block, $0.lot) < ($1.area.rawValue, $1.block, $1.lot) }) {
            queues[place.area, default: []].append(Lot(id: place.id, area: place.area, side: Self.footprint(CityPlace.side(landM2: place.landM2)), block: place.block))
        }
        queues = queues.mapValues(Self.ranked)
        var cells: [CityArea: Int] = [:]
        for (area, lots) in queues {
            cells[area] = lots.filter { $0.block < Self.shapingBlocks }.reduce(0) { $0 + $1.side * $1.side + $1.side }
        }
        var total = 0
        for value in cells.values { total += value }
        var across = 8
        while across * across * 10 < total * 11 { across += 1 }
        let width = across * Self.cell
        var y = 3 * Self.cell
        for (number, lane) in Self.lanes.enumerated() {
            if number == Self.lanes.count - 1 {
                riverTop = y
                y += Self.river
            }
            y = lay(lane, queues: queues, cells: cells, width: width, top: y, number: number)
        }
        bounds = CityPlanRect(x: 0, y: 0, width: width + (geography.shore == "river" ? Self.cell : 4 * Self.cell), depth: y + 3 * Self.cell)
        if !places.isEmpty {
            water(width: width)
            wild(width: width, bottom: y)
        }
        shareOut()
    }

    private static func ranked(_ lots: [Lot]) -> [Lot] {
        let blocks = Dictionary(grouping: lots, by: \.block).sorted { $0.key < $1.key }.map(\.value)
        return stride(from: 0, to: blocks.count, by: window).flatMap { start -> [Lot] in
            let rising = start / window % 2 == 1
            return blocks[start..<min(start + window, blocks.count)].sorted { a, b in
                let first = (a.map(\.side).reduce(0, +), a[0].block), second = (b.map(\.side).reduce(0, +), b[0].block)
                return rising ? first < second : first > second
            }.flatMap { $0 }
        }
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

    public func wave(_ x: Int) -> Int {
        let period = Self.wavePeriod
        let step = ((x + CityHash.mix(seed, 2) % period) % period + period) % period
        let rise = min(step, period - step) * 2000 / period
        let smooth = rise * rise / 1000 * (3000 - 2 * rise) / 1000
        return road.curviness * (2 * smooth - 1000) / 1000
    }

    private static func manner(_ area: CityArea) -> (gap: Int, spread: Int, setback: Int, turn: Int) {
        switch area {
        case .centre, .oldTown: return (0, 1, 1, 0)
        case .riverside, .suburbs: return (100, 150, 300, 0)
        case .harbour: return (150, 350, 350, 0)
        case .countryside: return (100, 500, 700, 14)
        }
    }

    private mutating func lay(_ lane: [CityArea], queues: [CityArea: [Lot]], cells: [CityArea: Int], width: Int, top: Int, number: Int) -> Int {
        let column = Self.column
        let half = Self.gap / 2
        let count = width / column
        var waiting = lane.map { queues[$0] ?? [] }
        var next = lane.map { _ in 0 }
        var sky = [Int](repeating: top, count: count)
        var above: [(x: Int, y: Int, main: Bool)] = []
        var band = 0
        var lowest = top

        func left() -> Bool { waiting.indices.contains { next[$0] < waiting[$0].count } }

        func columns(_ from: Int, _ to: Int) -> ClosedRange<Int> {
            let first = min(max(from / column, 0), count - 1)
            return first...min(max((to - 1) / column, first), count - 1)
        }

        func limits(salt: Int) -> [Int] {
            var shares = lane.indices.map { next[$0] < waiting[$0].count ? max(cells[lane[$0]] ?? 1, 1) : 0 }
            let all = max(shares.reduce(0, +), 1)
            var running = 0
            shares = shares.indices.map { index in
                running += shares[index]
                let jitter = index == shares.count - 1 ? 0 : draw(band * 2 + salt, index, 31 + number) % 5000 - 2500
                return running == all ? width : min(width, max(0, width * running / all + jitter))
            }
            return shares
        }

        func fill(_ reserved: [ClosedRange<Int>], salt: Int) -> [Placed] {
            var row: [Placed] = []
            var x = draw(band, salt, 13 + number) % 400
            let ends = limits(salt: salt)
            var placedCount = 0
            for index in lane.indices {
                let manner = Self.manner(lane[index])
                while next[index] < waiting[index].count {
                    let lot = waiting[index][next[index]]
                    let size = lot.side * Self.cell
                    if let block = reserved.first(where: { x < $0.upperBound && x + size > $0.lowerBound }) {
                        x = block.upperBound
                        continue
                    }
                    if x + size > width || (x + size / 2 > ends[index] && ends[index] < width) { break }
                    let mixed = draw(band * 2 + salt, placedCount, 14 + lane[index].rawValue * 32)
                    row.append(Placed(lot: lot, x: x, setback: mixed % manner.setback, turn: manner.turn == 0 ? 0 : mixed / 3 % (2 * manner.turn + 1) - manner.turn))
                    next[index] += 1
                    placedCount += 1
                    x += size + manner.gap + mixed / 7 % manner.spread
                }
            }
            return row
        }

        while left() {
            let pattern = road.pattern(lane[waiting.indices.first { next[$0] < waiting[$0].count } ?? 0])
            let arriving = above.map { $0.x - half...$0.x + half }
            let upper = fill(arriving, salt: 0)
            let swing = road.curviness * pattern.bend.reach
            let phase = Double(draw(band, number, 11) % 628) / 100
            func sway(_ at: Int) -> Int { swing == 0 ? 0 : Int(Double(swing) * sin(2 * Double.pi * Double(at * column) / Double(Self.wavePeriod) + phase)) }

            var need = (0..<count).map { sky[$0] + half - sway($0) }
            for entry in upper {
                let size = entry.lot.side * Self.cell
                let range = columns(entry.x, entry.x + size)
                let floor = range.map { sky[$0] }.max() ?? top
                var bend = 0
                for at in range { bend = max(bend, sway(range.lowerBound) - sway(at)) }
                for at in range { need[at] = max(need[at], floor + size + entry.setback + half + bend - sway(range.lowerBound)) }
            }
            let slope = pattern.bend.slope * column / 100
            for at in 1..<count { need[at] = max(need[at], need[at - 1] - slope) }
            for at in stride(from: count - 2, through: 0, by: -1) { need[at] = max(need[at], need[at + 1] - slope) }
            let line = (0..<count).map { need[$0] + sway($0) }
            func street(_ x: Int) -> Int { line[min(max(x / column, 0), count - 1)] }

            for entry in upper {
                let size = entry.lot.side * Self.cell
                let y = (columns(entry.x, entry.x + size).map { line[$0] }.min() ?? top) - half - entry.setback - size
                put(entry, y: y)
            }

            var down: [(x: Int, main: Bool)] = []
            if left() {
                var x = pattern.linkStep * Self.cell / 2 + draw(band, number, 17) % 3000
                var index = 0
                while x < width - 2 * Self.cell {
                    down.append((x: x, main: index % pattern.mainEvery == 0))
                    x += pattern.linkStep * Self.cell + draw(band, index, 15 + number) % 3000
                    index += 1
                }
            }
            let lower = fill(down.map { $0.x - half...$0.x + half }, salt: 1)
            for at in 0..<count { sky[at] = max(sky[at], line[at] + half) }
            for entry in lower {
                let size = entry.lot.side * Self.cell
                let range = columns(entry.x, entry.x + size)
                let y = (range.map { line[$0] }.max() ?? top) + half + entry.setback
                put(entry, y: y)
                for at in range { sky[at] = max(sky[at], y + size) }
            }

            let main = band % pattern.mainEvery == 0
            var marks = Set(stride(from: 0, to: width, by: 1500))
            marks.insert(width)
            for link in above { marks = marks.filter { abs($0 - link.x) > 500 }; marks.insert(link.x) }
            for link in down { marks = marks.filter { abs($0 - link.x) > 500 }; marks.insert(link.x) }
            let stops = marks.sorted()
            for (from, to) in zip(stops, stops.dropFirst()) {
                let middle = (from + to) / 2
                edges.append(CityStreetEdge(from: CityStreetPoint(x: from, y: street(from)), bend: CityStreetPoint(x: middle, y: street(middle)),
                                            to: CityStreetPoint(x: to, y: street(to)), main: main, pattern: pattern))
            }
            for link in above {
                let from = CityStreetPoint(x: link.x, y: link.y), to = CityStreetPoint(x: link.x, y: street(link.x))
                edges.append(CityStreetEdge(from: from, bend: CityStreetPoint(x: link.x, y: (from.y + to.y) / 2), to: to, main: link.main, pattern: pattern))
                junctions.append(CityPlanJunction(at: from, kind: .priority))
                junctions.append(CityPlanJunction(at: to, kind: .priority))
            }
            above = down.map { (x: $0.x, y: street($0.x), main: $0.main) }
            lowest = max(lowest, (line.max() ?? top) + half, sky.max() ?? top)
            band += 1
        }

        if number == Self.lanes.count - 2 {
            bridges = [width / 5, width / 2, width * 4 / 5]
        }
        return lowest + half
    }

    private mutating func put(_ entry: Placed, y: Int) {
        let size = entry.lot.side * Self.cell
        spots[entry.lot.id] = CityPlanSpot(x: entry.x, y: y, side: entry.lot.side, turn: entry.turn)
        let rect = CityPlanRect(x: entry.x, y: y, width: size, depth: size)
        blocks.append(rect)
        let area = entry.lot.area
        guard let box = districts[area] else { districts[area] = rect; return }
        let x = min(box.x, rect.x), top = min(box.y, rect.y)
        districts[area] = CityPlanRect(x: x, y: top, width: max(box.x + box.width, rect.x + size) - x, depth: max(box.y + box.depth, rect.y + size) - top)
    }

    private mutating func water(width: Int) {
        let step = 1500
        for x in stride(from: 0, to: bounds.width, by: step) {
            let ripple = draw(x, 0, 41) % 500
            grounds.append(CityPlanGround(kind: .water, rect: CityPlanRect(x: x, y: riverTop + ripple / 2, width: step, depth: Self.river - ripple)))
        }
        guard geography.shore != "river" else { return }
        for y in stride(from: 0, to: bounds.depth, by: step) where y + step <= riverTop || y >= riverTop + Self.river {
            let ripple = draw(0, y, 42) % 1600
            grounds.append(CityPlanGround(kind: .water, rect: CityPlanRect(x: width + Self.cell + ripple, y: y, width: bounds.width - width - Self.cell - ripple, depth: step)))
        }
    }

    private mutating func wild(width: Int, bottom: Int) {
        func scatter(_ kind: CityGroundKind, share: Int, salt: Int) {
            for index in 0..<(width / Self.cell * share / 250) {
                let mixed = draw(index, salt, 43)
                let x = mixed % max(width - 3 * Self.cell, 1)
                let north = mixed / 7 % 3 > 0 || kind == .hill
                let y = north ? mixed / 11 % 800 : bottom + 200 + mixed / 11 % 800
                let wide = 1500 + mixed / 13 % 2000
                grounds.append(CityPlanGround(kind: kind, rect: CityPlanRect(x: x, y: y, width: wide, depth: 1200 + mixed / 17 % 700)))
            }
        }
        scatter(.hill, share: geography.hills, salt: 1)
        scatter(.forest, share: geography.forest, salt: 2)
        openings()
    }

    private mutating func openings() {
        let taken = spots.values.map { CityPlanRect(x: $0.x, y: $0.y, width: $0.side * Self.cell, depth: $0.side * Self.cell) }
        func free(_ rect: CityPlanRect) -> Bool {
            !taken.contains { $0.x < rect.x + rect.width && rect.x < $0.x + $0.width && $0.y < rect.y + rect.depth && rect.y < $0.y + $0.depth }
                && !edges.contains { max($0.from.x, $0.to.x) > rect.x && min($0.from.x, $0.to.x) < rect.x + rect.width
                    && max($0.from.y, $0.to.y) > rect.y - Self.gap / 2 && min($0.from.y, $0.to.y) < rect.y + rect.depth + Self.gap / 2 }
        }
        for (area, box) in districts.sorted(by: { $0.key.rawValue < $1.key.rawValue }) {
            let wanted: CityGroundKind = area == .centre || area == .oldTown ? .square : .park
            let size = wanted == .square ? 2 * Self.cell : Self.cell
            var left = area == .countryside || area == .harbour ? 0 : wanted == .square ? 1 : 4
            var y = box.y
            while left > 0 && y + size <= box.y + box.depth {
                var x = box.x
                while left > 0 && x + size <= box.x + box.width {
                    let rect = CityPlanRect(x: x, y: y, width: size, depth: size)
                    if free(rect) && !grounds.contains(where: { $0.rect.x < x + size && x < $0.rect.x + $0.rect.width && $0.rect.y < y + size && y < $0.rect.y + $0.rect.depth }) {
                        grounds.append(CityPlanGround(kind: wanted, rect: rect))
                        if wanted == .park { parks.append(rect) }
                        left -= 1
                        x += 8 * Self.cell
                    } else {
                        x += 500
                    }
                }
                y += 500
            }
        }
    }
}
