import Foundation

struct GlareLook {
    var shift: (Double, Double)
    var stretch: (Double, Double)
    var turn: Double
    var gain: Float
}

extension CharacterComposer {
    static let glareLooks: [GlareLook] = [
        GlareLook(shift: (0, 0), stretch: (1, 1), turn: 0, gain: 1),
        GlareLook(shift: (9, 1), stretch: (1.35, 0.72), turn: -14, gain: 0.85),
        GlareLook(shift: (3, 5), stretch: (0.70, 1.30), turn: 16, gain: 0.95),
        GlareLook(shift: (16, -1), stretch: (1.15, 0.90), turn: 8, gain: 0.75),
    ]

    static func glareIndex(_ person: String) -> Int {
        person.unicodeScalars.enumerated().reduce(0) { $0 + Int($1.element.value) * ($1.offset + 1) } % glareLooks.count
    }

    func armMatrix(_ arm: CharacterManifest.Arm, hinge: Point, ear: Point, half: Double) -> Affine {
        let span = arm.ear[0] - arm.hinge[0]
        let ax = (ear.x - hinge.x) / span, ay = (ear.y - hinge.y) / span
        let sign: Double = ax < 0 ? -1 : 1
        var dx = -ay * sign, dy = ax * sign
        let length = hypot(dx, dy)
        dx = dx / length * half / 22
        dy = dy / length * half / 22
        return Affine(a: ax, b: dx, tx: hinge.x - (ax * arm.hinge[0] + dx * arm.hinge[1]), c: ay, d: dy, ty: hinge.y - (ay * arm.hinge[0] + dy * arm.hinge[1]))
    }

