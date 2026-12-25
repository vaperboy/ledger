import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif
import Property

struct CityMapPatch: Equatable, Sendable {
    var points: [CGPoint]
    var tone: UInt32
    var alpha: Double = 1
    var width: Double = 0
    var box: CGRect = .zero

    init(_ points: [CGPoint], _ tone: UInt32, alpha: Double = 1, width: Double = 0) {
        self.points = points
        self.tone = tone
        self.alpha = alpha
        self.width = width
        let xs: [CGFloat] = points.map(\.x), ys: [CGFloat] = points.map(\.y)
        let edge: CGFloat = CGFloat(width)
        box = CGRect(x: (xs.min() ?? 0) - edge, y: (ys.min() ?? 0) - edge,
                     width: (xs.max() ?? 0) - (xs.min() ?? 0) + 2 * edge, height: (ys.max() ?? 0) - (ys.min() ?? 0) + 2 * edge)
    }
}

struct CityMapOutline: Equatable, Sendable {
    let points: [CGPoint]
    private let rows: [Int: [Int]]

    init(_ points: [CGPoint]) {
        self.points = points
        var rows: [Int: [Int]] = [:]
        for i in points.indices {
            let a: CGPoint = points[i], b: CGPoint = points[(i + 1) % points.count]
            let low: Int = Int((Double(min(a.y, b.y)) / 2).rounded(.down)), high: Int = Int((Double(max(a.y, b.y)) / 2).rounded(.down))
            for row in low...high { rows[row, default: []].append(i) }
        }
        self.rows = rows
    }

    func contains(_ x: Double, _ y: Double) -> Bool {
        var inside = false
        for i in rows[Int((y / 2).rounded(.down))] ?? [] {
            let a: CGPoint = points[i], b: CGPoint = points[(i + 1) % points.count]
            let ay: Double = Double(a.y), by: Double = Double(b.y)
            if (ay > y) == (by > y) { continue }
            if Double(a.x) + (y - ay) / (by - ay) * Double(b.x - a.x) > x { inside.toggle() }
        }
        return inside
    }
}

struct CityMapWaterBody: Equatable, Sendable {
    var outline: CityMapOutline
    var rings: [CityMapOutline] = []
    var rocky: Bool = false
}

struct CityMapWater: Equatable, Sendable {
    var bodies: [CityMapWaterBody] = []
    var islands: [CityMapOutline] = []

    func contains(_ x: Double, _ y: Double) -> Bool {
        bodies.contains { $0.outline.contains(x, y) } && !islands.contains { $0.contains(x, y) }
    }
}

enum CityMapGroundKind: String, Sendable, CaseIterable {
    case hill, forest, square, park
}

struct CityMapGround: Equatable, Sendable {
    var kind: CityMapGroundKind
    var outline: CityMapOutline
}

struct CityTerrain: Sendable {
    static let farZoom: Double = 0.16

    let land: CityLand
    let country: String
    let width: Double
    let depth: Double
    let bank: Double
    let sea: Double
    let river: Double
    let fjord: Bool
    var origin: CGPoint = .zero
    var clear: [CityMapRect] = []
    private(set) var flow = CityMapWater()
    private let seed: Int
    private let small: [String: ArtShape]
    private let large: [String: ArtShape]
    private let peaks: [String: ArtShape]
    private let hills: [String: ArtShape]

    init(country: String, width: Double, depth: Double, bank: Double, river: Double, composer: BuildingComposer?) {
        let land = CityLand.of(country)
        self.land = land
        self.country = country
        self.width = width
        self.depth = depth
        self.bank = bank
        self.river = river
        sea = width + 3
        fjord = country == "NO"
        seed = country.unicodeScalars.reduce(17) { $0 &* 31 &+ Int($1.value) }
        func cut(_ keys: [String], _ scale: Double) -> [String: ArtShape] {
            var found: [String: ArtShape] = [:]
            for key in keys {
                if let composer, let art = composer.sprite(composer.set.nature[key], name: key, scale: scale) { found[key] = art }
            }
            return found
        }
        let woods: [String] = land.woods + land.trees
        small = cut(woods, 0.27)
        large = cut(woods, 0.54)
        peaks = cut(land.peaks, land.peakScale)
        hills = cut(land.foothills, 0.42)
    }

