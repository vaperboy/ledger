import Foundation

public struct CityLotPoint: Equatable, Sendable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }
}

public struct CityLotBox: Equatable, Sendable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var depth: Double

    public init(x: Double, y: Double, width: Double, depth: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.depth = depth
    }

    public var farX: Double { x + width }
    public var farY: Double { y + depth }
    public var middle: CityLotPoint { CityLotPoint(x: x + width / 2, y: y + depth / 2) }

    public var corners: [CityLotPoint] {
        [CityLotPoint(x: x, y: y), CityLotPoint(x: farX, y: y), CityLotPoint(x: farX, y: farY), CityLotPoint(x: x, y: farY)]
    }

    public func grown(_ by: Double) -> CityLotBox { CityLotBox(x: x - by, y: y - by, width: width + 2 * by, depth: depth + 2 * by) }
}

public struct CityBuiltLot: Equatable, Sendable {
    public var base: CityLotBox
    public var yard: Double
    public var outline: [CityLotPoint]
}

public struct CityLotRoom: Equatable, Sendable {
    public var middle: CityLotPoint
    public var side: Double
    public var turn: Int

    public init(_ spot: CityPlanSpot) {
        let half: Double = Double(spot.side) / 2
        middle = CityLotPoint(x: Double(spot.x) / Double(CityPlan.cell) + half, y: Double(spot.y) / Double(CityPlan.cell) + half)
        side = Double(spot.side)
        turn = spot.turn
    }

    var lean: (along: Double, across: Double) {
        let angle: Double = Double(turn) * Double.pi / 180
        return (abs(cos(angle)), abs(sin(angle)))
    }

    public var outline: [CityLotPoint] {
        let angle: Double = Double(turn) * Double.pi / 180, half: Double = side / 2
        return [(-half, -half), (half, -half), (half, half), (-half, half)].map { (at: (Double, Double)) -> CityLotPoint in
            CityLotPoint(x: middle.x + at.0 * cos(angle) - at.1 * sin(angle), y: middle.y + at.0 * sin(angle) + at.1 * cos(angle))
        }
    }
}

public enum CityLots {
    public static let drawingScale = 0.65
    public static let leastYard = 0.015
    public static let mostYard = 0.45
    public static let yardShare = 0.16
    public static let roadHalf = 0.255
    public static let mainRoadHalf = 0.39

    private static func spare(width: Double, depth: Double, in room: CityLotRoom) -> Double {
        let lean = room.lean
        let tightest: Double = max(width * lean.along + depth * lean.across, width * lean.across + depth * lean.along)
        return (room.side - tightest) / (2 * (lean.along + lean.across))
    }

    public static func fits(width: Double, depth: Double, in room: CityLotRoom) -> Bool {
        spare(width: width, depth: depth, in: room) >= leastYard
    }

    public static func widest(in room: CityLotRoom) -> Double { room.side / (room.lean.along + room.lean.across) - 2 * leastYard }

    public static func reach(side: Double, turn: Double) -> Double {
        let angle: Double = turn * Double.pi / 180
        return side * (abs(cos(angle)) + abs(sin(angle)))
    }

    public static func lot(_ id: String, width: Double, depth: Double, in room: CityLotRoom) -> CityBuiltLot {
        let base = CityLotBox(x: room.middle.x - width / 2, y: room.middle.y - depth / 2, width: width, depth: depth)
        let wanted: Double = max(mostYard, max(width, depth) * yardShare)
        let yard: Double = min(wanted, max(leastYard, spare(width: width, depth: depth, in: room)))
        return CityBuiltLot(base: base, yard: yard, outline: outline(id, around: base.grown(yard), yard: yard))
    }

