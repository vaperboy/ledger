import Foundation

struct WarpMap {
    var x: [Float]
    var drop: Float
}

struct Tuck {
    var x: [Float]
    var y: [Float]
    var band: [Float]
    var core: [Float]
}

extension CharacterComposer {
    static let tuckCentreY: Double = 520
    static let tuckKeep: Double = 36
    static let tuckBlend: Double = 8
    static let tuckFeather: Double = 26
    static let tuckRise: Double = 14
    static let tuckBump: Double = 64
    static let underSide: Double = 95
    static let underFace: Double = 112
    static let underInset: Double = 3
    static let underCover: Double = 9
    static let helmetInside: Double = 112
    static let helmetNeck: Double = 40
    static let helmetReach: Double = 260
    static let hatTuck: Double = 5
    static let hairMargin: Double = 80

    var centre: Double { at(CharacterRules.headCentre) }
    var centreColumn: Int { col(CharacterRules.headCentre) }

    func movedBrim(_ hat: String, _ m: Affine) -> [Float] {
        let points = Placement.brimPoints(manifest, hat: hat, m)
        return (0..<width).map { Float(at(Placement.line(points, at: canvas(Double($0))))) }
    }

    func hatSpan(_ hat: String, _ m: Affine) -> (Double, Double) {
        let xs = Placement.brimPoints(manifest, hat: hat, m).map { $0.x }
        let inset = Placement.rule(manifest, hat: hat).inset
        return (at((xs.min() ?? 0) + inset), at((xs.max() ?? 0) - inset))
    }

    func squeeze(_ layer: Picture, front: [Float], brim: [Float], rule: HatRule) -> Picture {
        let half = CharacterRules.headWidth / 2
        let leftRow = max(0, min(height - 1, Int(brim[col(CharacterRules.headCentre - half - 20)]) + Int(px(6))))
        let rightRow = max(0, min(height - 1, Int(brim[col(CharacterRules.headCentre + half + 20)]) + Int(px(6))))
        let cx = centreColumn
        var left: Int?
        for x in 0..<cx where front[leftRow * width + x] > 0.5 { left = x; break }
        var right: Int?
        for x in stride(from: width - 1, through: cx, by: -1) where front[rightRow * width + x] > 0.5 { right = x - cx; break }
        let room = Float(px(half + rule.pressRoom))
        let least = Float(rule.pressLeast)
        let kLeft = left.map { min(max(room / max(Float(cx - $0), 1), least), 1) } ?? 1
        let kRight = right.map { min(max(room / max(Float($0), 1), least), 1) } ?? 1
        let edge = Float(px(CharacterRules.headWidth * 0.42))
        let reachPress = Float(px(rule.pressReach))
        let floor = Float(px(4))
        let c = Float(centre)
        let startLeft = c - Float(left ?? 0) - edge
        let startRight = Float(right ?? 0) - edge
        let region = layer.box.grown(Int(px(Self.hairMargin)), width, height)
        return Filters.resample(layer, width: width, height: height, region: region, cubic: true) { x, y in
            let xx = Float(x) - c
            let isLeft = x < cx
            let k0 = isLeft ? kLeft : kRight
            let ease = smooth((Float(y) - brim[x]) / reachPress)
            let k = 1 - (1 - k0) * (1 - ease)
            let beyond = max(abs(xx) - edge, 0)
            if beyond <= 0 { return (Float(x), Float(y)) }
            let start = isLeft ? startLeft : startRight
            let narrowed = max((edge + start) * k - edge, floor)
            let sign: Float = xx < 0 ? -1 : 1
            return (Float(x) + sign * beyond * (max(start, floor) / narrowed - 1), Float(y))
        }
    }

    func hairCeiling(line: [Float], span: (Double, Double), hair: [Float], fall: Double, wide: Double?) -> [Float] {
        var first: Int?
        var last = 0
        let rows = row(Self.tuckCentreY - 90)..<row(Self.tuckCentreY + 90)
        for x in 0..<width where rows.contains(where: { hair[$0 * width + x] > 0.5 }) {
            if first == nil { first = x }
            last = x
        }
        guard let beside = first else { return line }
        var out = line
        for x in 0..<width {
            for (past, room) in [(span.0 - Double(x), span.0 - Double(beside)), (Double(x) - span.1, Double(last) - span.1)] where past > 0 {
                let reach = wide.map { px($0) } ?? max(room + px(6), px(36))
                let t = min(max(past / reach, 0), 1)
                out[x] += Float(px(fall) * (1 - (1 - t * t).squareRoot()))
            }
        }
        return out
    }

