import Foundation

struct CityMaker {
    struct Street {
        var points: [CityVector]
        var level: Int
        var used = 0
    }

    struct Hood {
        var site: CitySite
        var streets: [Int] = []
        var cursor: [Int: Int] = [:]
        var used = 0
    }

    struct Plot {
        var id: String
        var centre: CityVector
        var size: Double
        var turn: Int
    }

    struct Node {
        var at: CityVector
        var levels: (Int, Int)
        var star = false
    }

    static let fine = 2
    private static let empty: UInt8 = 0, water: UInt8 = 1, hill: UInt8 = 2, wood: UInt8 = 3, paved: UInt8 = 4, built: UInt8 = 5, unknown: UInt8 = 255
    let span: Double
    private let width: Int
    private var buckets: [Int: [Int]] = [:]
    private var boxes: [(low: CityVector, high: CityVector)] = []

    let seed: Int
    var land: CityLand
    private let scheme: CityScheme
    private let curviness: Double
    private(set) var streets: [Street] = []
    private(set) var hoods: [Hood] = []
    private(set) var plots: [Plot] = []
    private(set) var nodes: [Node] = []
    private(set) var bridges: [CityVector] = []
    private(set) var crossings: [CityVector] = []
    private(set) var openings: [(kind: CityGroundKind, blob: CityBlob)] = []
    private(set) var rail: [CityVector] = []
    private var raster: [UInt8]
    private var levels: [UInt8]
    private var next: [CityArea: Int] = [:]
    private var draw: CityDraw

    init(seed: Int, road: CityTuning.Road, scheme: CityScheme, scale: Double) {
        span = CityPlan.span * scale
        width = Int(CityPlan.span * scale) * 2 * Self.fine
        self.seed = seed
        self.scheme = scheme
        land = scheme.land
        curviness = Double(road.curviness)
        raster = [UInt8](repeating: Self.unknown, count: Int(CityPlan.span * scale) * Int(CityPlan.span * scale) * 4 * Self.fine * Self.fine)
        levels = [UInt8](repeating: 0, count: raster.count)
        draw = CityDraw(seed, 4)
        for square in scheme.squares { open(.square, square) }
        for park in scheme.parks { open(.park, park) }
        for trunk in scheme.trunks.sorted(by: { $0.level < $1.level }) { layTrunk(trunk.line, level: trunk.level) }
        bridge()
        rail = scheme.rail.filter { !land.high($0) && !land.salted($0, margin: -1) }
        for point in rail.indices.dropFirst() { pave([rail[point - 1], rail[point]], half: 0.45, level: 0) }
    }

    private func slot(_ at: CityVector) -> Int? {
        let i = Int((at.x * Double(Self.fine)).rounded(.down)) + width / 2, j = Int((at.y * Double(Self.fine)).rounded(.down)) + width / 2
        return i >= 0 && j >= 0 && i < width && j < width ? j * width + i : nil
    }

    private mutating func ground(_ i: Int, _ j: Int) -> UInt8 {
        let x = i + width / 2, y = j + width / 2
        guard x >= 0, y >= 0, x < width, y < width else { return Self.water }
        let at = y * width + x
        if raster[at] == Self.unknown {
            let point = CityVector(x: (Double(i) + 0.5) / Double(Self.fine), y: (Double(j) + 0.5) / Double(Self.fine))
            var kind = Self.empty
            if land.wet(point, margin: 0.3) { kind = Self.water } else if land.high(point) { kind = Self.hill } else if land.wooded(point) { kind = Self.wood }
            raster[at] = kind
        }
        return raster[at]
    }

    private mutating func ground(_ at: CityVector) -> UInt8 {
        ground(Int((at.x * Double(Self.fine)).rounded(.down)), Int((at.y * Double(Self.fine)).rounded(.down)))
    }

    private mutating func open(_ kind: CityGroundKind, _ blob: CityBlob) {
        if land.wet(blob.at, margin: 1) { return }
        openings.append((kind, blob))
        let reach = blob.radius * 1.6 * max(blob.stretch, 1 / blob.stretch)
        for x in stride(from: blob.at.x - reach, through: blob.at.x + reach, by: 0.5) {
            for y in stride(from: blob.at.y - reach, through: blob.at.y + reach, by: 0.5) {
                let point = CityVector(x: x, y: y)
                if blob.holds(point), ground(point) != Self.water, let at = slot(point) { raster[at] = Self.built }
            }
        }
    }

