import Foundation

public enum CityPlanType: String, Sendable, CaseIterable {
    case bay, ringRadial, river, grid, valley, villages, lake, canal, islands
}

enum CityStreetStyle {
    case crooked, star, blocks, grid, loops, contour, estate, works, farm
}

struct CitySite {
    var area: CityArea
    var at: CityVector
    var radius: Double
    var angle: Double
    var stretch: Double
    var style: CityStreetStyle
    var firm = false
}

struct CityScheme {
    var land = CityLand()
    var trunks: [(line: [CityVector], level: Int)] = []
    var sites: [CityArea: [CitySite]] = [:]
    var rail: [CityVector] = []
    var squares: [CityBlob] = []
    var parks: [CityBlob] = []
    var heart = CityVector.zero
    var arms: [Double] = []
    var gap: (toward: Double, width: Double) = (0, 0)
    var square: Double?

    func squared(_ angle: Double) -> Double {
        guard let square else { return angle }
        return square + ((angle - square) / (Double.pi / 2)).rounded() * (Double.pi / 2)
    }
}

struct CityPlanner {
    let type: CityPlanType
    let water: String
    let seed: Int
    let road: CityTuning.Road
    let geography: CityTuning.Geography
    private var draw: CityDraw
    private var scheme = CityScheme()

    init(type: CityPlanType, water: String, seed: Int, road: CityTuning.Road, geography: CityTuning.Geography) {
        self.type = type
        self.water = water
        self.seed = seed
        self.road = road
        self.geography = geography
        draw = CityDraw(seed, 11)
    }

    mutating func make(scale: Double) -> CityScheme {
        switch type {
        case .bay: bay()
        case .ringRadial: ringRadial()
        case .river: river()
        case .grid: grid()
        case .valley: valley()
        case .villages: villages()
        case .lake: lake()
        case .canal: canal()
        case .islands: islands()
        }
        farms()
        let heart = scheme.heart
        let reach: Double = type == .valley ? 16 : 27
        scheme.land.relief(seed: seed, hillShare: type == .valley ? 0 : geography.hills, forestShare: geography.forest, near: reach) { ($0 - heart).length > reach }
        scheme.gap = (draw.between(0, 6.28), draw.between(0.5, 1.4))
        warp(scale)
        if scale > 1.15 { neighbourhoods(scale) }
        return scheme
    }

    private mutating func warp(_ scale: Double) {
        let strength = type == .grid ? draw.between(1.0, 1.12) : draw.between(1.08, 1.4)
        let skew = draw.between(0, 3.14)
        let bend = CityWarp(axis: CityVector.turned(scheme.square ?? skew), stretch: strength, scale: scale)
        for index in scheme.land.rivers.indices { scheme.land.rivers[index].width /= scale.squareRoot() }
        scheme.land.warp = bend
        scheme.trunks = scheme.trunks.map { (Self.fill($0.line.map(bend.apply)), $0.level) }
        for (area, listed) in scheme.sites {
            scheme.sites[area] = listed.map { found in
                var moved = found
                moved.at = bend.apply(found.at)
                moved.angle = bend.turn(found.angle)
                moved.radius = found.radius * scale.squareRoot()
                return moved
            }
        }
        scheme.rail = scheme.rail.map(bend.apply)
        for index in scheme.squares.indices { scheme.squares[index].at = bend.apply(scheme.squares[index].at) }
        for index in scheme.parks.indices { scheme.parks[index].at = bend.apply(scheme.parks[index].at) }
        scheme.heart = bend.apply(scheme.heart)
        scheme.gap.toward = bend.turn(scheme.gap.toward)
    }

    private static func fill(_ line: [CityVector]) -> [CityVector] {
        guard var last = line.first else { return line }
        var found = [last]
        for point in line.dropFirst() {
            let steps = max(1, Int(((point - last).length / 2).rounded(.up)))
            for step in 1...steps { found.append(last + (point - last) * (Double(step) / Double(steps))) }
            last = point
        }
        return found
    }

    private mutating func neighbourhoods(_ scale: Double) {
        let extra = Int((scale * scale).rounded()) - 1
        guard extra > 0 else { return }
        for area in CityArea.allCases {
            let listed = scheme.sites[area] ?? []
            var found = listed
            for round in 1...extra {
                for base in listed {
                    var copy = base
                    let turn = draw.between(0, 6.28)
                    let near = area == .centre || area == .oldTown
                    copy.at = base.at + CityVector.turned(turn) * (base.radius * ((near ? 0.5 : 1.1) + (near ? 0.25 : 0.55) * Double((round - 1) % 4)) + draw.between(0, near ? 2 : 6))
                    copy.angle = base.angle + draw.between(-0.7, 0.7)
                    copy.radius = base.radius * draw.between(0.7, 1.15)
                    copy.firm = false
                    if area == .suburbs || area == .riverside {
                        copy.style = [.loops, .contour, .estate, .blocks, base.style][draw.count(0, 4)]
                    }
                    found.append(copy)
                }
            }
            scheme.sites[area] = found
        }
    }