    func project(_ x: Double, _ y: Double) -> CGPoint {
        CGPoint(x: (x - y) * CityMapMetrics.unit + Double(origin.x), y: (x + y) * CityMapMetrics.unit * 0.5 + Double(origin.y))
    }

    func world(_ at: CGPoint) -> (x: Double, y: Double) {
        let a: Double = (Double(at.x) - Double(origin.x)) / CityMapMetrics.unit
        let b: Double = (Double(at.y) - Double(origin.y)) / (CityMapMetrics.unit * 0.5)
        return ((a + b) / 2, (b - a) / 2)
    }

    private func roll(_ i: Int, _ j: Int, _ salt: Int) -> Int {
        var value = UInt64(truncatingIfNeeded: seed &+ salt &* 1009) &* 0x9E37_79B9_7F4A_7C15
        value ^= UInt64(truncatingIfNeeded: i) &* 0xBF58_476D_1CE4_E5B9
        value ^= value >> 27
        value ^= UInt64(truncatingIfNeeded: j) &* 0x94D0_49BB_1331_11EB
        value &*= 0xBF58_476D_1CE4_E5B9
        value ^= value >> 31
        return Int(value % 1_000_003)
    }

    func part(_ i: Int, _ j: Int, _ salt: Int) -> Double { Double(roll(i, j, salt) % 10_007) / 10_007 }

    func noise(_ x: Double, _ y: Double, _ period: Double, _ salt: Int) -> Double {
        let u: Double = x / period, v: Double = y / period
        let i: Int = Int(u.rounded(.down)), j: Int = Int(v.rounded(.down))
        let a: Double = u - Double(i), b: Double = v - Double(j)
        let s: Double = a * a * (3 - 2 * a), t: Double = b * b * (3 - 2 * b)
        let top: Double = part(i, j, salt) * (1 - s) + part(i + 1, j, salt) * s
        let low: Double = part(i, j + 1, salt) * (1 - s) + part(i + 1, j + 1, salt) * s
        return top * (1 - t) + low * t
    }

    func riverCentre(_ x: Double) -> Double {
        let bend: Double = sin(x / 9.5 + part(1, 1, 3) * 6) * 0.32 + sin(x / 4.1 + 1.7) * 0.14
        let away: Double = max(0, -x - 4)
        let valley: Double = fjord ? sin(away / 17) * min(away * 0.45, 9) : sin(away / 13) * min(away * 0.25, 4)
        return bank + river * 0.24 + bend + valley
    }

    func riverHalf(_ x: Double) -> Double {
        let base: Double = 0.78 + 0.34 * noise(x, 0, 7, 5)
        let away: Double = max(0, -x - 3)
        return fjord ? base + min(away * 0.34, 7.5) * (0.75 + 0.5 * noise(x, 0, 11, 6)) : base + min(away * 0.02, 0.7)
    }

    func shore(_ y: Double) -> Double {
        guard land.coast else { return .greatestFiniteMagnitude }
        let bays: Double = (noise(0, y, 19, 8) - 0.5) * 11 + (noise(0, y, 6, 9) - 0.5) * 3.2 + (noise(0, y, 2.2, 10) - 0.5) * 0.7
        let mouth: Double = -3.5 * exp(-pow((y - riverCentre(sea)) / 4, 2))
        return max(sea, sea + 3.5 + bays + mouth)
    }