    private mutating func pave(_ points: [CityVector], half: Double, level: Int) {
        for (from, to) in zip(points, points.dropFirst()) {
            let run = to - from
            let steps = max(1, Int(run.length * Double(Self.fine) * 1.5))
            let normal = run.unit.side
            for step in 0...steps {
                let at = from + run * (Double(step) / Double(steps))
                var off = -half
                while off <= half + 0.001 {
                    let point = at + normal * off
                    if ground(point) != Self.water, let found = slot(point), raster[found] != Self.built {
                        raster[found] = Self.paved
                        if level > 0 && (levels[found] == 0 || levels[found] > level) { levels[found] = UInt8(level) }
                    }
                    off += 0.4
                }
            }
        }
    }

    private static func half(_ level: Int) -> Double {
        switch level {
        case 1: return 0.6
        case 2: return 0.45
        case 3: return 0.34
        case 4: return 0.27
        default: return 0.2
        }
    }

    private mutating func layTrunk(_ line: [CityVector], level: Int) {
        var run: [CityVector] = []
        var index = 0
        func close(_ maker: inout CityMaker) {
            if run.count > 1 {
                maker.streets.append(Street(points: run, level: level))
                maker.pave(run, half: Self.half(level), level: level)
            }
            run = []
        }
        while index < line.count {
            let point = line[index]
            if point.length > span - 4 { close(&self); index += 1; continue }
            if land.wet(point) {
                var ahead = index
                while ahead < line.count && land.wet(line[ahead]) { ahead += 1 }
                let span = ahead < line.count ? (line[ahead] - point).length : .infinity
                if span <= 8.5 && !run.isEmpty {
                    let middle = (run[run.count - 1] + line[ahead]) * 0.5
                    let spot = land.warp.undo(middle)
                    let river = land.rivers.first { $0.distance(spot).away < $0.width / 2 + 1.5 }
                    let canal = river?.canal ?? false
                    if !canal && river != nil && !bridges.contains(where: { ($0 - middle).length < 5 }) {
                        if bridges.count >= 4 { close(&self); index = ahead; continue }
                        bridges.append(middle)
                    }
                    if !crossings.contains(where: { ($0 - middle).length < 3 }) { crossings.append(middle) }
                    run.append(line[ahead])
                    index = ahead + 1
                } else {
                    close(&self)
                    index = ahead
                }
                continue
            }
            if let found = slot(point), levels[found] != 0, !run.isEmpty {
                let other = Int(levels[found])
                if abs(other - level) <= 1 && !nodes.contains(where: { ($0.at - point).length < 3 }) && other != level + 9 {
                    nodes.append(Node(at: point, levels: (min(other, level), max(other, level))))
                }
            }
            run.append(point)
            index += 1
        }
        close(&self)
    }

    private mutating func bridge() {
        guard let main = land.rivers.first(where: { !$0.canal }), main.line.count > 8 else { return }
        let line = main.line.map(land.warp.apply)
        let near = line.indices.filter { $0 > 1 && $0 < line.count - 2 && (line[$0] - scheme.heart).length < 45 }
        for index in near.sorted(by: { (line[$0] - scheme.heart).length < (line[$1] - scheme.heart).length }) where bridges.count < 2 {
            let at = line[index]
            if bridges.contains(where: { ($0 - at).length < 11 }) { continue }
            let normal = (line[index + 1] - line[index - 1]).unit.side
            let half = main.width * 0.7
            let from = at - normal * (half + 4), to = at + normal * (half + 4)
            if land.wet(from) || land.wet(to) { continue }
            layTrunk([from, at - normal * half, at, at + normal * half, to], level: 2)
        }
    }