    private mutating func site(_ area: CityArea, _ at: CityVector, _ radius: Double, angle: Double? = nil, stretch: Double? = nil, style: CityStreetStyle? = nil, firm: Bool = false) {
        let found = CitySite(area: area, at: at, radius: radius * draw.between(0.82, 1.2), angle: angle ?? draw.between(0, Double.pi),
                             stretch: stretch ?? draw.between(0.7, 1.45), style: style ?? usual(area), firm: firm)
        scheme.sites[area, default: []].append(found)
    }

    private func usual(_ area: CityArea) -> CityStreetStyle {
        let pattern = road.pattern(area)
        switch area {
        case .countryside: return .farm
        case .harbour: return .works
        default: break
        }
        switch pattern {
        case .grid: return .grid
        case .radial: return area == .oldTown ? .crooked : .blocks
        case .organic: return area == .oldTown || area == .centre ? .crooked : .loops
        case .contour: return .contour
        case .culdesac: return .loops
        case .blockperimeter: return .blocks
        case .superblock: return .estate
        case .bigblock: return .works
        }
    }

    private mutating func line(_ from: CityVector, _ to: CityVector, sway: Double) -> [CityVector] {
        let run = to - from
        let length = run.length
        let first = draw.between(0, 6), period = draw.between(7, 15)
        let count = max(2, Int(length / 2))
        return (0...count).map { number in
            let t = Double(number) / Double(count) * length
            let off = sway * (sin(t / period + first) - sin(first))
            return from + run.unit * t + run.unit.side * off
        }
    }

    private mutating func trunk(_ from: CityVector, _ to: CityVector, level: Int = 2, sway: Double? = nil) {
        let bend = sway ?? Double(road.curviness) / 24
        scheme.trunks.append((line(from, to, sway: bend), level))
    }

    private mutating func chain(_ points: [CityVector], level: Int = 2, sway: Double? = nil) {
        var all: [CityVector] = []
        let bend = sway ?? Double(road.curviness) / 40
        for (from, to) in zip(points, points.dropFirst()) { all += line(from, to, sway: bend) }
        scheme.trunks.append((all, level))
    }

    private mutating func spray(_ from: CityVector, _ angles: [Double], _ lengths: ClosedRange<Double>, sway: Double? = nil) {
        var start = from
        for angle in angles {
            let end = from + CityVector.turned(angle) * draw.between(lengths.lowerBound, lengths.upperBound)
            trunk(start, end, level: 2, sway: sway)
            start = from + (end - from) * draw.between(0.08, 0.34)
        }
    }

    private mutating func motorway(_ angle: Double, away: Double) {
        let out = CityVector.turned(angle)
        let bow = draw.between(0.08, 0.2) * draw.sign()
        let points = stride(from: -110.0, through: 110, by: 22).map { t in scheme.heart + out * (away + bow * t * t / 40) + out.side * t }
        chain(points, level: 1, sway: 1.2)
        for offset in [draw.between(-24, -8), draw.between(12, 30)] {
            let join = scheme.heart + out * (away + bow * offset * offset / 40) + out.side * offset
            let start = scheme.square == nil ? scheme.heart + (join - scheme.heart).unit * 6 : scheme.heart + out * 6 + out.side * offset
            trunk(start, join + out * 3, level: 2, sway: scheme.square == nil ? nil : 0)
        }
    }

    private mutating func rails(_ angle: Double, away: Double) {
        let out = CityVector.turned(angle)
        let bow = draw.between(-0.25, 0.25)
        let side = out.side
        var points: [CityVector] = []
        var t = -105.0
        while t <= 105 {
            let off: Double = away + bow * abs(t) * 0.5 + 2 * sin(t / 23)
            points.append(scheme.heart + out * off + side * t)
            t += 4
        }
        scheme.rail = points
    }

    private mutating func works(_ anchor: CityVector, along: CityVector, count: Int, spread: Double) {
        for number in 0..<count {
            let jitter = CityVector(x: draw.between(-6, 6), y: draw.between(-6, 6))
            let step = Double((number + 1) / 2) * spread * (number % 2 == 0 ? 1 : -1)
            site(.harbour, anchor + along * step + jitter, draw.between(7, 12), angle: along.angle + draw.between(-0.2, 0.2), stretch: draw.between(1.1, 1.8))
        }
    }

    private mutating func hamlets(_ angles: [Double], from: Double, area: CityArea, count: Int) {
        for number in 0..<count {
            let angle = angles[(number * 2 + number / angles.count) % angles.count]
            let out = from + Double(number / max(1, angles.count / 2)) * draw.between(7, 13) + draw.between(-4, 6)
            let turn = CityVector.turned(angle)
            site(area, scheme.heart + turn * out + turn.side * draw.between(-6, 6), area == .countryside ? 11 : draw.between(6, 9.5), angle: angle + draw.between(-0.4, 0.4))
        }
    }