    func water(_ x: Double, _ y: Double, margin: Double = 0) -> Bool {
        if flow.contains(x, y) { return true }
        if margin <= 0 { return false }
        return flow.contains(x - margin, y) || flow.contains(x + margin, y) || flow.contains(x, y - margin) || flow.contains(x, y + margin)
    }

    func natural(length: Double) -> CityMapWater {
        var made = CityMapWater()
        let end: Double = land.coast ? sea + 7 : length
        var north: [CGPoint] = [], south: [CGPoint] = [], core: [CGPoint] = [], back: [CGPoint] = []
        for x in stride(from: -length, through: end, by: 1.0) {
            let centre: Double = riverCentre(x), half: Double = riverHalf(x)
            let rough: Double = (noise(x, 3, 1.7, 12) - 0.5) * 0.24
            north.append(CGPoint(x: x, y: centre - half + rough))
            south.append(CGPoint(x: x, y: centre + half - rough))
            core.append(CGPoint(x: x, y: centre - half * 0.66))
            back.append(CGPoint(x: x, y: centre + half * 0.66))
        }
        made.bodies.append(CityMapWaterBody(outline: CityMapOutline(north + south.reversed()), rings: [CityMapOutline(core + back.reversed())], rocky: fjord))
        guard land.coast else { return made }
        let far: [CGPoint] = [CGPoint(x: sea + length, y: length), CGPoint(x: sea + length, y: -length)]
        func edge(_ out: Double) -> CityMapOutline {
            CityMapOutline(stride(from: -length, through: length, by: 1.0).map { (y: Double) -> CGPoint in
                CGPoint(x: shore(y) + (out > 0 ? out * (0.3 + 1.5 * noise(out, y, 13, 14)) : 0), y: y)
            } + far)
        }
        made.bodies.append(CityMapWaterBody(outline: edge(0), rings: [edge(2.2), edge(9)]))
        return made
    }

    mutating func flood(_ water: CityMapWater) { flow = water }

    func distance(_ x: Double, _ y: Double) -> Double {
        let dx: Double = max(0, max(-x, x - width)), dy: Double = max(0, max(-y, y - depth))
        return (dx * dx + dy * dy).squareRoot()
    }

    private func kept(_ x: Double, _ y: Double, _ margin: Double) -> Bool {
        clear.contains { x > $0.x - margin && x < $0.x + $0.width + margin && y > $0.y - margin && y < $0.y + $0.depth + margin }
    }

    private func above(_ x: Double, _ y: Double) -> Double { -((x - width / 2) + (y - depth / 2)) }

    private func span(_ clip: CGRect, step: Double, pad: CGFloat) -> (i: ClosedRange<Int>, j: ClosedRange<Int>, wide: CGRect) {
        let wide: CGRect = clip.insetBy(dx: -pad, dy: -pad)
        let corners = [CGPoint(x: wide.minX, y: wide.minY), CGPoint(x: wide.maxX, y: wide.minY), CGPoint(x: wide.minX, y: wide.maxY), CGPoint(x: wide.maxX, y: wide.maxY)].map(world)
        let xs: [Double] = corners.map(\.x), ys: [Double] = corners.map(\.y)
        let i0: Int = Int(((xs.min() ?? 0) / step).rounded(.down)), i1: Int = Int(((xs.max() ?? 0) / step).rounded(.up))
        let j0: Int = Int(((ys.min() ?? 0) / step).rounded(.down)), j1: Int = Int(((ys.max() ?? 0) / step).rounded(.up))
        return (i0...max(i0, i1), j0...max(j0, j1), wide)
    }