    @discardableResult
    private mutating func trace(_ path: [CityVector], level: Int, bridging: Bool = false) -> [CityVector] {
        guard path.count > 1 else { return [] }
        var run = [path[0]]
        var travelled = 0.0
        var joined: (CityVector, Int)?
        var bridged: CityVector?
        var index = 1
        var point = path[0]
        while index < path.count && travelled < 150 {
            let target = path[index]
            let gap = target - point
            if gap.length < 0.3 { index += 1; continue }
            let next = point + gap.unit * min(0.5, gap.length)
            travelled += (next - point).length
            let kind = ground(next)
            if kind == Self.water {
                guard bridging else { break }
                var far = next
                var span = 0.0
                while land.wet(far) && span < 7 { far = far + gap.unit * 0.5; span += 0.5 }
                if span >= 7 { break }
                let spot = land.warp.undo(next)
                let canal = land.rivers.first { $0.distance(spot).away < $0.width / 2 + 1 }?.canal ?? false
                if !canal { break }
                bridged = (next + far) * 0.5
                run.append(far)
                point = far
                travelled += span
                while index < path.count && (path[index] - far).dot(gap.unit) < 0.5 { index += 1 }
                continue
            }
            if (kind == Self.hill && level < 3) || kind == Self.built || taken(next, reach: Self.half(level)) { break }
            if travelled > 1.1 {
                if let found = slot(next), levels[found] != 0 {
                    let other = Int(levels[found])
                    if abs(other - level) <= 1 {
                        joined = (next, other)
                        run.append(next)
                        break
                    }
                    if other == 1 && level >= 2 && level <= 3 {
                        run.append(next)
                        point = next
                        continue
                    }
                    break
                }
                let normal = gap.unit.side
                let room = level >= 4 ? 1.35 : 1.0
                let beside = [normal * room, normal * -room].contains { off in slot(next + off).map { levels[$0] != 0 } ?? false }
                if beside && travelled > 2.2 { break }
            }
            run.append(next)
            point = next
        }
        var length = 0.0
        for (from, to) in zip(run, run.dropFirst()) { length += (to - from).length }
        guard length >= 2 else { return [] }
        if let bridged { crossings.append(bridged) }
        if let joined { nodes.append(Node(at: joined.0, levels: (min(level, joined.1), max(level, joined.1)))) }
        var thin = [run[0]]
        for spot in run.dropFirst() where (spot - thin[thin.count - 1]).length >= 1.4 { thin.append(spot) }
        if (run[run.count - 1] - thin[thin.count - 1]).length > 0.2 { thin.append(run[run.count - 1]) }
        streets.append(Street(points: thin, level: level))
        pave(thin, half: Self.half(level), level: level)
        return thin
    }

    private func path(from: CityVector, heading: Double, length: Double, sway: Double, phase: Double, turn: Double = 0) -> [CityVector] {
        var points = [from]
        var at = from
        var walked = 0.0
        while walked < length {
            walked += 1.2
            let angle = heading + sway * sin(walked / 3.4 + phase) + turn * walked
            at = at + CityVector.turned(angle) * 1.2
            points.append(at)
        }
        return points
    }

    private mutating func boxed() {
        while boxes.count < streets.count {
            let points = streets[boxes.count].points
            var low = points[0], high = points[0]
            for point in points {
                low = CityVector(x: min(low.x, point.x), y: min(low.y, point.y))
                high = CityVector(x: max(high.x, point.x), y: max(high.y, point.y))
            }
            boxes.append((low, high))
        }
    }

    private func gap(_ index: Int, _ point: CityVector) -> Double {
        let box = boxes[index]
        return max(0, max(box.low.x - point.x, point.x - box.high.x)) + max(0, max(box.low.y - point.y, point.y - box.high.y))
    }

    private mutating func nearest(_ point: CityVector, levels wanted: ClosedRange<Int>) -> (at: CityVector, level: Int, along: CityVector)? {
        boxed()
        var best: (at: CityVector, level: Int, along: CityVector)?
        var away = Double.greatestFiniteMagnitude
        for (index, street) in streets.enumerated() where wanted.contains(street.level) {
            if gap(index, point) > away * 1.5 { continue }
            for (from, to) in zip(street.points, street.points.dropFirst()) {
                let run = to - from
                let t = max(0, min(1, (point - from).dot(run) / max(run.dot(run), 0.0001)))
                let on = from + run * t
                if (point - on).length < away {
                    away = (point - on).length
                    best = (on, street.level, run.unit)
                }
            }
        }
        return best
    }