    private mutating func farms() {
        let angles = scheme.arms.isEmpty ? [0, 1.7, 3.3, 4.9] : scheme.arms
        for number in 0..<26 {
            let angle = angles[(number * 3 + 1) % angles.count] + draw.between(-0.55, 0.55)
            let out = 46 + Double(number) * 1.6 + draw.between(-9, 12)
            site(.countryside, scheme.heart + CityVector.turned(angle) * out, draw.between(9, 14), angle: angle + draw.between(-0.5, 0.5), stretch: draw.between(0.8, 1.7))
        }
    }

    private func dry(_ point: CityVector) -> CityVector {
        var at = point
        var tries = 0
        while scheme.land.wet(at, margin: 4) && tries < 30 {
            at = at + (scheme.land.seaward.map { $0 * -3 } ?? CityVector.turned(Double(tries)) * 3)
            tries += 1
        }
        return at
    }

    private mutating func scatter(_ area: CityArea, around: CityVector, near: Double, far: Double, count: Int, radius: Double, from: Double? = nil) {
        var angle = from ?? draw.between(0, 6.28)
        for number in 0..<count {
            angle += 2.399 + draw.between(-0.5, 0.5)
            let out = near + (far - near) * Double(number) / Double(max(1, count - 1)) + draw.between(-3, 4)
            site(area, around + CityVector.turned(angle) * out, radius)
        }
    }

    private mutating func bay() {
        let toward = draw.between(0, 6.28)
        scheme.land.sea(toward: toward, at: draw.between(20, 27), draw: &draw)
        let out = CityVector.turned(toward)
        let head = draw.between(-4, 4)
        scheme.land.coves = [(head, draw.between(19, 25), draw.between(8, 11)), (head + draw.sign() * draw.between(30, 44), draw.between(8, 15), draw.between(4, 7))]
        for _ in 0..<draw.count(2, 4) {
            let at = out * (scheme.land.coast + draw.between(9, 22)) + out.side * draw.between(-45, 45)
            scheme.land.islands.append(CityBlob(at: at, radius: draw.between(2, 5), phase: draw.between(0, 6), stretch: draw.between(0.6, 1.6), tilt: draw.between(0, 3)))
        }
        let heart = out * (scheme.land.shoreline(head) - 9) + out.side * head
        scheme.heart = heart
        let count = draw.count(3, 4)
        let inland = (-out).angle
        var arms: [Double] = []
        for number in 0..<count {
            arms.append(inland + (Double(number) - Double(count - 1) / 2) * draw.between(0.62, 0.8) + draw.between(-0.12, 0.12))
        }
        arms += [out.side.angle - draw.between(0, 0.25), (out.side * -1).angle + draw.between(0, 0.25)]
        scheme.arms = arms
        spray(heart, arms, 62...100)
        for number in 0..<count - 1 {
            let middle = (arms[number] + arms[number + 1]) / 2
            let height = draw.between(27, 34)
            scheme.land.hills.append(CityBlob(at: heart + CityVector.turned(middle) * height, radius: draw.between(6, 10), phase: draw.between(0, 6), stretch: 1.6, tilt: middle))
        }
        site(.oldTown, heart + out.side * -7 + out * 1, 7.5, angle: toward, style: .crooked, firm: true)
        site(.centre, heart - out * 6 + out.side * 5, 8, angle: toward + draw.between(-0.2, 0.2), firm: true)
        site(.oldTown, heart + out.side * 14, 6.5, angle: toward, style: .crooked)
        site(.centre, heart - out * 16 + out.side * -6, 7)
        for side in [-1.0, 1.0, -2.1, 2.2] {
            let t = head + side * draw.between(13, 17)
            site(.riverside, out * (scheme.land.shoreline(t) - 6) + out.side * t, 7, angle: out.side.angle, stretch: 1.7)
        }
        for number in 0..<12 {
            let angle = arms[number % count]
            site(.suburbs, heart + CityVector.turned(angle) * (20 + Double(number / count) * 14 + draw.between(-3, 5)), 8, angle: angle)
        }
        for number in 0..<6 {
            site(.riverside, heart + CityVector.turned(arms[number % arms.count] + 0.3) * (19 + Double(number) * 4), 6.5)
        }
        for side in [1.0, -1.0] {
            let t = head + side * draw.between(34, 40)
            site(.harbour, out * (scheme.land.shoreline(t) - 8) + out.side * t, 10, angle: out.side.angle, stretch: 1.8)
        }
        works(heart + CityVector.turned(arms[0]) * 52, along: CityVector.turned(arms[0]), count: 4, spread: 15)
        motorway(inland, away: draw.between(36, 46))
        rails((out.side).angle, away: draw.between(-8, -4))
        hamlets(arms, from: 40, area: .suburbs, count: 10)
    }