    public static func rooms(_ plan: CityPlan, built: Set<String>) -> [String: CityLotRoom] {
        let named: [(id: String, spot: CityPlanSpot)] = plan.spots.sorted { $0.key < $1.key }.map { (id: $0.key, spot: $0.value) }
        let plain: [CityLotRoom] = named.map { CityLotRoom($0.spot) }
        let shapes: [Shape] = plain.map { Shape($0.outline) }
        var tiles: [Int: [Int]] = [:]
        for (number, room) in plain.enumerated() { tiles[tile(room.middle), default: []].append(number) }
        var walls: [Int: [Shape]] = [:]
        for wall in self.walls(plan) {
            let shape = Shape(wall.outline)
            let steps: Int = max(1, Int((max(abs(wall.to.x - wall.from.x), abs(wall.to.y - wall.from.y)) / tileSide).rounded(.up)))
            guard steps < 400 else { continue }
            var seen: Set<Int> = []
            for step in 0...steps {
                let share: Double = Double(step) / Double(steps)
                let key: Int = tile(CityLotPoint(x: wall.from.x + (wall.to.x - wall.from.x) * share, y: wall.from.y + (wall.to.y - wall.from.y) * share))
                if seen.insert(key).inserted { walls[key, default: []].append(shape) }
            }
        }
        var settled: [CityLotRoom?] = Array(repeating: nil, count: plain.count)
        var grounds: [Shape?] = Array(repeating: nil, count: plain.count)
        let inUse: [Bool] = named.map { built.contains($0.id) }
        func settle(_ number: Int) {
            let mine: CityLotRoom = plain[number], home: Int = tile(mine.middle)
            let reach: Double = mine.side * 0.71 + mostSpare + farthestNudge
            let window = CityLotBox(x: mine.middle.x - reach, y: mine.middle.y - reach, width: 2 * reach, depth: 2 * reach)
            var others: [(turn: Int?, shape: Shape)] = []
            for column in -1...1 {
                for row in -1...1 {
                    let key: Int = home + column * tileRow + row
                    for other in tiles[key] ?? [] where other != number {
                        if let done = grounds[other] {
                            if done.touches(window) { others.append((turn: nil, shape: done)) }
                        } else if shapes[other].touches(window) {
                            others.append((turn: inUse[other] ? plain[other].turn : nil, shape: shapes[other]))
                        }
                    }
                    for wall in walls[key] ?? [] where wall.touches(window) { others.append((turn: nil, shape: wall)) }
                }
            }
            func grown(_ room: CityLotRoom) -> CityLotRoom {
                let shape = Shape(room.outline)
                var most: Double = mostSpare
                for other in others { most = min(most, freeGround(room, other.turn, shape, other.shape)) }
                var out = room
                out.side = max(0, room.side + 2 * most)
                return out
            }
            var best: CityLotRoom = grown(mine)
            let wanted: Double = mine.side <= tightSide ? mine.side * roomy : leastRoom
            if widest(in: best) < wanted {
                for step in nudges where widest(in: best) < (step.far > nearNudge ? leastRoom : wanted) {
                    let angle: Double = Double(mine.turn + step.turn) * Double.pi / 180
                    var moved = mine
                    moved.middle.x += step.far * cos(angle)
                    moved.middle.y += step.far * sin(angle)
                    var straight = moved
                    straight.turn = 0
                    straight.side = mine.side * straightShare
                    for next in [grown(moved), grown(straight)] where widest(in: next) > widest(in: best) + 0.02 { best = next }
                }
            }
            settled[number] = best
            grounds[number] = Shape(best.outline)
        }
        var order: [Int] = named.indices.filter { inUse[$0] }
        for _ in 0..<rounds {
            settled = Array(repeating: nil, count: plain.count)
            grounds = Array(repeating: nil, count: plain.count)
            for number in order { settle(number) }
            let tight: [Int] = order.filter { number in settled[number].map { widest(in: $0) < leastRoom } ?? false }
            if tight.isEmpty { break }
            let first = Set(tight)
            order = tight + order.filter { !first.contains($0) }
        }
        var found: [String: CityLotRoom] = [:]
        for (number, one) in named.enumerated() { if let room = settled[number] { found[one.id] = room } }
        return found
    }

    private static let rounds = 3
    private static let tightSide = 2.0
    private static let roomy = 1.05
    private static let straightShare = 0.5
    private static let nearNudge = 0.4
    private static let farthestNudge = 1.9
    private static let leastRoom = 0.56
    private static let nudges: [(turn: Int, far: Double)] = [0, 0.12, 0.24, 0.4, 0.6, 0.8, 1.0, 1.2, 1.5, 1.9].flatMap { (far: Double) in
        stride(from: 0, to: far == 0 ? 1 : 360, by: far > nearNudge ? 30 : 45).map { (turn: $0, far: far) }
    }

    private struct Wall {
        var from: CityLotPoint
        var to: CityLotPoint
        var half: Double

        var outline: [CityLotPoint] {
            let dx: Double = to.x - from.x, dy: Double = to.y - from.y
            let length: Double = max((dx * dx + dy * dy).squareRoot(), 1e-6)
            let ux: Double = dx / length * half, uy: Double = dy / length * half
            return [CityLotPoint(x: from.x - ux + uy, y: from.y - uy - ux), CityLotPoint(x: to.x + ux + uy, y: to.y + uy - ux),
                    CityLotPoint(x: to.x + ux - uy, y: to.y + uy + ux), CityLotPoint(x: from.x - ux - uy, y: from.y - uy + ux)]
        }
    }

    private static let mostSpare = 0.6
    private static let railHalf = 0.21
    private static let shoreHalf = 0.05
    private static let tileSide = 10.0
    private static let tileRow = 100_003

    private static func tile(_ at: CityLotPoint) -> Int { Int((at.x / tileSide).rounded(.down)) * tileRow + Int((at.y / tileSide).rounded(.down)) }

    private static func walls(_ plan: CityPlan) -> [Wall] {
        func point(_ at: CityStreetPoint) -> CityLotPoint { CityLotPoint(x: Double(at.x) / Double(CityPlan.cell), y: Double(at.y) / Double(CityPlan.cell)) }
        var found: [Wall] = plan.edges.map { Wall(from: point($0.from), to: point($0.to), half: $0.main ? mainRoadHalf : roadHalf) }
        for line in plan.rails { found += zip(line, line.dropFirst()).map { Wall(from: point($0), to: point($1), half: railHalf) } }
        for ground in plan.grounds where ground.kind == .water || ground.kind == .island {
            found += ground.outline.indices.map { Wall(from: point(ground.outline[$0]), to: point(ground.outline[($0 + 1) % ground.outline.count]), half: shoreHalf) }
        }
        return found
    }