    private mutating func layStreets(_ index: Int) {
        let site = hoods[index].site
        var roll = CityDraw(seed, 100 + index * 7 + site.area.rawValue)
        let first = streets.count
        let style = site.style
        let square = scheme.square
        let facing = square ?? site.angle
        var spine = CityVector.turned(facing)
        let reach = site.radius * site.stretch.squareRoot()
        var rootAt = site.at
        if let found = nearest(site.at, levels: 2...2), (found.at - site.at).length > 1.5 {
            let gap = found.at - site.at
            if gap.length > site.radius * 0.6 {
                let bend = gap.unit.side * roll.between(-4, 4)
                let corner = square.map { found.at + CityVector.turned($0) * gap.dot(CityVector.turned($0)) }
                trace([found.at, corner ?? (found.at + site.at) * 0.5 + bend, site.at], level: 3, bridging: true)
            } else {
                rootAt = found.at
                spine = found.along.side.dot(site.at - found.at) < 0 ? found.along.side * -1 : found.along.side
                spine = CityVector.turned(scheme.squared(spine.angle))
            }
        }
        var spines: [[CityVector]] = []
        if rootAt == site.at {
            for flip in [1.0, -1.0] {
                let line = trace(path(from: site.at, heading: facing + (flip < 0 ? Double.pi : 0), length: reach, sway: style == .grid || square != nil ? 0 : 0.22, phase: roll.between(0, 6)), level: 3)
                if !line.isEmpty { spines.append(line) }
            }
        } else {
            let line = trace(path(from: rootAt, heading: spine.angle, length: reach + (site.at - rootAt).length, sway: style == .grid || square != nil ? 0 : 0.2, phase: roll.between(0, 6)), level: 3)
            if !line.isEmpty { spines.append(line) }
        }
        if style == .star {
            for arm in 0..<8 {
                trace(path(from: site.at + CityVector.turned(Double(arm) * 0.785 + 0.3) * 0.6, heading: Double(arm) * 0.785 + 0.3, length: site.radius + 1, sway: 0, phase: 0), level: 4)
            }
            var circle = 4.0
            while circle < site.radius {
                trace((0...40).map { site.at + CityVector.turned(Double($0) / 40 * 6.283) * circle }, level: 4)
                circle += 4.6
            }
            nodes.append(Node(at: site.at, levels: (3, 4), star: true))
        }
        let spacing: Double, sway: Double, spread: Double, long: Double, jitter: Double
        switch style {
        case .crooked: spacing = 3.7; sway = 0.55; spread = 0.5; long = 0.85; jitter = 1.3
        case .star: spacing = 6; sway = 0.1; spread = 0.2; long = 0.6; jitter = 0.5
        case .blocks: spacing = 4.6; sway = 0.06; spread = 0.14; long = 1.1; jitter = 1.2
        case .grid: spacing = 4.8; sway = 0; spread = 0; long = 1.15; jitter = 0.5
        case .loops: spacing = 5.2; sway = 0.3; spread = 0.3; long = 0.85; jitter = 1.5
        case .contour: spacing = 5.4; sway = 0.34; spread = 0.22; long = 0.9; jitter = 1.2
        case .estate: spacing = 7.5; sway = 0.12; spread = 0.3; long = 0.9; jitter = 1.5
        case .works: spacing = 9; sway = 0.03; spread = 0.1; long = 1.0; jitter = 2
        case .farm: spacing = 9.5; sway = 0.2; spread = 0.4; long = 0.8; jitter = 3
        }
        let wave = square == nil ? sway : 0, fan = square == nil ? spread : 0
        var locals: [[CityVector]] = []
        for line in spines {
            var walked = 0.0, mark = roll.between(0.8, spacing)
            for (from, to) in zip(line, line.dropFirst()) {
                walked += (to - from).length
                if walked < mark { continue }
                mark = walked + max(2.6, spacing + roll.between(-jitter, jitter))
                let heading = scheme.squared((to - from).angle)
                for flip in [1.0, -1.0] {
                    if style == .farm && roll.unit() < 0.4 { continue }
                    let angle = heading + flip * (1.5708 + roll.between(-fan, fan))
                    let length = site.radius * long * roll.between(0.6, 1.25)
                    let turn = style == .loops && square == nil ? flip * roll.between(0.04, 0.11) : 0
                    let local = trace(path(from: to, heading: angle, length: length, sway: wave, phase: roll.between(0, 6), turn: turn), level: 4)
                    if !local.isEmpty { locals.append(local) }
                }
            }
        }
        let cross = style == .grid || style == .blocks ? spacing * 1.25 : style == .crooked ? spacing : spacing * 1.5
        for line in locals {
            var walked = 0.0, mark = roll.between(cross * 0.6, cross * 1.2)
            for (from, to) in zip(line, line.dropFirst()) {
                walked += (to - from).length
                if walked < mark { continue }
                mark = walked + cross + roll.between(-1, jitter)
                for flip in [1.0, -1.0] {
                    if style != .grid && style != .blocks && roll.unit() < 0.45 { continue }
                    let angle = scheme.squared((to - from).angle) + flip * (1.5708 + roll.between(-fan, fan))
                    trace(path(from: to, heading: angle, length: style == .works ? 8 : spacing * roll.between(0.9, 1.6), sway: wave, phase: roll.between(0, 6)), level: style == .crooked ? 5 : 4)
                }
            }
        }
        if (site.area == .suburbs || site.area == .riverside) && roll.unit() < 0.6 {
            let at = site.at + CityVector(x: roll.between(-5, 5), y: roll.between(-5, 5))
            let blob = CityBlob(at: at, radius: roll.between(1, 1.9), phase: roll.between(0, 6), stretch: roll.between(0.7, 1.5), tilt: roll.between(0, 3))
            var clear = true
            for dx in [-2.0, 0, 2] { for dy in [-2.0, 0, 2] { if let found = slot(at + CityVector(x: dx, y: dy)), levels[found] != 0 { clear = false } } }
            if clear { open(.park, blob) }
        }
        if (site.area == .oldTown || site.area == .centre) && style != .grid && roll.unit() < 0.7 {
            open(.square, CityBlob(at: site.at + CityVector.turned(roll.between(0, 6)) * 2.4, radius: roll.between(1, 1.5), phase: roll.between(0, 6), stretch: roll.between(0.7, 1.5), tilt: roll.between(0, 3)))
        }
        var made = Array(first..<streets.count)
        boxed()
        let around = streets.indices.filter { $0 < first && streets[$0].level >= 2 && gap($0, site.at) < site.radius && streets[$0].points.contains { ($0 - site.at).length < site.radius } }
        made += around
        hoods[index].streets = made
    }