    func waterways() -> [CityMapPatch] {
        var found: [CityMapPatch] = []
        func shape(_ outline: CityMapOutline) -> [CGPoint] { outline.points.map { project(Double($0.x), Double($0.y)) } }
        let shoreline: Double = CityMapMetrics.unit * 0.6
        for body in flow.bodies {
            let edge: [CGPoint] = shape(body.outline)
            found.append(CityMapPatch(edge + edge.prefix(1), body.rocky ? CityLandTones.rock : CityLandTones.beach, width: shoreline))
        }
        for body in flow.bodies { found.append(CityMapPatch(shape(body.outline), CityLandTones.shallows)) }
        for body in flow.bodies {
            if body.rings.isEmpty {
                let edge: [CGPoint] = shape(body.outline)
                found.append(CityMapPatch(edge, CityLandTones.water))
                found.append(CityMapPatch(edge + edge.prefix(1), CityLandTones.shallows, width: shoreline * 0.5))
            }
            for (step, ring) in body.rings.enumerated() {
                let inner: [CGPoint] = shape(ring)
                found.append(CityMapPatch(inner, step == 0 ? CityLandTones.water : CityLandTones.deep))
                if step == 0 && body.rings.count > 1 { found.append(CityMapPatch(inner + inner.prefix(1), CityLandTones.ripple, alpha: 0.6, width: 1.6)) }
            }
        }
        for island in flow.islands {
            let edge: [CGPoint] = shape(island)
            found.append(CityMapPatch(edge + edge.prefix(1), CityLandTones.shallows, width: shoreline * 2))
            found.append(CityMapPatch(edge + edge.prefix(1), CityLandTones.beach, width: shoreline))
            found.append(CityMapPatch(edge, CityLandTones.lawn))
        }
        return found
    }

    func ripples(in clip: CGRect, zoom: Double) -> [CityMapPatch] {
        if zoom < 0.4 { return [] }
        let step: Double = 2.4
        let grid = span(clip, step: step, pad: 30)
        var found: [CityMapPatch] = []
        for i in grid.i {
            for j in grid.j {
                let x: Double = (Double(i) + part(i, j, 21)) * step, y: Double = (Double(j) + part(i, j, 22)) * step
                if roll(i, j, 23) % 3 != 0 || !water(x, y, margin: -0.5) { continue }
                let at: CGPoint = project(x, y)
                if !grid.wide.contains(at) { continue }
                found.append(CityMapPatch([CGPoint(x: at.x - 6, y: at.y), CGPoint(x: at.x - 2, y: at.y - 1.6), CGPoint(x: at.x + 3, y: at.y - 0.4),
                                           CGPoint(x: at.x + 7, y: at.y - 1.4)], CityLandTones.ripple, alpha: 0.5, width: 1.1))
            }
        }
        return found
    }

    private func field(_ i: Int, _ j: Int, step: Double, x0: Double, y0: Double, wide: Double, deep: Double, detail: Bool, sway: Double = 0.9) -> [CityMapPatch] {
        let kind: Int = roll(i, j, 31) % CityLandTones.crops.count
        func lean(_ a: Int, _ b: Int) -> (Double, Double) {
            ((part(a, b, 32) - 0.5) * sway, (part(a, b, 33) - 0.5) * sway)
        }
        let a = lean(i, j), b = lean(i + 1, j), c = lean(i + 1, j + 1), d = lean(i, j + 1)
        let corner: [(Double, Double)] = [(x0 + a.0, y0 + a.1), (x0 + wide + b.0, y0 + b.1), (x0 + wide + c.0, y0 + deep + c.1), (x0 + d.0, y0 + deep + d.1)]
        let shape: [CGPoint] = corner.map { project($0.0, $0.1) }
        var found: [CityMapPatch] = [CityMapPatch(shape, CityLandTones.crops[kind])]
        if detail {
            let turned: Bool = roll(i, j, 34) % 2 == 0
            let rows: Int = max(3, Int((turned ? deep : wide) / 0.45))
            for row in 1..<rows {
                let share: Double = Double(row) / Double(rows)
                func between(_ p: (Double, Double), _ q: (Double, Double)) -> CGPoint {
                    project(p.0 + (q.0 - p.0) * share, p.1 + (q.1 - p.1) * share)
                }
                let line: [CGPoint] = turned ? [between(corner[0], corner[3]), between(corner[1], corner[2])] : [between(corner[0], corner[1]), between(corner[3], corner[2])]
                found.append(CityMapPatch(line, CityLandTones.furrows[kind], alpha: 0.75, width: 2.2))
            }
        }
        found.append(CityMapPatch(shape + [shape[0]], CityLandTones.hedge, alpha: 0.55, width: 3))
        return found
    }