    private mutating func ringRadial() {
        if geography.shore == "river" || geography.shore == "sea" {
            let angle = draw.between(0, 3.14)
            let out = CityVector.turned(angle)
            let off = out.side * draw.between(5, 9) * draw.sign()
            scheme.land.rivers = [CityRiver.wandering(from: out * -115 + off, to: out * 115 + off, swing: draw.between(5, 8), width: draw.between(2.6, 3.6), draw: &draw)]
        }
        let count = draw.count(6, 8)
        let base = draw.between(0, 6.28)
        var arms: [Double] = []
        for number in 0..<count { arms.append(base + Double(number) * 6.283 / Double(count) + draw.between(-0.22, 0.22)) }
        scheme.arms = arms
        var ring: [CityVector] = arms.map { CityVector.turned($0) * draw.between(12.5, 17) }
        ring.append(ring[0])
        chain(ring, level: 2, sway: 0.5)
        for angle in arms { trunk(CityVector.turned(angle) * 3, CityVector.turned(angle + draw.between(-0.2, 0.2)) * draw.between(62, 96), level: 2) }
        if road.pattern(.centre) == .radial || geography.shore == "river" {
            var outer: [CityVector] = []
            for angle in arms.prefix(count - 2) { outer.append(CityVector.turned(angle) * draw.between(31, 38)) }
            chain(outer, level: 2, sway: 1)
        }
        scheme.squares.append(CityBlob(at: .zero, radius: 2.1, phase: draw.between(0, 6)))
        let starry = road.pattern(.oldTown) == .radial && road.roundabouts > 40
        site(.oldTown, CityVector.turned(base + 0.4) * 5, 8.5, style: .crooked, firm: true)
        site(.centre, CityVector.turned(base + 3.5) * 7, 8.5, style: starry ? .star : .blocks, firm: true)
        site(.centre, CityVector.turned(base + 2.1) * 10, 8, style: starry ? .star : .blocks)
        site(.oldTown, CityVector.turned(base + 5.1) * 10, 7, style: .crooked)
        for number in 0..<count {
            let angle = arms[number] + 3.14 / Double(count)
            site(number % 3 == 1 ? .centre : .riverside, CityVector.turned(angle) * draw.between(20, 27), 7.5, angle: angle, style: .blocks)
        }
        hamlets(arms.map { $0 + 3.14 / Double(count) }, from: 36, area: .suburbs, count: 18)
        for number in 0..<6 { site(.riverside, CityVector.turned(arms[number % count] - 0.25) * (30 + Double(number) * 4), 7) }
        let industry = draw.between(0, 6.28)
        rails(industry, away: draw.between(19, 23))
        works(CityVector.turned(industry) * 37, along: CityVector.turned(industry).side, count: 6, spread: 15)
        motorway(industry, away: draw.between(46, 56))
    }

    private mutating func river() {
        let angle = draw.between(0, 3.14)
        let along = CityVector.turned(angle), across = along.side * draw.sign()
        let main = CityRiver.wandering(from: along * -120, to: along * 120, swing: draw.between(8, 12), width: draw.between(4.2, 5.8), draw: &draw)
        scheme.land.rivers = [main]
        func bank(_ t: Double, _ off: Double) -> CityVector {
            let near = main.line.min { abs($0.dot(along) - t) < abs($1.dot(along) - t) } ?? along * t
            return near + across * off
        }
        scheme.heart = bank(0, 9)
        chain([-62, -40, -22, -6, 10, 26, 45, 66].map { bank($0, 5.5) }, level: 2)
        chain([-40, -20, 0, 18, 38].map { bank($0, -6.5) }, level: 2)
        for t in [draw.between(-24, -17), draw.between(-7, -1), draw.between(9, 16), draw.between(28, 36)] {
            trunk(bank(t, -12), bank(t + draw.between(-5, 5), 16), level: 2, sway: 0.4)
        }
        var arms: [Double] = []
        for number in 0..<5 {
            let toward = across.angle + (Double(number) - 2) * draw.between(0.55, 0.8)
            arms.append(toward)
            trunk(bank(Double(number - 2) * 9, 14), scheme.heart + CityVector.turned(toward) * draw.between(55, 90), level: 2)
        }
        for number in 0..<3 {
            let toward = (across * -1).angle + (Double(number) - 1) * draw.between(0.7, 1)
            arms.append(toward)
            trunk(bank(Double(number - 1) * 14, -12), bank(0, 0) + CityVector.turned(toward) * draw.between(45, 75), level: 2)
        }
        scheme.arms = arms
        site(.oldTown, bank(6, 10), 9, angle: angle, style: .crooked, firm: true)
        site(.centre, bank(-9, 11), 9, angle: angle, firm: true)
        site(.centre, bank(3, 23), 8)
        site(.oldTown, bank(19, 11), 7, style: .crooked)
        site(.centre, bank(-22, 16), 7.5)
        for t in [-6.0, 15, -28, 33, -46, 52] { site(.riverside, bank(t, t == 15 || t == -46 ? 12 : -11), 8, angle: angle, stretch: 1.6) }
        for number in 0..<20 {
            let big = number % 3 != 2
            let toward = (big ? across : across * -1).angle + draw.between(-1.45, 1.45)
            let out = 22 + Double(number) * 2.1 + draw.between(-3, 6)
            site(number % 5 == 4 ? .riverside : .suburbs, scheme.heart + CityVector.turned(toward) * out, draw.between(6.5, 9.5), angle: toward)
        }
        for _ in 0..<3 { scheme.parks.append(CityBlob(at: scheme.heart + CityVector.turned(across.angle + draw.between(-1.3, 1.3)) * draw.between(13, 30), radius: draw.between(3, 5.5), phase: draw.between(0, 6), stretch: draw.between(0.7, 1.6), tilt: draw.between(0, 3))) }
        for t in [58.0, 44, -55, -70] { site(.harbour, bank(t, t == 44 ? -10 : 10), 9.5, angle: angle, stretch: 1.8) }
        rails(across.angle, away: draw.between(21, 27))
        works(scheme.heart + across * 34 + along * 30, along: along, count: 3, spread: 14)
        motorway(across.angle, away: draw.between(48, 60))
    }

