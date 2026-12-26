import Foundation

public struct CharacterComposer {
    public let loader: LayerLoader
    public var shadows = true
    public var graded = true

    public init(manifest: CharacterManifest, source: any LayerSource, scale: Double) {
        loader = LayerLoader(manifest: manifest, source: source, scale: scale)
    }

    var manifest: CharacterManifest { loader.manifest }
    var s: Double { loader.scale }
    var width: Int { loader.width }
    var height: Int { loader.height }

    func px(_ length: Double) -> Double { length * s }
    func at(_ canvas: Double) -> Double { (canvas + 0.5) * s - 0.5 }
    func canvas(_ working: Double) -> Double { (working + 0.5) / s - 0.5 }
    func col(_ canvasX: Double) -> Int { max(0, min(width - 1, Int(at(canvasX)))) }
    func row(_ canvasY: Double) -> Int { max(0, min(height - 1, Int(at(canvasY)))) }

    func working(_ m: Affine) -> Affine {
        let c = 0.5 * s - 0.5
        return Affine(a: m.a, b: m.b, tx: s * m.tx + c - (m.a * c + m.b * c), c: m.c, d: m.d, ty: s * m.ty + c - (m.c * c + m.d * c))
    }

    func place(_ name: String, _ m: Affine) -> Picture? {
        loader.picture(name).map { Filters.warp($0, working(m), width: width, height: height) }
    }

    func over(_ dst: inout Picture, _ src: Picture) {
        let box = src.box
        if box.isEmpty { return }
        for y in box.y0..<box.y1 {
            let base = y * width
            for x in box.x0..<box.x1 {
                let i = base + x
                let sa = src.a[i]
                if sa <= 0 { continue }
                let keep = dst.a[i] * (1 - sa)
                let out = sa + keep
                let d = max(out, 1e-6)
                dst.r[i] = (src.r[i] * sa + dst.r[i] * keep) / d
                dst.g[i] = (src.g[i] * sa + dst.g[i] * keep) / d
                dst.b[i] = (src.b[i] * sa + dst.b[i] * keep) / d
                dst.a[i] = out
            }
        }
        dst.box = dst.box.union(box)
    }

    func contact(_ dst: inout Picture, _ alpha: [Float], _ box: Box, _ passes: [Shadow], below: ((Int) -> Float)? = nil) {
        if !shadows || box.isEmpty { return }
        let tint = CharacterRules.shadowTint
        for p in passes {
            let dx = px(p.dx), dy = px(p.dy)
            let moved = shifted(alpha, box, dx, dy)
            let sigma = p.blur * Float(s)
            let region = moved.box.grown(Int(sigma * 4) + 1, width, height)
            let soft = Filters.blur(moved.plane, width, height, sigma: sigma, in: region)
            if region.isEmpty { continue }
            for y in region.y0..<region.y1 {
                let weight = below?(y) ?? 1
                if weight <= 0 { continue }
                for x in region.x0..<region.x1 {
                    let i = y * width + x
                    let k = soft[i] * p.strength * dst.a[i] * weight
                    if k <= 0 { continue }
                    dst.r[i] *= 1 - k * (1 - tint.r)
                    dst.g[i] *= 1 - k * (1 - tint.g)
                    dst.b[i] *= 1 - k * (1 - tint.b)
                }
            }
        }
    }

    func shifted(_ alpha: [Float], _ box: Box, _ dx: Double, _ dy: Double, clampEdges: Bool = false) -> (plane: [Float], box: Box) {
        var out = [Float](repeating: 0, count: width * height)
        let target = clampEdges ? Box(0, 0, width, height)
            : Box(max(0, box.x0 + Int(dx.rounded(.down))), max(0, box.y0 + Int(dy.rounded(.down))),
                  min(width, box.x1 + Int(dx.rounded(.up)) + 1), min(height, box.y1 + Int(dy.rounded(.up)) + 1))
        if target.isEmpty { return (out, .empty) }
        let fx = Float(dx), fy = Float(dy)
        alpha.withUnsafeBufferPointer { p in
            for y in target.y0..<target.y1 {
                for x in target.x0..<target.x1 {
                    var mx = Float(x) - fx, my = Float(y) - fy
                    if clampEdges {
                        mx = max(0, min(Float(width - 1), mx))
                        my = max(0, min(Float(height - 1), my))
                    }
                    out[y * width + x] = Filters.sample(p, width, height, mx, my)
                }
            }
        }
        return (out, target)
    }

    func put(_ dst: inout Picture, _ layer: Picture?, _ passes: [Shadow]? = nil) {
        guard let layer else { return }
        if let passes { contact(&dst, layer.a, layer.box, passes) }
        over(&dst, layer)
    }