    func tuckMaps(hair: [Float], ceiling: [Float], span: (Double, Double)) -> Tuck {
        let steps = 361
        let reach = Int(px(620))
        let cx = Float(centre), cy = Float(at(Self.tuckCentreY))
        let binary = hair.map { $0 > 0.5 ? Float(1) : 0 }
        var old = [Float](repeating: 0, count: steps)
        var new = [Float](repeating: 0, count: steps)
        binary.withUnsafeBufferPointer { b in
            for k in 0..<steps {
                let angle = (-180 + 0.5 * Float(k)) * Float.pi / 180
                let co = cos(angle), si = sin(angle)
                var lastSolid = 0
                var firstOut: Int?
                for r in 0..<reach {
                    let ax = cx + Float(r) * co, ay = cy + Float(r) * si
                    if Filters.sample(b, width, height, ax, ay) > 0.5 { lastSolid = r }
                    if firstOut == nil {
                        let column = max(0, min(Float(width - 1), ax))
                        let i = Int(column)
                        let f = column - Float(i)
                        let line = ceiling[i] * (1 - f) + ceiling[min(width - 1, i + 1)] * f
                        if !(ay >= line) { firstOut = r }
                    }
                }
                old[k] = Float(lastSolid)
                new[k] = firstOut.map { Float($0) } ?? old[k]
            }
        }
        old = Filters.blurLine(old, sigma: 7)
        var move = [Float](repeating: 0, count: steps)
        for k in 0..<steps { move[k] = max(old[k] - new[k], 0) }
        move = Filters.blurLine(move, sigma: 3)
        let blend = Float(px(Self.tuckBlend)), keep = Float(px(Self.tuckKeep)), feather = Float(px(Self.tuckFeather))
        let one = Float(s)
        var out = Tuck(x: [Float](repeating: 0, count: width * height), y: [Float](repeating: 0, count: width * height),
                       band: [Float](repeating: 0, count: width * height), core: [Float](repeating: 1, count: width * height))
        for y in 0..<height {
            for x in 0..<width {
                let i = y * width + x
                let dx = Float(x) - cx, dy = Float(y) - cy
                let r = max(hypot(dx, dy), 1e-3)
                let turn = atan2(min(dy, 0), dx) * 180 / Float.pi
                let t = max(0, min(Float(steps - 1), (turn + 180) * 2))
                let k = min(steps - 2, Int(t))
                let f = t - Float(k)
                let m = move[k] * (1 - f) + move[k + 1] * f
                let edge = old[k] * (1 - f) + old[k + 1] * f - m
                let depth = edge - r
                let outside = max(Float(span.0) - Float(x), Float(x) - Float(span.1))
                let beside: Float = dy < 0 && m > one ? smooth((outside + blend) / blend) : 0
                out.band[i] = beside * (1 - smooth((depth - keep) / feather))
                out.core[i] = 1 - beside * (1 - smooth((depth - keep * 0.55) / (keep * 0.4)))
                let far = (r + m) / r
                out.x[i] = cx + dx * far
                out.y[i] = cy + dy * far
            }
        }
        return out
    }

    func tucked(_ layer: Picture, _ tuck: Tuck) -> Picture {
        let region = layer.box.grown(Int(px(Self.hairMargin)), width, height)
        var moved = Filters.resample(layer, width: width, height: height, region: region, cubic: false) { x, y in
            (tuck.x[y * self.width + x], tuck.y[y * self.width + x])
        }
        var base = layer
        for i in 0..<(width * height) {
            moved.a[i] *= tuck.band[i]
            base.a[i] *= tuck.core[i]
        }
        over(&base, moved)
        return base
    }