    private mutating func grid() {
        let tilt = draw.between(-0.55, 0.55)
        scheme.square = tilt
        let coast = water == "coast" || water.isEmpty && geography.shore == "sea"
        let east = tilt + Double(draw.count(0, 3)) * 1.5708
        if coast {
            scheme.land.sea(toward: east, at: draw.between(19, 26), draw: &draw)
            scheme.land.ripple = (draw.between(1.5, 3), draw.between(16, 26), draw.between(0.5, 1.2), draw.between(5, 8))
            scheme.land.coves = [(draw.between(-35, 35), draw.between(7, 15), draw.between(5, 9))]
        } else if water != "dry" {
            let along = CityVector.turned(east)
            let off = along.side * draw.between(13, 20) * draw.sign()
            scheme.land.rivers = [CityRiver.wandering(from: along * -120 + off, to: along * 120 + off, swing: draw.between(3, 7), width: draw.between(3, 4.5), draw: &draw)]
        }
        let a = CityVector.turned(tilt), b = a.side
        for offset in [-44.0, -20, 0, 22, 47] {
            trunk(a * -90 + b * (offset + draw.between(-3, 3)), a * 90 + b * (offset + draw.between(-3, 3)), level: 2, sway: 0)
        }
        for offset in [-49.0, -23, 4, 27, 52] {
            trunk(b * -90 + a * (offset + draw.between(-3, 3)), b * 90 + a * (offset + draw.between(-3, 3)), level: 2, sway: 0)
        }
        let cut = draw.between(0.6, 0.95) * draw.sign()
        trunk(CityVector.turned(tilt + cut) * -80, CityVector.turned(tilt + cut) * 80, level: 2, sway: 1.5)
        scheme.arms = [tilt, tilt + 1.57, tilt + 3.14, tilt + 4.71]
        let green = a * draw.between(-13, 13) + b * draw.between(10, 17) * draw.sign()
        scheme.parks.append(CityBlob(at: green, radius: draw.between(5.5, 8.5), phase: 0.4, stretch: draw.between(1.4, 2.1), tilt: tilt))
        site(.oldTown, CityVector.turned(tilt + 0.6) * 7, 8, angle: tilt, stretch: 1.1, style: .grid, firm: true)
        site(.centre, CityVector.turned(tilt + 0.6) * -6, 8.5, angle: tilt, stretch: 1.1, style: .grid, firm: true)
        site(.centre, a * 8 + b * -10, 8, angle: tilt, style: .grid)
        site(.oldTown, a * -16 + b * 7, 6.5, angle: tilt, style: .grid)
        site(.centre, a * -12 + b * -12, 7, angle: tilt, style: .grid)
        for number in 0..<10 {
            let at = CityVector.turned(draw.between(0, 6.28)) * (17 + Double(number) * 3.5)
            site(.riverside, at, 8, angle: tilt, style: .grid)
        }
        hamlets([tilt, tilt + 1.57, tilt + 3.14, tilt + 4.71, tilt + 0.8], from: 31, area: .suburbs, count: 16)
        let away = draw.between(29, 38) * draw.sign()
        motorway(tilt + 1.5708, away: away)
        rails(tilt + 1.5708, away: away * 0.75)
        works(b * (away + 9 * (away < 0 ? -1 : 1)), along: a, count: 6, spread: 17)
        if coast { works(CityVector.turned(east) * (scheme.land.coast - 8), along: CityVector.turned(east).side, count: 3, spread: 26) }
    }