    func hairRamp(_ colour: String) -> [RGB] {
        let stops = CharacterRules.hairColours[colour] ?? CharacterRules.hairColours["black"]!
        let at = CharacterRules.hairStops
        return (0..<256).map { i in
            let t = Float(i) / 255
            var k = 0
            while k < at.count - 2 && t > at[k + 1] { k += 1 }
            let f = clamp01((t - at[k]) / (at[k + 1] - at[k]))
            let a = stops[k], b = stops[k + 1]
            return RGB((a.r + (b.r - a.r) * f) / 255, (a.g + (b.g - a.g) * f) / 255, (a.b + (b.b - a.b) * f) / 255)
        }
    }

    func tintHair(_ layer: Picture?, _ colour: String, shade: Float = 1, channel: Int = 0) -> Picture? {
        guard var out = layer else { return nil }
        let ramp = hairRamp(colour)
        let box = out.box
        if box.isEmpty { return out }
        let warm = CharacterRules.hairWarmLight, cool = CharacterRules.hairCoolLight
        var light = [Float](repeating: 0, count: 256)
        for i in 0..<256 { light[i] = pow(Float(i) / 255, CharacterRules.hairLightEase) }
        for x in box.x0..<box.x1 {
            let side = max(-1, min(1, Float((canvas(Double(x)) - CharacterRules.headCentre) / CharacterRules.hairLightReach)))
            let w = max(0, -side), c = max(0, side)
            for y in box.y0..<box.y1 {
                let i = y * width + x
                let value = channel == 0 ? out.r[i] : (channel == 1 ? out.g[i] : out.b[i])
                let base = ramp[max(0, min(255, Int(value * 255 + 0.5)))]
                let lit = light[max(0, min(255, Int(out.r[i] * 255 + 0.5)))]
                out.r[i] = clamp01(base.r + lit * (w * warm.r + c * cool.r)) * shade
                out.g[i] = clamp01(base.g + lit * (w * warm.g + c * cool.g)) * shade
                out.b[i] = clamp01(base.b + lit * (w * warm.b + c * cool.b)) * shade
            }
        }
        return out
    }

    func rooted(_ hair: Picture, root: Picture, under: Picture, colour: String) -> Picture {
        var out = hair
        let take = CharacterRules.rootsTakeSkin[colour] ?? 0.3
        let skin = CharacterRules.rootsSkinShade
        let box = out.box
        if box.isEmpty { return out }
        for y in box.y0..<box.y1 {
            for x in box.x0..<box.x1 {
                let i = y * width + x
                let k = root.b[i] * under.a[i] * take
                if k <= 0 { continue }
                out.r[i] = out.r[i] * (1 - k) + under.r[i] * skin * k
                out.g[i] = out.g[i] * (1 - k) + under.g[i] * skin * k
                out.b[i] = out.b[i] * (1 - k) + under.b[i] * skin * k
            }
        }
        return out
    }

    func tintBrows(_ picture: inout Picture, _ brows: Picture, _ colour: String) {
        let box = brows.box
        if box.isEmpty { return }
        if let (target, strength) = CharacterRules.browSilver[colour] {
            let sigma = Float(px(7))
            let region = box.grown(Int(sigma * 4) + 1, width, height)
            var pr = picture.r, pg = picture.g, pb = picture.b
            for i in 0..<pr.count { pr[i] *= brows.a[i]; pg[i] *= brows.a[i]; pb[i] *= brows.a[i] }
            let low = [Filters.blur(pr, width, height, sigma: sigma, in: region), Filters.blur(pg, width, height, sigma: sigma, in: region),
                       Filters.blur(pb, width, height, sigma: sigma, in: region)]
            let cover = Filters.blur(brows.a, width, height, sigma: sigma, in: region)
            var cheek: [Float] = []
            for y in row(430)..<row(560) {
                for x in col(440)..<col(590) {
                    let i = y * width + x
                    cheek.append((picture.r[i] + picture.g[i] + picture.b[i]) / 3)
                }
            }
            cheek.sort()
            let skin = cheek.isEmpty ? 0.5 : cheek[cheek.count / 2]
            let dim = min(1, 0.42 + skin * 1.25)
            for y in box.y0..<box.y1 {
                for x in box.x0..<box.x1 {
                    let i = y * width + x
                    let k = brows.a[i] * strength
                    if k <= 0 { continue }
                    let c = max(cover[i], 1e-3)
                    let lr = low[0][i] / c, lg = low[1][i] / c, lb = low[2][i] / c
                    let r = picture.r[i], g = picture.g[i], b = picture.b[i]
                    picture.r[i] = clamp01(r + k * (target.r * dim - lr) + 0.35 * k * (r - lr))
                    picture.g[i] = clamp01(g + k * (target.g * dim - lg) + 0.35 * k * (g - lg))
                    picture.b[i] = clamp01(b + k * (target.b * dim - lb) + 0.35 * k * (b - lb))
                }
            }
            return
        }
        let ramp = hairRamp(colour)
        let follows = CharacterRules.browFollowsHair[colour] ?? 0.4
        for y in box.y0..<box.y1 {
            for x in box.x0..<box.x1 {
                let i = y * width + x
                let amount = brows.a[i] * follows
                if amount <= 0 { continue }
                let c = ramp[max(0, min(255, Int(brows.r[i] * CharacterRules.browToneOfHair * 255 + 0.5)))]
                picture.r[i] = picture.r[i] * (1 - amount) + c.r * amount
                picture.g[i] = picture.g[i] * (1 - amount) + c.g * amount
                picture.b[i] = picture.b[i] * (1 - amount) + c.b * amount
            }
        }
    }