    func hatSides(_ hat: [Float]) -> [(Double, Double)] {
        var out: [(Double, Double)] = []
        for flip in [false, true] {
            let middle = flip ? width - 1 - centreColumn : centreColumn
            let limit = max(1, middle - Int(px(Self.underSide)))
            func solid(_ x: Int, _ y: Int) -> Bool { hat[y * width + (flip ? width - 1 - x : x)] > 0.5 }
            var bottom = -1
            for y in stride(from: height - 1, through: 0, by: -1) where (0..<limit).contains(where: { solid($0, y) }) { bottom = y; break }
            if bottom < 0 {
                out.append((0, px(CharacterRules.headWidth / 2)))
                continue
            }
            let rows = max(0, bottom - Int(px(14)))..<max(1, bottom - Int(px(5)))
            let band = (0..<limit).first { x in rows.contains { solid(x, $0) } } ?? 0
            out.append((Double(bottom) - px(Self.underCover), Double(middle - band) - px(Self.underInset)))
        }
        return out
    }

    func hatLowerEdge(_ hat: [Float], _ sides: [(Double, Double)]) -> [Float] {
        var edge = [Float](repeating: 0, count: width)
        for x in 0..<width {
            for y in stride(from: height - 1, through: 0, by: -1) where hat[y * width + x] > 0.5 {
                edge[x] = Float(y)
                break
            }
        }
        edge = Filters.blurLine(edge, sigma: 1.5 * Float(s))
        for x in 0..<width {
            edge[x] -= Float(px(4))
            if Double(x) < centre - sides[0].1 { edge[x] = Float(sides[0].0) }
            if Double(x) > centre + sides[1].1 { edge[x] = Float(sides[1].0) }
        }
        return edge
    }

    func sideReach(_ whole: [Float], right: Bool) -> [Float]? {
        let cx = centreColumn
        var far = [Float](repeating: 0, count: height)
        var known: [Int] = []
        for y in 0..<height {
            if right {
                for x in stride(from: width - 1, through: cx, by: -1) where whole[y * width + x] > 0.4 {
                    far[y] = Float(x + 1 - cx)
                    known.append(y)
                    break
                }
            } else {
                for x in 0..<cx where whole[y * width + x] > 0.4 {
                    far[y] = Float(cx - x)
                    known.append(y)
                    break
                }
            }
        }
        guard let first = known.first, let last = known.last else { return nil }
        var k = 0
        for y in 0..<height {
            if y <= first { far[y] = far[first] }
            else if y >= last { far[y] = far[last] }
            else {
                while known[k + 1] < y { k += 1 }
                let a = known[k], b = known[k + 1]
                if y != b { far[y] = far[a] + (far[b] - far[a]) * Float(y - a) / Float(b - a) }
            }
        }
        return Filters.blurLine(far, sigma: 4 * Float(s))
    }

    func emergeMaps(_ whole: [Float], _ sides: [(Double, Double)], reach: Double, round: Float, most: Double, face: Double) -> WarpMap {
        var mx = [Float](repeating: 0, count: width * height)
        for y in 0..<height {
            for x in 0..<width { mx[y * width + x] = Float(x) }
        }
        let cx = Float(centre)
        let face = Float(px(face))
        for (index, side) in [Float(-1), Float(1)].enumerated() {
            guard let old = sideReach(whole, right: side > 0) else { continue }
            let top = Float(sides[index].0), hatReach = Float(sides[index].1)
            let reachPx = Float(px(reach)), mostPx = Float(px(most))
            for y in 0..<height {
                let t = clamp01((Float(y) - top) / reachPx)
                let ease = (1 - round) * smooth(t) + round * sin(t * Float.pi / 2)
                let seen = min(old[y], hatReach + mostPx)
                let new = old[y] > hatReach ? hatReach + (seen - hatReach) * ease : old[y]
                if !(new < old[y]) { continue }
                let gain = max(old[y] - face, 1) / max(new - face, 1)
                for x in 0..<width {
                    let away = (Float(x) - cx) * side
                    if away > face { mx[y * width + x] = cx + side * (face + (away - face) * gain) }
                }
            }
        }
        return WarpMap(x: mx, drop: 0)
    }