    static let leastField: Double = 1.6
    static let fieldSway: Double = 0.24

    private func cleared(_ box: CityMapRect, _ blocked: (CityMapRect) -> Bool) -> [CityMapRect] {
        if box.width < Self.leastField || box.depth < Self.leastField { return [] }
        if !blocked(box) { return [box] }
        var first = box, second = box
        if box.width >= box.depth {
            first.width = box.width / 2
            second.x += first.width
            second.width = first.width
        } else {
            first.depth = box.depth / 2
            second.y += first.depth
            second.depth = first.depth
        }
        return cleared(first, blocked) + cleared(second, blocked)
    }

    func fields(in x0: Double, _ y0: Double, _ wide: Double, _ deep: Double, blocked: (CityMapRect) -> Bool = { _ in false }) -> [CityMapPatch] {
        var found: [CityMapPatch] = []
        var x: Double = x0
        var i: Int = 0
        while x < x0 + wide - 1 {
            let across: Double = min(4 + Double(roll(i, 0, 41) % 5), x0 + wide - x)
            var y: Double = y0
            var j: Int = 0
            while y < y0 + deep - 1 {
                let down: Double = min(3 + Double(roll(i, j, 42) % 6), y0 + deep - y)
                for (strip, box) in cleared(CityMapRect(x: x, y: y, width: across, depth: down), blocked).enumerated() {
                    found += field(i + 700 + strip * 50, j, step: 1, x0: box.x + 0.2, y0: box.y + 0.2, wide: box.width - 0.4, deep: box.depth - 0.4, detail: true, sway: Self.fieldSway)
                }
                y += down
                j += 1
            }
            x += across
            i += 1
        }
        return found
    }