    private mutating func valley() {
        let angle = draw.between(0, 6.28)
        let along = CityVector.turned(angle), across = along.side
        let first = draw.between(0, 6), period = draw.between(20, 30), swing = draw.between(6, 11)
        func floor(_ t: Double, _ off: Double) -> CityVector { along * t + across * (swing * (sin(t / period + first) - sin(first)) + off) }
        if geography.shore == "sea" {
            scheme.land.sea(toward: angle, at: draw.between(42, 52), draw: &draw)
            scheme.land.coves = [(0, draw.between(14, 20), draw.between(6, 9))]
        }
        scheme.land.rivers = [CityRiver(line: stride(from: -120.0, through: 120, by: 2.5).map { floor($0, 4.5 + 1.5 * sin($0 / 7)) }, width: draw.between(2.2, 3))]
        chain(stride(from: -100.0, through: 100, by: 10).map { floor($0, -3) }, level: 2)
        chain(stride(from: -52.0, through: 52, by: 10).map { floor($0, 12.5) }, level: 2)
        for t in [draw.between(-30, -18), draw.between(-6, 6), draw.between(20, 34)] { trunk(floor(t, -6), floor(t + draw.between(-3, 3), 14), level: 2, sway: 0.3) }
        for side in [-1.0, 1.0] {
            var t = -62.0
            while t < 64 {
                let off = side < 0 ? draw.between(-30, -22) : draw.between(30, 39)
                scheme.land.hills.append(CityBlob(at: floor(t, off), radius: draw.between(7, 12), phase: draw.between(0, 6), stretch: draw.between(1.2, 1.9), tilt: angle))
                t += draw.between(14, 24)
            }
        }
        scheme.arms = [angle, angle + 3.14, angle + 0.12, angle + 3.02]
        scheme.heart = floor(0, 0)
        site(.oldTown, floor(-7, -10), 8, angle: angle, stretch: 1.4, style: .crooked, firm: true)
        site(.centre, floor(8, -9), 8, angle: angle, stretch: 1.5, firm: true)
        site(.centre, floor(-3, 19), 7, angle: angle, stretch: 1.5)
        site(.oldTown, floor(-22, -10), 6.5, angle: angle, style: .crooked)
        site(.centre, floor(24, -9), 7, angle: angle, stretch: 1.5)
        for t in [20.0, -36, 38, -52, 55] { site(.riverside, floor(t, t > 30 ? -11 : 17), 7.5, angle: angle, stretch: 1.6) }
        for number in 0..<18 {
            let t = (26 + Double(number / 2) * 8.5) * (number % 2 == 0 ? 1 : -1) + draw.between(-4, 4)
            site(number % 5 == 3 ? .riverside : .suburbs, floor(t, number % 3 == 0 ? 16 : -12), 7, angle: angle + draw.between(-0.2, 0.2), stretch: draw.between(1.2, 1.7), style: .contour)
        }
        for t in [-68.0, 62, -84, 78] { site(.harbour, floor(t, -10), 9.5, angle: angle, stretch: 1.9) }
        rails(across.angle, away: draw.between(14, 17))
        motorway(across.angle, away: -draw.between(19, 22))
    }

    private mutating func villages() {
        if geography.shore != "none" {
            let along = CityVector.turned(draw.between(0, 3.14))
            let off = along.side * draw.between(13, 20) * draw.sign()
            scheme.land.rivers = [CityRiver.wandering(from: along * -115 + off, to: along * 115 + off, swing: draw.between(6, 11), width: draw.between(1.8, 2.8), draw: &draw)]
        }
        let count = draw.count(6, 8)
        var centres: [CityVector] = [.zero]
        var angle = draw.between(0, 6.28)
        for number in 1..<count {
            angle += 2.399 + draw.between(-0.4, 0.4)
            centres.append(dry(CityVector.turned(angle) * (18 + Double(number) * 4.5 + draw.between(-3, 4))))
        }
        scheme.arms = centres.dropFirst().map(\.angle)
        for (number, centre) in centres.enumerated() where number > 0 {
            let nearest = centres.prefix(number).min { ($0 - centre).length < ($1 - centre).length } ?? .zero
            trunk(nearest, centre, level: 2)
        }
        trunk(centres[1], centres[2], level: 2)
        trunk(centres[count - 2], centres[count - 2] * 2.4, level: 2)
        trunk(.zero, centres[count - 1] * -1.8, level: 2)
        for centre in centres.prefix(5) { scheme.squares.append(CityBlob(at: centre, radius: draw.between(1.1, 1.9), phase: draw.between(0, 6), stretch: draw.between(0.7, 1.5), tilt: draw.between(0, 3))) }
        site(.oldTown, CityVector(x: -5, y: 2), 8, style: .crooked, firm: true)
        site(.centre, CityVector(x: 6, y: -3), 8, style: .crooked, firm: true)
        site(.centre, CityVector(x: 1, y: 10), 7)
        site(.oldTown, centres[1], 7, style: .crooked)
        site(.centre, centres[2] + CityVector(x: 7, y: 4), 7)
        for number in 2..<count { site(.oldTown, centres[number], 6, style: .crooked) }
        for number in 1..<count { site(number % 2 == 0 ? .riverside : .suburbs, centres[number] + CityVector.turned(draw.between(0, 6.28)) * 10, 7.5) }
        for number in 0..<18 {
            let centre = centres[(number * 3 + 1) % count]
            site(number % 4 == 0 ? .riverside : .suburbs, centre + CityVector.turned(draw.between(0, 6.28)) * (11 + Double(number / count) * 8), draw.between(6, 8))
        }
        let industry = draw.between(0, 6.28)
        rails(industry + 1.2, away: draw.between(9, 13))
        motorway(industry, away: draw.between(42, 52))
        works(CityVector.turned(industry) * 35, along: CityVector.turned(industry).side, count: 6, spread: 16)
    }