    private func room(_ area: CityArea) -> Int {
        switch area {
        case .centre: return 190
        case .oldTown: return 130
        case .riverside: return 70
        case .suburbs: return 90
        case .harbour: return 70
        case .countryside: return 30
        }
    }

    private func empty(_ at: CityVector) -> Bool {
        let away = at - scheme.heart
        guard scheme.gap.width > 0, away.length > 17 else { return false }
        return abs(atan2(sin(away.angle - scheme.gap.toward), cos(away.angle - scheme.gap.toward))) < scheme.gap.width / 2
    }

    private mutating func crowded(_ at: CityVector, _ radius: Double) -> Bool {
        var taken = 0, open = 0
        for dx in -2...2 {
            for dy in -2...2 {
                let point = at + CityVector(x: Double(dx), y: Double(dy)) * (radius * 0.4)
                if ground(point) != Self.empty { taken += 1; continue }
                open += 1
                if clashes(point, 3, 0, margin: 0) || slot(point).map({ levels[$0] != 0 }) ?? false { taken += 1; open -= 1 }
            }
        }
        return open < 17
    }

    private mutating func openHood(_ area: CityArea) -> Bool {
        let listed = scheme.sites[area] ?? []
        while (next[area] ?? 0) < listed.count + 1500 {
            let number = next[area] ?? 0
            next[area] = number + 1
            var site: CitySite
            if number < listed.count {
                site = listed[number]
            } else {
                var roll = CityDraw(seed, area.rawValue * 700 + number + 300)
                let roads = streets.filter { $0.level == 2 || $0.level == 3 }
                guard !roads.isEmpty else { return false }
                let street = roads[Int(roll.unit() * Double(roads.count))]
                var on = street.points[Int(roll.unit() * Double(street.points.count))]
                let core = area == .centre || area == .oldTown
                if core { on = scheme.heart + CityVector.turned(roll.between(0, 6.28)) * roll.between(0, 10 + Double(number - listed.count) * 0.2) }
                let outward = Double(max(0, number - listed.count - 200)) * 0.04
                let off = CityVector.turned(roll.between(0, 6.28)) * roll.between(core ? 0 : 6, (core ? 6 : 24) + outward)
                let afield = !core && number > listed.count + 100 && number % 2 == 0
                let spot = afield ? scheme.heart + CityVector.turned(roll.between(0, 6.28)) * roll.between(25, min(span - 20, 55 + Double(number - listed.count) * 0.12)) : on + off
                site = CitySite(area: area, at: spot, radius: roll.between(core ? 6 : 8, core ? 10 : 13), angle: roll.between(0, 3.14), stretch: roll.between(0.7, 1.4),
                                style: listed.first?.style ?? .farm)
                if !core && (site.at - scheme.heart).length < 18 + min(30, Double(number - listed.count) * 0.12) { continue }
            }
            var at = site.at
            if site.firm {
                var tries = 0
                while (land.wet(at, margin: 3) || land.high(at)) && tries < 40 {
                    at = at + (scheme.heart - at).unit * 1.5 + CityVector.turned(Double(tries) * 2.4) * 1.5
                    tries += 1
                }
                site.at = at
            }
            if land.wet(at, margin: 2) || (land.high(at) && area != .suburbs && area != .countryside) || at.length > span - site.radius - 4 { continue }
            if !site.firm && empty(at) { continue }
            if !site.firm && area != .centre && area != .oldTown && number < listed.count + 1200 && crowded(at, site.radius) { continue }
            if !site.firm && hoods.contains(where: { ($0.site.at - at).length < ($0.site.radius + site.radius) * (area == .centre || area == .oldTown ? 0.3 : number < listed.count + 150 ? 0.62 : number < listed.count + 600 ? 0.36 : 0.2) }) { continue }
            hoods.append(Hood(site: site))
            layStreets(hoods.count - 1)
            return true
        }
        return false
    }