    func countryside(in clip: CGRect, zoom: Double) -> (patches: [CityMapPatch], props: [CityMapProp]) {
        let far: Bool = zoom < Self.farZoom
        var patches: [CityMapPatch] = []
        var placed: [(depth: Double, prop: CityMapProp)] = []
        let flat: Bool = land.woodShare < 30

        let plot: Double = 13
        let farm = span(clip, step: plot, pad: 420)
        var farmed: Set<Int> = []
        for i in farm.i {
            for j in farm.j {
                let x0: Double = Double(i) * plot, y0: Double = Double(j) * plot
                let mx: Double = x0 + plot / 2, my: Double = y0 + plot / 2
                let out: Double = distance(mx, my)
                if out < 11 || kept(mx, my, 7) || water(mx, my, margin: 10) || (land.peakScale >= 0.5 && above(mx, my) > 0 && out > 18) { continue }
                if noise(mx, my, 31, 44) < (flat ? 0.4 : 0.6) { continue }
                farmed.insert(i &* 10_000 &+ j)
                let turned: Bool = roll(i, j, 45) % 2 == 0
                var from: Double = 0.4
                var strip: Int = 0
                while from < plot - 1.5 {
                    let width: Double = min(2.2 + Double(roll(i &* 7 &+ strip, j, 46) % 30) / 10, plot - 0.4 - from)
                    let short: Double = Double(roll(i, j &* 7 &+ strip, 47) % 25) / 10
                    patches += field(i &* 31 &+ strip, j, step: plot, x0: x0 + (turned ? from : 0.4 + short / 2), y0: y0 + (turned ? 0.4 + short / 2 : from),
                                     wide: turned ? width - 0.2 : plot - 0.8 - short, deep: turned ? plot - 0.8 - short : width - 0.2, detail: !far && zoom > 0.3)
                    from += width
                    strip += 1
                }
            }
        }

        let step: Double = far ? 4.6 : 2.3
        let trees: [String: ArtShape] = far ? large : small
        let grid = span(clip, step: step, pad: far ? 200 : 120)
        if !land.woods.isEmpty || !land.trees.isEmpty {
            for i in grid.i {
                for j in grid.j {
                    let x: Double = (Double(i) - 0.25 + 1.5 * part(i, j, 51)) * step, y: Double = (Double(j) - 0.25 + 1.5 * part(i, j, 52)) * step
                    let out: Double = distance(x, y)
                    if out < 1.2 + noise(x, y, 5, 58) * 5 || kept(x, y, 1) || water(x, y, margin: far ? 1.6 : 1.1) { continue }
                    let at: CGPoint = project(x, y)
                    if !grid.wide.contains(at) { continue }
                    if farmed.contains(Int((x / plot).rounded(.down)) &* 10_000 &+ Int((y / plot).rounded(.down))) { continue }
                    let wooded: Double = Double(land.woodShare) / 100
                    let climb: Double = land.peakScale >= 0.5 && above(x, y) > 0 ? min(out / 40, 0.3) : 0
                    let thick: Bool = noise(x, y, 8.5, 53) * 0.75 + noise(x, y, 3, 54) * 0.25 < 0.12 + wooded * 0.62 + climb
                    let key: String
                    if thick && !land.woods.isEmpty { key = land.woods[roll(i, j, 55) % land.woods.count] }
                    else if roll(i, j, 56) % 9 == 0 && !land.trees.isEmpty { key = land.trees[roll(i, j, 57) % land.trees.count] }
                    else { continue }
                    if let art = trees[key] {
                        var grown = art
                        grown.scale = art.scale * (0.72 + 0.6 * part(i, j, 59))
                        placed.append((x + y, CityMapProp(art: grown, x: x, y: y, box: CityMapScene.frame(grown, anchoredAt: at))))
                    }
                }
            }
        }

        let ridge: Double = 9.5
        let high = span(clip, step: ridge, pad: 900)
        for i in high.i {
            for j in high.j {
                let x: Double = (Double(i) + 0.1 + 0.8 * part(i, j, 61)) * ridge, y: Double = (Double(j) + 0.1 + 0.8 * part(i, j, 62)) * ridge
                let out: Double = distance(x, y)
                let up: Bool = above(x, y) > -6
                if out < 8 || kept(x, y, 5) || water(x, y, margin: 3.5) || farmed.contains(Int((x / plot).rounded(.down)) &* 10_000 &+ Int((y / plot).rounded(.down))) { continue }
                let chain: Double = noise(x, y, 21, 63)
                if up {
                    let bare: Double = land.peakScale >= 0.5 ? 0 : 0.2
                    if chain < (out < 18 ? 0.57 : 0.4) + bare || noise(x - y, 0.5, 17, 66) < 0.3 { continue }
                }
                else if chain < 0.72 { continue }
                let near: Bool = !up || out < 17
                let choices: [String] = near ? land.foothills : land.peaks
                let key: String = choices[roll(i, j, 64) % max(choices.count, 1)]
                guard let art = (near ? hills : peaks)[key] else { continue }
                var grown = art
                let rise: Double = up ? min(max(out - 8, 0) / 30, 1) : 0
                grown.scale = art.scale * (0.45 + 1.3 * rise + 0.8 * part(i, j, 65) * part(i, j, 67))
                let at: CGPoint = project(x, y)
                let box: CGRect = CityMapScene.frame(grown, anchoredAt: at)
                if !box.intersects(clip) { continue }
                placed.append((x + y, CityMapProp(art: grown, x: x, y: y, box: box)))
            }
        }
        return (patches, placed.sorted { ($0.depth, $0.prop.x) < ($1.depth, $1.prop.x) }.map(\.prop))
    }
}