    private mutating func lake() {
        let toward = draw.between(0, 6.28)
        let out = CityVector.turned(toward)
        let water = CityBlob(at: out * draw.between(36, 42), radius: draw.between(25, 31), phase: draw.between(0, 6), stretch: draw.between(1.1, 1.5), tilt: toward + 1.57)
        scheme.land.lakes = [water]
        scheme.land.rivers = [CityRiver.wandering(from: out * 16 + out.side * 3, to: out * -110 + out.side * draw.between(-40, 40), swing: draw.between(3, 6), width: draw.between(2, 2.8), draw: &draw)]
        func shore(_ turn: Double, _ off: Double) -> CityVector {
            let angle = (out * -1).angle + turn
            return water.at + CityVector.turned(angle) * (water.edge(angle) + off)
        }
        scheme.heart = shore(0.12, 9)
        chain([-1.9, -1.4, -0.9, -0.45, 0, 0.45, 0.9, 1.4, 1.9].map { shore($0, 4) }, level: 2)
        chain([-1.3, -0.8, -0.3, 0.2, 0.7, 1.2].map { shore($0, 17) }, level: 2)
        var arms: [Double] = []
        for turn in [-1.2, -0.45, 0.35, 1.1] {
            let from = shore(turn, 4)
            let to = from + (from - water.at).unit * draw.between(50, 75)
            trunk(from, to, level: 2)
            arms.append((to - scheme.heart).angle)
        }
        scheme.arms = arms
        site(.oldTown, shore(0.24, 9), 8, angle: toward + 1.57, style: .crooked, firm: true)
        site(.centre, shore(-0.16, 10), 8, angle: toward + 1.57, firm: true)
        site(.oldTown, shore(0.62, 10), 6.5, style: .crooked)
        site(.centre, shore(-0.05, 23), 7)
        site(.centre, shore(-0.55, 11), 7)
        for turn in [1.0, -0.95, 1.45, -1.4, 1.85, -1.85] { site(.riverside, shore(turn, 9), 7, angle: (shore(turn, 0) - water.at).side.angle, stretch: 1.6) }
        for number in 0..<20 {
            let turn = draw.between(-1.7, 1.7)
            site(number % 5 == 2 ? .riverside : .suburbs, shore(turn, 19 + Double(number) * 1.9), draw.between(6, 8.5), angle: (shore(turn, 0) - water.at).side.angle, style: geography.hills > 35 ? .contour : .loops)
        }
        let industry = (out * -1).angle + draw.sign() * draw.between(0.7, 1.2)
        rails((out * -1).angle, away: draw.between(12, 15))
        motorway((out * -1).angle, away: draw.between(34, 42))
        works(scheme.heart + CityVector.turned(industry) * 42, along: CityVector.turned(industry).side, count: 5, spread: 16)
    }

