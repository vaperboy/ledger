import Foundation

public struct CityVector: Equatable, Sendable {
    var x: Double
    var y: Double

    static func + (a: CityVector, b: CityVector) -> CityVector { CityVector(x: a.x + b.x, y: a.y + b.y) }
    static func - (a: CityVector, b: CityVector) -> CityVector { CityVector(x: a.x - b.x, y: a.y - b.y) }
    static func * (a: CityVector, k: Double) -> CityVector { CityVector(x: a.x * k, y: a.y * k) }
    func dot(_ other: CityVector) -> Double { x * other.x + y * other.y }
    var length: Double { (x * x + y * y).squareRoot() }
    var side: CityVector { CityVector(x: -y, y: x) }
    var angle: Double { atan2(y, x) }
    var unit: CityVector { length < 0.0001 ? CityVector(x: 1, y: 0) : self * (1 / length) }
    static func turned(_ angle: Double) -> CityVector { CityVector(x: cos(angle), y: sin(angle)) }
    static let zero = CityVector(x: 0, y: 0)
}

struct CityDraw {
    private var state: UInt64

    init(_ seed: Int, _ salt: Int) {
        state = UInt64(bitPattern: Int64(seed)) &* 0x9E37_79B9_7F4A_7C15 &+ UInt64(bitPattern: Int64(salt))
    }

    mutating func unit() -> Double {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return Double((z ^ (z >> 31)) >> 11) / Double(UInt64(1) << 53)
    }

    mutating func between(_ low: Double, _ high: Double) -> Double { low + (high - low) * unit() }
    mutating func count(_ low: Int, _ high: Int) -> Int { low + Int(unit() * Double(high - low + 1)) }
    mutating func sign() -> Double { unit() < 0.5 ? -1 : 1 }
}

struct CityBlob {
    var at: CityVector
    var radius: Double
    var phase: Double
    var stretch: Double = 1
    var tilt: Double = 0

    func edge(_ angle: Double) -> Double {
        let ripple = 1 + 0.22 * sin(3 * angle + phase) + 0.12 * sin(5 * angle + phase * 2.3)
        let turned = angle - tilt
        let oval = 1 / (pow(cos(turned) / stretch, 2) + pow(sin(turned) * stretch, 2)).squareRoot()
        return radius * ripple * oval
    }

    func holds(_ point: CityVector, margin: Double = 0) -> Bool {
        let away = point - at
        let length = away.length
        if length > radius * 1.4 * max(stretch, 1 / stretch) + margin { return false }
        return length < edge(away.angle) + margin
    }

    var outline: [CityVector] {
        (0..<32).map { step in
            let angle = Double(step) / 32 * 2 * Double.pi
            return at + CityVector.turned(angle) * edge(angle)
        }
    }
}

struct CityRiver {
    var line: [CityVector]
    var width: Double
    var canal = false

    func distance(_ point: CityVector) -> (away: Double, side: Double) {
        var best = Double.greatestFiniteMagnitude, side = 0.0
        for (from, to) in zip(line, line.dropFirst()) {
            if abs(from.x - point.x) > best + 8 || abs(from.y - point.y) > best + 8 { continue }
            let run = to - from
            let t = max(0, min(1, (point - from).dot(run) / max(run.dot(run), 0.0001)))
            let off = point - (from + run * t)
            if off.length < best {
                best = off.length
                side = off.dot(run.side)
            }
        }
        return (best, side)
    }

    var outline: [CityVector] {
        var left: [CityVector] = [], right: [CityVector] = []
        for (index, at) in line.enumerated() {
            let run = (line[min(index + 1, line.count - 1)] - line[max(index - 1, 0)]).unit
            left.append(at + run.side * (width / 2))
            right.append(at - run.side * (width / 2))
        }
        return left + right.reversed()
    }

    static func wandering(from: CityVector, to: CityVector, swing: Double, width: Double, draw: inout CityDraw, step: Double = 2.5) -> CityRiver {
        let run = to - from
        let length = run.length
        let first = draw.between(0, 6), second = draw.between(0, 6), wide = draw.between(length / 14, length / 9), near = draw.between(length / 34, length / 22)
        let count = max(2, Int(length / step))
        let line = (0...count).map { number -> CityVector in
            let t = Double(number) / Double(count) * length
            let sway = swing * sin(t / wide + first) + swing * 0.3 * sin(t / near + second)
            let fade = min(1, min(t, length - t) / 12)
            return from + run.unit * t + run.unit.side * (sway * (0.5 + 0.5 * fade))
        }
        return CityRiver(line: line, width: width)
    }
}

struct CityWarp {
    var axis = CityVector(x: 1, y: 0)
    var stretch = 1.0
    var scale = 1.0