    private static func bucket(_ x: Int, _ y: Int) -> Int { x * 100_003 + y }

    private func clashes(_ centre: CityVector, _ size: Double, _ turn: Double, margin: Double) -> Bool {
        let along = CityVector.turned(turn)
        let x = Int((centre.x / 8).rounded(.down)), y = Int((centre.y / 8).rounded(.down))
        for i in x - 1...x + 1 {
            for j in y - 1...y + 1 {
                guard let listed = buckets[Self.bucket(i, j)] else { continue }
                for index in listed {
                    let other = plots[index]
                    let away = other.centre - centre
                    let most = (size + other.size) * 0.75 + margin
                    if abs(away.x) > most || abs(away.y) > most { continue }
                    let theirs = CityVector.turned(Double(other.turn) * Double.pi / 180)
                    var apart = false
                    for axis in [along, along.side, theirs, theirs.side] {
                        let mine: Double = size / 2 * (abs(along.dot(axis)) + abs(along.side.dot(axis)))
                        let yours: Double = other.size / 2 * (abs(theirs.dot(axis)) + abs(theirs.side.dot(axis)))
                        if abs(away.dot(axis)) >= mine + yours + margin + 0.04 {
                            apart = true
                            break
                        }
                    }
                    if !apart { return true }
                }
            }
        }
        return false
    }

    private func taken(_ point: CityVector, reach: Double) -> Bool {
        let x = Int((point.x / 8).rounded(.down)), y = Int((point.y / 8).rounded(.down))
        for i in x - 1...x + 1 {
            for j in y - 1...y + 1 {
                for index in buckets[Self.bucket(i, j)] ?? [] {
                    let plot = plots[index]
                    let away = point - plot.centre
                    let most = plot.size / 2 + reach
                    if abs(away.x) > most * 1.5 || abs(away.y) > most * 1.5 { continue }
                    let along = CityVector.turned(Double(plot.turn) * Double.pi / 180)
                    if abs(away.dot(along)) <= most && abs(away.dot(along.side)) <= most { return true }
                }
            }
        }
        return false
    }

    private static func square(_ angle: Double) -> Int {
        var degrees = Int((angle * 180 / Double.pi).rounded()) % 90
        if degrees > 45 { degrees -= 90 }
        if degrees < -45 { degrees += 90 }
        return degrees
    }

    private mutating func fits(_ centre: CityVector, _ size: Double, _ angle: Double, margin: Double, woods: Bool) -> Bool {
        let middle = ground(centre)
        if middle != Self.empty && !(woods && (middle == Self.wood || middle == Self.hill)) { return false }
        let turn = Self.square(angle)
        let flat = Double(turn) * Double.pi / 180
        if clashes(centre, size, flat, margin: margin) { return false }
        let along = CityVector.turned(flat), across = along.side
        let half = size / 2
        let reach = half * (abs(along.x) + abs(along.y))
        let step = 1.0 / Double(Self.fine)
        var i = Int(((centre.x - reach) / step).rounded(.down))
        while Double(i) * step < centre.x + reach {
            var j = Int(((centre.y - reach) / step).rounded(.down))
            while Double(j) * step < centre.y + reach {
                let dx: Double = (Double(i) + 0.5) * step - centre.x
                let dy: Double = (Double(j) + 0.5) * step - centre.y
                if abs(dx * along.x + dy * along.y) <= half && abs(dx * across.x + dy * across.y) <= half {
                    let found = ground(i, j)
                    if found != Self.empty && !(woods && (found == Self.wood || found == Self.hill)) { return false }
                }
                j += 1
            }
            i += 1
        }
        return true
    }

