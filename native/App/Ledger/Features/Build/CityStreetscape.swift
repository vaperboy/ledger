import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif
import Property

struct CityPlotGround: Sendable {
    var x: Double
    var y: Double
    var side: Double
    var area: CityArea
    var empty: Bool
}

struct CityStreetscape: Sendable {
    var patches: [CityMapPatch] = []
    var trees: [(x: Double, y: Double, key: String)] = []
    var benches: [(x: Double, y: Double)] = []
    var kiosks: [(x: Double, y: Double)] = []
    var cars: [(x: Double, y: Double, pick: Int)] = []

    private var taken: Set<Int> = []

    func holds(_ x: Double, _ y: Double, reach: Double) -> Bool {
        for dx in Set([-reach, 0, reach]) {
            for dy in Set([-reach, 0, reach]) where taken.contains(Self.cell(Int((x + dx).rounded(.down)), Int((y + dy).rounded(.down)))) { return true }
        }
        return false
    }

    private static func cell(_ x: Int, _ y: Int) -> Int { (x &+ 4096) &* 16384 &+ (y &+ 4096) }

    init(terrain: CityTerrain, plots: [CityPlotGround], lanes: [CityMapRoad], districts: [(area: CityArea, rect: CityMapRect)],
         soft: [CityMapOutline] = []) {
        var open: Set<Int> = []
        var beside: Set<Int> = []
        for plot in plots {
            for i in Int(plot.x.rounded(.down))..<Int((plot.x + plot.side).rounded(.up)) {
                for j in Int(plot.y.rounded(.down))..<Int((plot.y + plot.side).rounded(.up)) {
                    taken.insert(Self.cell(i, j))
                    if plot.empty { open.insert(Self.cell(i, j)) }
                }
            }
            if plot.empty { continue }
            for i in Int(plot.x.rounded(.down)) - 1...Int((plot.x + plot.side).rounded(.up)) {
                for j in Int(plot.y.rounded(.down)) - 1...Int((plot.y + plot.side).rounded(.up)) { beside.insert(Self.cell(i, j)) }
            }
        }
        for lane in lanes {
            let length: Double = abs(lane.to.x - lane.from.x) + abs(lane.to.y - lane.from.y)
            let steps: Int = max(2, Int(length / 0.4) + 1)
            for step in 0...steps {
                let t: Double = Double(step) / Double(steps), s: Double = 1 - t
                let cx: Double = 2 * lane.bend.x - (lane.from.x + lane.to.x) / 2, cy: Double = 2 * lane.bend.y - (lane.from.y + lane.to.y) / 2
                let x: Double = s * s * lane.from.x + 2 * s * t * cx + t * t * lane.to.x
                let y: Double = s * s * lane.from.y + 2 * s * t * cy + t * t * lane.to.y
                for dx in [-0.35, 0.35] {
                    for dy in [-0.35, 0.35] { taken.insert(Self.cell(Int((x + dx).rounded(.down)), Int((y + dy).rounded(.down)))) }
                }
            }
        }

        func quad(_ x: Double, _ y: Double, _ width: Double, _ depth: Double) -> [CGPoint] {
            [terrain.project(x, y), terrain.project(x + width, y), terrain.project(x + width, y + depth), terrain.project(x, y + depth)]
        }
        func rounded(_ x: Double, _ y: Double, _ width: Double, _ depth: Double, _ bite: Double) -> [CGPoint] {
            [(x + bite, y), (x + width - bite, y), (x + width, y + bite), (x + width, y + depth - bite), (x + width - bite, y + depth),
             (x + bite, y + depth), (x, y + depth - bite), (x, y + bite)].map { (at: (Double, Double)) -> CGPoint in terrain.project(at.0, at.1) }
        }
        func shows(_ x: Double, _ y: Double) -> Bool {
            for back in [0.4, 1.2, 2.0] where open.contains(Self.cell(Int((x - back).rounded(.down)), Int((y - back).rounded(.down)))) { return false }
            return true
        }

        func blocked(_ box: CityMapRect) -> Bool {
            for i in Int(box.x.rounded(.down))..<Int((box.x + box.width).rounded(.up)) {
                for j in Int(box.y.rounded(.down))..<Int((box.y + box.depth).rounded(.up)) {
                    let x: Double = Double(i) + 0.5, y: Double = Double(j) + 0.5
                    if taken.contains(Self.cell(i, j)) || terrain.water(x, y, margin: 0.8) || soft.contains(where: { $0.contains(x, y) }) { return true }
                }
            }
            return false
        }
        var sown: [CityMapRect] = []
        func ploughed(_ box: CityMapRect) -> Bool {
            blocked(box) || sown.contains { box.x < $0.x + $0.width && $0.x < box.x + box.width && box.y < $0.y + $0.depth && $0.y < box.y + box.depth }
        }
        for district in districts where district.area == .countryside {
            let box: CityMapRect = district.rect
            patches += terrain.fields(in: box.x - 0.6, box.y - 0.6, box.width + 1.2, box.depth + 1.2, blocked: ploughed)
            sown.append(CityMapRect(x: box.x - 0.6, y: box.y - 0.6, width: box.width + 1.2, depth: box.depth + 1.2))
        }

        let dense: Set<CityArea> = [.centre, .oldTown]
        let green: [String] = terrain.land.trees
        var done: Set<Int> = []
        for district in districts where district.area != .countryside {
            let box: CityMapRect = district.rect
            var i: Int = Int(box.x.rounded(.down)) / 2 * 2
            while Double(i) < box.x + box.width - 1 {
                var j: Int = Int(box.y.rounded(.down)) / 2 * 2
                while Double(j) < box.y + box.depth - 1 {
                    defer { j += 2 }
                    if !done.insert(Self.cell(i, j)).inserted { continue }
                    let free: [(Int, Int)] = [(i, j), (i + 1, j), (i, j + 1), (i + 1, j + 1)].filter { !taken.contains(Self.cell($0.0, $0.1)) }
                    let mixed: Int = CityMapMetrics.hash(i &+ 9000, j &+ 7000)
                    let x: Double = Double(i), y: Double = Double(j)
                    if terrain.water(x + 1, y + 1, margin: 0.8) || soft.contains(where: { $0.contains(x + 1, y + 1) }) { continue }
                    if free.count < 4 {
                        for (n, at) in free.enumerated() where !green.isEmpty && (mixed >> n) % 3 == 0 && shows(Double(at.0) + 0.5, Double(at.1) + 0.5) {
                            trees.append((x: Double(at.0) + 0.5, y: Double(at.1) + 0.5, key: green[(mixed / 7 + n) % green.count]))
                        }
                        continue
                    }
                    let tree: String? = green.isEmpty ? nil : green[mixed / 11 % green.count]
                    func plant(_ px: Double, _ py: Double) {
                        if let tree, shows(px, py) { trees.append((x: px, y: py, key: tree)) }
                    }
                    let paved: Bool = [(i, j), (i + 1, j), (i, j + 1), (i + 1, j + 1)].contains { beside.contains(Self.cell($0.0, $0.1)) }
                    switch (mixed / 3 % 12, paved, dense.contains(district.area)) {
                    case (0, true, true):
                        patches.append(CityMapPatch(rounded(x + 0.05, y + 0.05, 1.9, 1.9, 0.3), CityLandTones.square))
                        patches.append(CityMapPatch(rounded(x + 0.6, y + 0.6, 0.8, 0.8, 0.3), CityLandTones.lawn))
                        plant(x + 1, y + 1)
                        plant(x + 0.35, y + 0.35)
                        plant(x + 1.65, y + 0.35)
                        plant(x + 0.35, y + 1.65)
                        benches.append((x: x + 1.5, y: y + 1.55))
                    case (1, true, _):
                        patches.append(CityMapPatch(quad(x + 0.1, y + 0.1, 1.8, 1.8), CityLandTones.asphalt))
                        for row in 0...4 {
                            let at: Double = x + 0.25 + 0.375 * Double(row)
                            patches.append(CityMapPatch([terrain.project(at, y + 0.2), terrain.project(at, y + 0.85)], CityLandTones.stripe, alpha: 0.85, width: 0.7))
                            patches.append(CityMapPatch([terrain.project(at, y + 1.15), terrain.project(at, y + 1.8)], CityLandTones.stripe, alpha: 0.85, width: 0.7))
                            if row < 4 && (row == 1 || (mixed >> row) % 3 != 0) { cars.append((x: at + 0.19, y: y + (row % 2 == 0 ? 0.55 : 1.55), pick: mixed >> (row + 2))) }
                        }
                    case (2, true, true):
                        patches.append(CityMapPatch(rounded(x + 0.05, y + 0.05, 1.9, 1.9, 0.2), CityLandTones.square))
                        kiosks.append((x: x + 1.1, y: y + 1.1))
                        plant(x + 0.4, y + 1.5)
                        plant(x + 1.6, y + 0.4)
                    case (3, _, _), (4, _, _):
                        plant(x + 0.5, y + 0.45)
                        plant(x + 1.4, y + 0.55)
                        plant(x + 0.55, y + 1.5)
                        plant(x + 1.5, y + 1.55)
                        benches.append((x: x + 1, y: y + 1.05))
                    case (5, _, _), (6, _, _):
                        for n in 0..<4 { plant(x + 0.3 + 0.45 * Double(n), y + 1.4) }
                    case (7, _, _), (8, _, _):
                        plant(x + 0.55, y + 0.6)
                        plant(x + 1.4, y + 1.35)
                    case (9, _, _), (10, _, _):
                        plant(x + 0.5 + Double(mixed % 5) / 8, y + 0.6 + Double(mixed / 5 % 5) / 8)
                    default:
                        break
                    }
                }
                i += 2
            }
        }
    }
}