    func fitBuild(_ layer: Picture?, build: Double, lift: Double) -> Picture? {
        guard let layer else { return nil }
        if build >= 0.999 && lift == 0 { return layer }
        let pivot = at(CharacterRules.bodyPivotX)
        let fade = CharacterRules.collarLiftFade
        var down = [Float](repeating: 0, count: height)
        for y in 0..<height {
            down[y] = Float(px(lift)) * (1 - smooth(Float((canvas(Double(y)) - fade.0) / (fade.1 - fade.0))))
        }
        let region = layer.box.grown(Int(px(48)) + 2, width, height)
        return Filters.resample(layer, width: width, height: height, region: region, cubic: true) { x, y in
            (Float(pivot + (Double(x) - pivot) / build), Float(y) + down[y])
        }
    }

    func lightCloth(_ layer: Picture?) -> Picture? {
        guard var out = layer else { return nil }
        let box = out.box
        if box.isEmpty { return out }
        let sigma = CharacterRules.clothContrastBlur * Float(s)
        let pm = Filters.premultiplied(out)
        let region = box.grown(Int(sigma * 4) + 1, width, height)
        let low = [Filters.blur(pm.r, width, height, sigma: sigma, in: region), Filters.blur(pm.g, width, height, sigma: sigma, in: region),
                   Filters.blur(pm.b, width, height, sigma: sigma, in: region)]
        let cover = Filters.blur(out.a, width, height, sigma: sigma, in: region)
        let warm = CharacterRules.clothWarm, cool = CharacterRules.clothCool
        let contrast = CharacterRules.clothContrast
        for x in box.x0..<box.x1 {
            let side = max(-1, min(1, Float((canvas(Double(x)) - CharacterRules.headCentre) / CharacterRules.clothLightReach)))
            let w = max(0, -side), c = max(0, side)
            let gr = 1 + w * (warm.r - 1) + c * (cool.r - 1)
            let gg = 1 + w * (warm.g - 1) + c * (cool.g - 1)
            let gb = 1 + w * (warm.b - 1) + c * (cool.b - 1)
            for y in box.y0..<box.y1 {
                let i = y * width + x
                if out.a[i] <= 0 { continue }
                let cv = max(cover[i], 1e-3)
                let r = out.r[i], g = out.g[i], b = out.b[i]
                let keep = smooth((max(r, max(g, b)) - 0.70) / 0.2)
                let cr = r + (r - low[0][i] / cv) * contrast
                let cg = g + (g - low[1][i] / cv) * contrast
                let cb = b + (b - low[2][i] / cv) * contrast
                out.r[i] = clamp01(cr * gr * (1 - keep) + cr * (1 + (gr - 1) * 0.25) * keep)
                out.g[i] = clamp01(cg * gg * (1 - keep) + cg * (1 + (gg - 1) * 0.25) * keep)
                out.b[i] = clamp01(cb * gb * (1 - keep) + cb * (1 + (gb - 1) * 0.25) * keep)
            }
        }
        return out
    }

    func rimAndGrade(_ picture: inout Picture) {
        let box = picture.box
        if box.isEmpty { return }
        let offset = px(CharacterRules.rimOffset)
        let sigma = CharacterRules.rimBlur * Float(s)
        let region = box.grown(Int(sigma * 4 + Float(offset)) + 1, width, height)
        var edges: [[Float]] = []
        for dx in [offset, -offset] {
            let moved = shifted(picture.a, box, dx, 0.4 * abs(dx), clampEdges: true)
            edges.append(Filters.blur(moved.plane, width, height, sigma: sigma, in: region, edge: .reflect))
        }
        let warm = CharacterRules.rimWarm, cool = CharacterRules.rimCool
        let light = CharacterRules.gradeLight
        let w = Float(width), h = Float(height)
        for y in box.y0..<box.y1 {
            for x in box.x0..<box.x1 {
                let i = y * width + x
                let a = picture.a[i]
                if a <= 0 { continue }
                let left = clamp01(1 - edges[0][i]) * a * 2
                let right = clamp01(1 - edges[1][i]) * a * 2
                let room = 1 - max(picture.r[i], max(picture.g[i], picture.b[i]))
                let u = Float(x) / w, v = Float(y) / h
                let gain = light.0 + (light.1 - light.0) * (u * u + v * v).squareRoot() / Float(2).squareRoot()
                picture.r[i] = clamp01(clamp01(picture.r[i] + room * (left * warm.r + right * cool.r)) * gain)
                picture.g[i] = clamp01(clamp01(picture.g[i] + room * (left * warm.g + right * cool.g)) * gain)
                picture.b[i] = clamp01(clamp01(picture.b[i] + room * (left * warm.b + right * cool.b)) * gain)
            }
        }
    }
}