    private mutating func claim(_ id: String, _ centre: CityVector, _ size: Double, _ angle: Double) {
        buckets[Self.bucket(Int((centre.x / 8).rounded(.down)), Int((centre.y / 8).rounded(.down))), default: []].append(plots.count)
        plots.append(Plot(id: id, centre: centre, size: size, turn: Self.square(angle)))
    }

    private mutating func place(_ index: Int, id: String, side: Int) -> Bool {
        let area = hoods[index].site.area
        let margin: Double, setback: Double, loose: Double
        switch area {
        case .centre, .oldTown: margin = 0; setback = 0; loose = 0.2
        case .riverside: margin = 0.15; setback = 0.1; loose = 0.7
        case .suburbs: margin = 0.4; setback = 0.2; loose = 0.9
        case .harbour: margin = 0.6; setback = 0.3; loose = 1.2
        case .countryside: margin = 1.2; setback = 0.4; loose = 2.6
        }
        let size = Double(side)
        let cursor = hoods[index].cursor[side] ?? 0
        var walked = 0
        let limit = hoods[index].site.radius * max(hoods[index].site.stretch, 1) + 2
        for number in hoods[index].streets {
            let street = streets[number]
            if street.level == 1 { continue }
            let half = Self.half(street.level) + 0.08
            for (from, to) in zip(street.points, street.points.dropFirst()) {
                let run = to - from
                let length = run.length
                if length < 0.01 { continue }
                let steps = max(1, Int(length * 2.5))
                if walked + steps * 2 <= cursor { walked += steps * 2; continue }
                let normal = run.unit.side
                for step in 0..<steps {
                    let on = from + run * ((Double(step) + 0.5) / Double(steps))
                    for flip in [1.0, -1.0] {
                        defer { walked += 1 }
                        if walked < cursor || (on - hoods[index].site.at).length > limit { continue }
                        let noise = CityHash.mix(CityHash.mix(seed, index * 512 + number), walked)
                        let back = setback + Double(noise % 97) / 97 * loose
                        let centre = on + normal * (flip * (size / 2 + half + back))
                        let angle = run.angle + (area == .countryside ? Double(noise % 41 - 20) / 80 : 0)
                        if fits(centre, size, angle, margin: margin, woods: area == .countryside || area == .suburbs) {
                            claim(id, centre, size, angle)
                            streets[number].used += 1
                            hoods[index].used += 1
                            hoods[index].cursor[side] = walked
                            return true
                        }
                    }
                }
            }
        }
        hoods[index].cursor[side] = walked
        return false
    }

    mutating func settle(id: String, area: CityArea, block: Int, side: Int) {
        let together = area == .countryside ? 3 : area == .suburbs || area == .riverside ? 3 : area == .harbour ? 2 : 1
        var full: Set<Int> = []
        while true {
            let open = hoods.indices.filter { hoods[$0].site.area == area && hoods[$0].used < room(area) && !full.contains($0) && (hoods[$0].cursor[side] ?? 0) >= 0 }
            if open.count >= together {
                for step in 0..<open.count {
                    let index = open[(block + step) % open.count]
                    if place(index, id: id, side: side) { return }
                    hoods[index].cursor[side] = -1
                    full.insert(index)
                }
                continue
            }
            if openHood(area) { continue }
            for index in open where place(index, id: id, side: side) { return }
            break
        }
        let neighbours: [CityArea] = [area, .suburbs, .riverside, .countryside, .harbour, .centre, .oldTown]
        for found in neighbours {
            for index in hoods.indices where hoods[index].site.area == found && (hoods[index].cursor[side] ?? 0) >= 0 {
                if place(index, id: id, side: side) { return }
                hoods[index].cursor[side] = -1
            }
        }
        var far = 24.0
        var angle = Double(plots.count) * 2.4
        while far < span - 6 {
            let centre = scheme.heart + CityVector.turned(angle) * far
            if fits(centre, Double(side), 0, margin: 0, woods: true) {
                claim(id, centre, Double(side), 0)
                return
            }
            angle += 0.7
            far += 0.15
        }
    }
}