    private mutating func canal() {
        let toward = draw.between(0, 6.28)
        let out = CityVector.turned(toward)
        scheme.land.sea(toward: toward, at: draw.between(16, 21), draw: &draw)
        scheme.land.ripple = (1.2, 17, 0.6, 6)
        let heart = out * (scheme.land.coast - 3)
        scheme.heart = out * (scheme.land.coast - 12)
        let inland = (out * -1).angle
        var radius = draw.between(9, 11)
        for _ in 0..<draw.count(3, 4) {
            let line = (0...40).map { step -> CityVector in
                let angle = inland - 1.65 + Double(step) / 40 * 3.3
                return heart + CityVector.turned(angle) * (radius + 0.7 * sin(angle * 4))
            }
            scheme.land.rivers.append(CityRiver(line: line, width: draw.between(0.9, 1.4), canal: true))
            chain([0, 5, 10, 15, 20, 25, 30, 35, 40].map { line[$0] + (line[$0] - heart).unit * 2.2 }, level: 2, sway: 0)
            radius += draw.between(7.5, 10)
        }
        let angle = inland + draw.between(-0.6, 0.6)
        let course = CityRiver.wandering(from: heart + out * 2, to: heart + CityVector.turned(angle) * 110, swing: draw.between(4, 8), width: draw.between(2.6, 3.4), draw: &draw)
        scheme.land.rivers.insert(course, at: 0)
        var arms: [Double] = []
        for number in 0..<5 {
            let turn = inland + (Double(number) - 2) * 0.62 + draw.between(-0.12, 0.12)
            arms.append(turn)
        }
        spray(heart + CityVector.turned(inland) * 4, arms, 52...92, sway: 0.8)
        scheme.arms = arms
        site(.oldTown, heart + CityVector.turned(inland - 0.6) * 7, 8, angle: inland, style: .crooked, firm: true)
        site(.centre, heart + CityVector.turned(inland + 0.5) * 9, 8, angle: inland, style: .blocks, firm: true)
        site(.oldTown, heart + CityVector.turned(inland + 1.25) * 13, 7, style: .crooked)
        site(.centre, heart + CityVector.turned(inland - 0.1) * 19, 7.5, style: .blocks)
        site(.centre, heart + CityVector.turned(inland - 1.2) * 16, 7)
        for number in 0..<7 { site(.riverside, heart + CityVector.turned(inland + draw.between(-1.45, 1.45)) * (22 + Double(number) * 3), 7.5, style: .blocks) }
        hamlets(arms, from: 34, area: .suburbs, count: 18)
        for side in [1.0, -1.0, 1.9] {
            let t = side * draw.between(24, 32)
            site(.harbour, out * (scheme.land.shoreline(t) - 9) + out.side * t, 10.5, angle: out.side.angle, stretch: 1.8)
        }
        works(heart + CityVector.turned(inland + 1.1) * 52, along: CityVector.turned(inland + 1.1), count: 3, spread: 15)
        rails(inland, away: draw.between(2, 5))
        motorway(inland, away: draw.between(44, 54))
    }

    private mutating func islands() {
        let toward = draw.between(0, 6.28)
        let out = CityVector.turned(toward)
        scheme.land.sea(toward: toward, at: draw.between(-9, -4), draw: &draw)
        scheme.land.coves = [(draw.between(-18, 18), draw.between(8, 14), draw.between(5, 8))]
        var isles: [CityBlob] = [CityBlob(at: out * 6, radius: draw.between(8, 10), phase: draw.between(0, 6), stretch: draw.between(1.1, 1.5), tilt: toward + draw.between(1, 2))]
        for number in 0..<draw.count(4, 6) {
            let side = Double(number / 2 + 1) * (number % 2 == 0 ? 1 : -1)
            isles.append(CityBlob(at: out * draw.between(3, 21) + out.side * (side * draw.between(12, 17)), radius: draw.between(5, 9), phase: draw.between(0, 6), stretch: draw.between(0.7, 1.6), tilt: draw.between(0, 3)))
        }
        scheme.land.islands = isles
        scheme.heart = out * -6
        let inland = (out * -1).angle
        for isle in isles.prefix(4) { trunk(out * -18 + out.side * ((isle.at.dot(out.side)) * 0.6), isle.at, level: 2, sway: 0.6) }
        for (first, second) in zip(isles.dropFirst(), isles.dropFirst(3)) { trunk(first.at, second.at, level: 2, sway: 0.6) }
        var arms: [Double] = []
        for number in 0..<4 {
            let turn = inland + (Double(number) - 1.5) * 0.75 + draw.between(-0.15, 0.15)
            arms.append(turn)
        }
        spray(out * -14, arms, 58...92)
        scheme.arms = arms
        chain([-55, -32, -14, 4, 22, 46].map { out * (scheme.land.shoreline($0) - 12) + out.side * $0 }, level: 2)
        site(.oldTown, isles[0].at, 8.5, angle: isles[0].tilt, style: .crooked, firm: true)
        site(.centre, out * -20 + out.side * -3, 8.5, angle: out.side.angle, firm: true)
        site(.centre, out * -23 + out.side * 11, 7.5)
        for (number, isle) in isles.dropFirst().enumerated() { site(number % 3 == 0 ? .oldTown : number % 3 == 1 ? .centre : .riverside, isle.at, isle.radius * 0.95) }
        for t in [-24.0, 26, -40, 42] { site(.riverside, out * (scheme.land.shoreline(t) - 7) + out.side * t, 7.5, angle: out.side.angle, stretch: 1.5) }
        hamlets(arms, from: 34, area: .suburbs, count: 18)
        let industry = inland + draw.sign() * draw.between(1, 1.25)
        works(CityVector.turned(industry) * 46, along: CityVector.turned(industry).side, count: 6, spread: 15)
        rails(inland, away: draw.between(27, 31))
        motorway(inland, away: draw.between(46, 56))
    }
}

private extension CityVector {
    static prefix func - (a: CityVector) -> CityVector { a * -1 }
}