    private struct Shape {
        var points: [CityLotPoint]
        var low: CityLotPoint
        var high: CityLotPoint
        var axes: [CityLotPoint]

        init(_ points: [CityLotPoint]) {
            self.points = points
            low = points[0]
            high = points[0]
            for point in points {
                low = CityLotPoint(x: min(low.x, point.x), y: min(low.y, point.y))
                high = CityLotPoint(x: max(high.x, point.x), y: max(high.y, point.y))
            }
            axes = []
            for index in 0..<2 {
                let nx: Double = points[index + 1].y - points[index].y, ny: Double = points[index].x - points[index + 1].x
                let length: Double = (nx * nx + ny * ny).squareRoot()
                if length > 1e-9 { axes.append(CityLotPoint(x: nx / length, y: ny / length)) }
            }
        }

        func touches(_ box: CityLotBox) -> Bool { low.x < box.farX && high.x > box.x && low.y < box.farY && high.y > box.y }

        func span(_ axis: CityLotPoint) -> (low: Double, high: Double) {
            var low = Double.greatestFiniteMagnitude, high = -Double.greatestFiniteMagnitude
            for point in points {
                let at: Double = point.x * axis.x + point.y * axis.y
                if at < low { low = at }
                if at > high { high = at }
            }
            return (low, high)
        }
    }

    private static func freeGround(_ mine: CityLotRoom, _ theirTurn: Int?, _ a: Shape, _ b: Shape) -> Double {
        var best: Double = -Double.greatestFiniteMagnitude
        func spread(_ turn: Int, _ axis: CityLotPoint) -> Double {
            let angle: Double = Double(turn) * Double.pi / 180
            return abs(axis.x * cos(angle) + axis.y * sin(angle)) + abs(axis.y * cos(angle) - axis.x * sin(angle))
        }
        for axes in [a.axes, b.axes] {
            for axis in axes {
                let own = a.span(axis), other = b.span(axis)
                let gap: Double = max(other.low - own.high, own.low - other.high)
                best = max(best, gap / (spread(mine.turn, axis) + (theirTurn.map { spread($0, axis) } ?? 0)))
            }
        }
        return best
    }

    private static func outline(_ id: String, around box: CityLotBox, yard: Double) -> [CityLotPoint] {
        let drawn: Int = CityHash.text(id)
        let most: Double = min(box.width, box.depth) * 0.35 + yard * 0.3
        func cut(_ salt: Int) -> Double { min(yard * (0.9 + Double(CityHash.mix(drawn, salt) % 100) / 110), most) }
        let square: Int = CityHash.mix(drawn, 9) % 4
        var found: [CityLotPoint] = []
        let turns: [(x: Double, y: Double)] = [(1, 0), (0, 1), (-1, 0), (0, -1)]
        for (number, corner) in box.corners.enumerated() {
            if number == square {
                found.append(corner)
                continue
            }
            let into = turns[(number + 3) % 4], out = turns[number]
            let before: Double = cut(number * 2), after: Double = cut(number * 2 + 1)
            found.append(CityLotPoint(x: corner.x - into.x * before, y: corner.y - into.y * before))
            found.append(CityLotPoint(x: corner.x + out.x * after, y: corner.y + out.y * after))
        }
        return found
    }

    public static func encloses(_ outline: [CityLotPoint], _ box: CityLotBox) -> Bool {
        box.corners.allSatisfy { corner in
            outline.indices.allSatisfy { index in
                let a = outline[index], b = outline[(index + 1) % outline.count]
                return (b.x - a.x) * (corner.y - a.y) - (b.y - a.y) * (corner.x - a.x) >= -1e-9
            }
        }
    }

    public static func overlap(_ a: [CityLotPoint], _ b: [CityLotPoint], slack: Double = 0) -> Bool {
        let mine = Shape(a), theirs = Shape(b)
        if mine.high.x <= theirs.low.x + slack || theirs.high.x <= mine.low.x + slack || mine.high.y <= theirs.low.y + slack || theirs.high.y <= mine.low.y + slack { return false }
        for shape in [a, b] {
            for index in shape.indices {
                let from = shape[index], to = shape[(index + 1) % shape.count]
                let normal = (x: to.y - from.y, y: from.x - to.x)
                let length: Double = (normal.x * normal.x + normal.y * normal.y).squareRoot()
                if length < 1e-9 { continue }
                func reach(_ points: [CityLotPoint]) -> (low: Double, high: Double) {
                    let all: [Double] = points.map { ($0.x * normal.x + $0.y * normal.y) / length }
                    return (all.min() ?? 0, all.max() ?? 0)
                }
                let mine = reach(a), theirs = reach(b)
                if mine.high <= theirs.low + slack || theirs.high <= mine.low + slack { return false }
            }
        }
        return true
    }
}