    func apply(_ point: CityVector) -> CityVector {
        let a = point.dot(axis) * stretch * scale, b = point.dot(axis.side) / stretch * scale
        return axis * a + axis.side * b
    }

    func undo(_ point: CityVector) -> CityVector {
        let a = point.dot(axis) / stretch / scale, b = point.dot(axis.side) * stretch / scale
        return axis * a + axis.side * b
    }

    func turn(_ angle: Double) -> Double { apply(CityVector.turned(angle)).angle }
}

struct CityLand {
    var warp = CityWarp()
    var seaward: CityVector?
    var coast = 30.0
    var ripple: (Double, Double, Double, Double) = (3.2, 14, 1.4, 5)
    var phase: (Double, Double) = (0, 0)
    var coves: [(at: Double, depth: Double, width: Double)] = []
    var rivers: [CityRiver] = []
    var lakes: [CityBlob] = []
    var islands: [CityBlob] = []
    var hills: [CityBlob] = []
    var forests: [CityBlob] = []

    mutating func sea(toward angle: Double, at coast: Double, draw: inout CityDraw) {
        seaward = CityVector.turned(angle)
        self.coast = coast
        ripple = (draw.between(2, 4.5), draw.between(11, 19), draw.between(1, 2), draw.between(4, 7))
        phase = (draw.between(0, 6), draw.between(0, 6))
    }

    func shoreline(_ t: Double) -> Double {
        var line = coast + ripple.0 * sin(t / ripple.1 + phase.0) + ripple.2 * sin(t / ripple.3 + phase.1)
        for cove in coves { line -= cove.depth * exp(-pow((t - cove.at) / cove.width, 2)) }
        return line
    }

    func salt(_ point: CityVector, margin: Double) -> Bool {
        guard let out = seaward else { return false }
        return point.dot(out) > shoreline(point.dot(out.side)) - margin
    }

    func salted(_ point: CityVector, margin: Double) -> Bool { salt(warp.undo(point), margin: margin) }

    func wet(_ point: CityVector, margin: Double = 0) -> Bool { flooded(warp.undo(point), margin: margin) }

    private func flooded(_ point: CityVector, margin: Double) -> Bool {
        if islands.contains(where: { $0.holds(point, margin: -margin) }) {
            return rivers.contains { $0.canal && $0.distance(point).away < $0.width / 2 + margin }
        }
        if salt(point, margin: margin) { return true }
        if lakes.contains(where: { $0.holds(point, margin: margin) }) { return true }
        return rivers.contains { $0.distance(point).away < $0.width / 2 + margin }
    }

    func high(_ point: CityVector) -> Bool { let at = warp.undo(point); return hills.contains { $0.holds(at) } }

    func wooded(_ point: CityVector) -> Bool { let at = warp.undo(point); return forests.contains { $0.holds(at) } }

    func flow(_ point: CityVector) -> (away: Double, side: Double)? {
        rivers.first { !$0.canal }.map { $0.distance(warp.undo(point)) }
    }

    static let openSea = 8.0
    static let openCoast = 24.0

    var waters: [[CityVector]] {
        var found = rivers.map(\.outline)
        if let out = seaward {
            let reach = CityPlan.span * max(1, warp.scale) / warp.scale
            let line = stride(from: -reach, through: reach, by: 2.5).map { out * shoreline($0) + out.side * $0 }
            found.append(line + [out * (reach * Self.openSea) + out.side * (reach * Self.openCoast), out * (reach * Self.openSea) - out.side * (reach * Self.openCoast)])
        }
        found += lakes.map(\.outline)
        return found.map { $0.map(warp.apply) }
    }

    mutating func relief(seed: Int, hillShare: Int, forestShare: Int, near: Double, keep: (CityVector) -> Bool) {
        var high = CityDraw(seed, 2)
        hills += scatter(&high, count: hillShare / 4, near: near, size: (3.5, 10), keep: keep)
        var wood = CityDraw(seed, 3)
        forests += scatter(&wood, count: forestShare / 3, near: near * 0.8, size: (3, 9), keep: keep)
    }

    private func scatter(_ draw: inout CityDraw, count: Int, near: Double, size: (Double, Double), keep: (CityVector) -> Bool) -> [CityBlob] {
        var found: [CityBlob] = []
        var tries = 0
        while found.count < count && tries < count * 8 {
            tries += 1
            let at = CityVector.turned(draw.between(0, 2 * Double.pi)) * draw.between(near, near + 62)
            let blob = CityBlob(at: at, radius: draw.between(size.0, size.1), phase: draw.between(0, 6), stretch: draw.between(0.65, 1.55), tilt: draw.between(0, 3))
            if !flooded(at, margin: blob.radius * 0.8) && keep(at) { found.append(blob) }
        }
        return found
    }
}