    func glasses(_ name: String, face person: String, hair: [Float]?, skinAlpha: [Float], canvasNow: Picture) -> (arms: Picture, frame: Picture)? {
        guard let item = manifest.entries[name], let anchors = item.anchors, let arm = item.arm,
              let (m, scale) = Placement.glasses(manifest, person: person, item: name),
              let front = place(name, m), let parts = loader.picture(name + ".lens"), let strip = loader.strip(name + ".arm"),
              let l = anchors.lens_l, let r = anchors.lens_r, let hl = anchors.hinge_l, let hr = anchors.hinge_r else { return nil }
        let face = Placement.face(manifest, person: person)
        let wm = working(m)
        let count = width * height
        let region = Filters.bounds(parts.box, wm, width, height)
        let inv = wm.inverse
        var lens = [[Float]](repeating: [Float](repeating: 0, count: count), count: 3)
        for (channel, plane) in [parts.r, parts.g, parts.b].enumerated() {
            plane.withUnsafeBufferPointer { p in
                for y in region.y0..<region.y1 {
                    for x in region.x0..<region.x1 {
                        let q = inv.apply(Point(Double(x), Double(y)))
                        lens[channel][y * width + x] = clamp01(Filters.sample(p, width, height, Float(q.x), Float(q.y)))
                    }
                }
            }
        }
        let look = Self.glareLooks[Self.glareIndex(String(person.dropFirst("person.".count)))]
        var glare = [Float](repeating: 0, count: count)
        let grown = region.grown(Int(px(40)), width, height)
        for (channel, anchor) in [(0, l), (1, r)] {
            let centre = wm.apply(Point(at(anchor[0]), at(anchor[1])))
            let t = look.turn * Double.pi / 180
            let a = cos(t) * look.stretch.0, b = -sin(t) * look.stretch.1
            let c = sin(t) * look.stretch.0, d = cos(t) * look.stretch.1
            let g = Affine(a: a, b: b, tx: centre.x + px(look.shift.0) - (a * centre.x + b * centre.y),
                           c: c, d: d, ty: centre.y + px(look.shift.1) - (c * centre.x + d * centre.y)).inverse
            var source = [Float](repeating: 0, count: count)
            for i in 0..<count where lens[channel][i] > 0.5 { source[i] = lens[2][i] }
            source.withUnsafeBufferPointer { p in
                for y in grown.y0..<grown.y1 {
                    for x in grown.x0..<grown.x1 {
                        let i = y * width + x
                        if lens[channel][i] <= 0 { continue }
                        let q = g.apply(Point(Double(x), Double(y)))
                        glare[i] += Filters.sample(p, width, height, Float(q.x), Float(q.y)) * lens[channel][i]
                    }
                }
            }
        }
        glare = Filters.blur(glare, width, height, sigma: 0.8 * Float(s), in: grown)
        let box = front.box.union(region)
        let sigma = 9 * Float(s)
        let skinRegion = box.grown(Int(sigma * 4) + 1, width, height)
        let skin = [Filters.blur(canvasNow.r, width, height, sigma: sigma, in: skinRegion),
                    Filters.blur(canvasNow.g, width, height, sigma: sigma, in: skinRegion),
                    Filters.blur(canvasNow.b, width, height, sigma: sigma, in: skinRegion)]
        let middle = wm.apply(Point(at(l[0]), at(l[1]))).y
        var frame = front
        frame.box = box
        for y in box.y0..<box.y1 {
            let low = smooth((Float(y) - Float(middle) - Float(px(8))) / Float(px(30)))
            for x in box.x0..<box.x1 {
                let i = y * width + x
                let any = clamp01(lens[0][i] + lens[1][i])
                let shine = glare[i] * look.gain * any
                let bounce = any * low * 0.10
                frame.r[i] = clamp01(front.r[i] + shine * 1.0 + bounce * skin[0][i])
                frame.g[i] = clamp01(front.g[i] + shine * 0.95 + bounce * skin[1][i])
                frame.b[i] = clamp01(front.b[i] + shine * 0.88 + bounce * skin[2][i])
            }
        }
        var arms = Picture(width: width, height: height)
        for (hinge, ear, dim) in [(hl, face.earL, Float(0.72)), (hr, face.earR, Float(0.50))] {
            let moved = m.apply(Point(hinge[0], hinge[1]))
            let inward: Double = face.bridge.x - moved.x < 0 ? -1 : 1
            let matrix = armMatrix(arm, hinge: Point(moved.x + inward * 2, moved.y), ear: ear, half: arm.half_px * scale)
            let stripToWork = Affine(a: s * matrix.a, b: s * matrix.b, tx: s * matrix.tx + 0.5 * s - 0.5,
                                     c: s * matrix.c, d: s * matrix.d, ty: s * matrix.ty + 0.5 * s - 0.5)
            let start = Float(arm.hinge[0]), end = Float(arm.ear[0])
            var shaded = strip
            for y in 0..<strip.height {
                for x in 0..<strip.width {
                    let i = y * strip.width + x
                    let k = (1 - (1 - dim) * smooth((Float(x) - start) / (end - start))) * strip.a[i]
                    shaded.r[i] = strip.r[i] * k; shaded.g[i] = strip.g[i] * k; shaded.b[i] = strip.b[i] * k
                }
            }
            let all = Box(0, 0, strip.width, strip.height)
            var soft = Picture(width: strip.width, height: strip.height)
            soft.r = Filters.blur(shaded.r, strip.width, strip.height, sigma: 1.6, in: all)
            soft.g = Filters.blur(shaded.g, strip.width, strip.height, sigma: 1.6, in: all)
            soft.b = Filters.blur(shaded.b, strip.width, strip.height, sigma: 1.6, in: all)
            soft.a = Filters.blur(strip.a, strip.width, strip.height, sigma: 1.6, in: all)
            let target = Filters.bounds(all, stripToWork, width, height)
            let back = stripToWork.inverse
            var layer = Picture(width: width, height: height)
            soft.r.withUnsafeBufferPointer { sr in
                soft.g.withUnsafeBufferPointer { sg in
                    soft.b.withUnsafeBufferPointer { sb in
                        soft.a.withUnsafeBufferPointer { sa in
                            for y in target.y0..<target.y1 {
                                for x in target.x0..<target.x1 {
                                    let q = back.apply(Point(Double(x), Double(y)))
                                    let qx = Float(q.x), qy = Float(q.y)
                                    let al = clamp01(Filters.sample(sa, strip.width, strip.height, qx, qy))
                                    if al <= 0.001 { continue }
                                    let i = y * width + x
                                    let d = max(al, 1e-4)
                                    layer.r[i] = Filters.sample(sr, strip.width, strip.height, qx, qy) / d
                                    layer.g[i] = Filters.sample(sg, strip.width, strip.height, qx, qy) / d
                                    layer.b[i] = Filters.sample(sb, strip.width, strip.height, qx, qy) / d
                                    let along = max(0, min(Float(strip.width - 1), qx))
                                    let under = smooth(((along - start) / (end - start) - 0.35) / (0.80 - 0.35))
                                    layer.a[i] = al * skinAlpha[i] * (1 - under * (hair?[i] ?? 0))
                                }
                            }
                        }
                    }
                }
            }
            layer.box = target
            over(&arms, layer)
        }
        return (arms, frame)
    }
}