    func emerged(_ layer: Picture, _ maps: WarpMap) -> Picture {
        let region = layer.box.grown(Int(px(Self.hairMargin)), width, height)
        var out = Picture(width: width, height: height)
        if region.isEmpty { return out }
        let pm = Filters.premultiplied(layer)
        pm.r.withUnsafeBufferPointer { sr in
            pm.g.withUnsafeBufferPointer { sg in
                pm.b.withUnsafeBufferPointer { sb in
                    pm.a.withUnsafeBufferPointer { sa in
                        for y in region.y0..<region.y1 {
                            let row = y * width
                            let my = Float(y) - maps.drop
                            for x in region.x0..<region.x1 {
                                let here = maps.x[row + x]
                                let step = x == 0 ? maps.x[row + 1] - here : (x == width - 1 ? here - maps.x[row + x - 1] : (maps.x[row + x + 1] - maps.x[row + x - 1]) / 2)
                                var r: Float = 0, g: Float = 0, b: Float = 0, a: Float = 0
                                for k in [Float(-0.375), -0.125, 0.125, 0.375] {
                                    let mx = here + k * step
                                    a += Filters.sample(sa, width, height, mx, my) / 4
                                    r += Filters.sample(sr, width, height, mx, my) / 4
                                    g += Filters.sample(sg, width, height, mx, my) / 4
                                    b += Filters.sample(sb, width, height, mx, my) / 4
                                }
                                if a <= 0.0005 { continue }
                                let i = row + x
                                let d = max(a, 1e-4)
                                out.r[i] = clamp01(r / d); out.g[i] = clamp01(g / d); out.b[i] = clamp01(b / d); out.a[i] = clamp01(a)
                            }
                        }
                    }
                }
            }
        }
        out.box = region
        return out
    }

    func underHat(hat: String, hatAlpha: [Float], hair: String, front: [Float], back: [Float]?) -> (WarpMap, [Float]) {
        var whole = front
        if let back { for i in 0..<whole.count { whole[i] = max(whole[i], back[i]) } }
        var how = UnderHat.of(String(hair.dropFirst("hair.".count)))
        var drop = how.drop
        var sides = hatSides(hatAlpha)
        var edge: [Float]
        var face = Self.underFace
        if Placement.rule(manifest, hat: hat).besideHead {
            sides = sides.map { ($0.0, px(Self.helmetInside)) }
            edge = [Float](repeating: Float(sides.map { $0.0 }.min() ?? 0), count: width)
            how = UnderHat(reach: Self.helmetReach, round: 0.5, drop: 0, most: 300)
            face = Self.helmetNeck
            drop = 0
        } else {
            edge = hatLowerEdge(hatAlpha, sides)
        }
        if drop != 0 { whole = shifted(whole, Box(0, 0, width, height), 0, px(drop)).plane }
        var maps = emergeMaps(whole, sides, reach: how.reach, round: how.round, most: how.most, face: face)
        maps.drop = Float(px(drop))
        return (maps, edge)
    }

    func brimShade(_ picture: inout Picture, brim: [Float]) {
        let box = picture.box
        if box.isEmpty { return }
        let low = Int(brim.min() ?? 0) - Int(px(45)), high = Int(brim.max() ?? 0) + Int(px(120))
        let region = Box(box.x0, max(box.y0, low), box.x1, min(box.y1, high))
        if region.isEmpty { return }
        var shade = [Float](repeating: 0, count: width * height)
        for x in region.x0..<region.x1 {
            let across = Float(abs(canvas(Double(x)) - 534) / 118)
            let bulge = max(1 - across * across, 0).squareRoot()
            let depth = Float(px(20)) + Float(px(16)) * bulge
            let soft = Float(px(10)) + Float(px(10)) * bulge
            for y in region.y0..<region.y1 {
                let below = Float(y) - brim[x]
                if below <= -Float(px(40)) { continue }
                let touch = 0.58 * exp(-max(below, 0) / Float(px(9)))
                let fall = 0.48 * (1 - smooth((below - depth + soft / 2) / soft))
                shade[y * width + x] = 1 - (1 - touch) * (1 - fall)
            }
        }
        let soft = Filters.blur(shade, width, height, sigma: 1.2 * Float(s), in: region)
        let tint = CharacterRules.shadowTint
        for y in region.y0..<region.y1 {
            for x in region.x0..<region.x1 {
                let i = y * width + x
                picture.r[i] *= 1 - soft[i] * (1 - tint.r)
                picture.g[i] *= 1 - soft[i] * (1 - tint.g)
                picture.b[i] *= 1 - soft[i] * (1 - tint.b)
            }
        }
    }
}
