import Foundation

enum Edge { case reflect, replicate, zero }

enum Filters {
    static func kernel(_ sigma: Float) -> [Float] {
        let size = Int((sigma * 8 + 1).rounded()) | 1
        let r = size / 2
        var k = (-r...r).map { exp(-Float($0 * $0) / (2 * sigma * sigma)) }
        let sum = k.reduce(0, +)
        for i in k.indices { k[i] /= sum }
        return k
    }

    @inline(__always) private static func index(_ i: Int, _ n: Int, _ edge: Edge) -> Int {
        if i >= 0 && i < n { return i }
        switch edge {
        case .zero: return -1
        case .replicate: return i < 0 ? 0 : n - 1
        case .reflect:
            if n == 1 { return 0 }
            var j = i
            while j < 0 || j >= n { j = j < 0 ? -j : 2 * n - 2 - j }
            return j
        }
    }

    static func blur(_ plane: [Float], _ width: Int, _ height: Int, sigma: Float, in region: Box, edge: Edge = .reflect) -> [Float] {
        var out = [Float](repeating: 0, count: width * height)
        if region.isEmpty { return out }
        if sigma <= 0.05 { return plane }
        let k = kernel(sigma)
        let r = k.count / 2
        let w = region.x1 - region.x0
        let y0 = max(0, region.y0 - r), y1 = min(height, region.y1 + r)
        var across = [Float](repeating: 0, count: w * (y1 - y0))
        var line = [Float](repeating: 0, count: w + 2 * r)
        plane.withUnsafeBufferPointer { src in
            for y in y0..<y1 {
                let row = y * width
                for i in 0..<(w + 2 * r) {
                    let x = index(region.x0 - r + i, width, edge)
                    line[i] = x < 0 ? 0 : src[row + x]
                }
                line.withUnsafeBufferPointer { l in
                    across.withUnsafeMutableBufferPointer { d in
                        let base = (y - y0) * w
                        for t in 0..<k.count {
                            let weight = k[t]
                            for x in 0..<w { d[base + x] += weight * l[x + t] }
                        }
                    }
                }
            }
        }
        across.withUnsafeBufferPointer { src in
            out.withUnsafeMutableBufferPointer { d in
                for y in region.y0..<region.y1 {
                    let base = y * width + region.x0
                    for t in 0..<k.count {
                        let yy = index(y + t - r, height, edge)
                        if yy < y0 || yy >= y1 { continue }
                        let from = (yy - y0) * w
                        let weight = k[t]
                        for x in 0..<w { d[base + x] += weight * src[from + x] }
                    }
                }
            }
        }
        return out
    }

    static func blurLine(_ line: [Float], sigma: Float) -> [Float] {
        blur(line, line.count, 1, sigma: sigma, in: Box(0, 0, line.count, 1), edge: .replicate)
    }

    @inline(__always) static func cubic(_ t: Float) -> (Float, Float, Float, Float) {
        let a: Float = -0.75
        let w0 = ((a * (t + 1) - 5 * a) * (t + 1) + 8 * a) * (t + 1) - 4 * a
        let w1 = ((a + 2) * t - (a + 3)) * t * t + 1
        let u = 1 - t
        let w2 = ((a + 2) * u - (a + 3)) * u * u + 1
        return (w0, w1, w2, 1 - w0 - w1 - w2)
    }

    static func sample(_ p: UnsafeBufferPointer<Float>, _ width: Int, _ height: Int, _ x: Float, _ y: Float) -> Float {
        let fx = x.rounded(.down), fy = y.rounded(.down)
        let ix = Int(fx), iy = Int(fy)
        if ix < -1 || iy < -1 || ix >= width || iy >= height { return 0 }
        let dx = x - fx, dy = y - fy
        @inline(__always) func at(_ i: Int, _ j: Int) -> Float { i < 0 || j < 0 || i >= width || j >= height ? 0 : p[j * width + i] }
        let top = at(ix, iy) * (1 - dx) + at(ix + 1, iy) * dx
        let bottom = at(ix, iy + 1) * (1 - dx) + at(ix + 1, iy + 1) * dx
        return top * (1 - dy) + bottom * dy
    }

    static func sampleCubic(_ p: UnsafeBufferPointer<Float>, _ width: Int, _ height: Int, _ x: Float, _ y: Float) -> Float {
        let fx = x.rounded(.down), fy = y.rounded(.down)
        let ix = Int(fx), iy = Int(fy)
        if ix < -2 || iy < -2 || ix > width || iy > height { return 0 }
        let wx = cubic(x - fx), wy = cubic(y - fy)
        @inline(__always) func row(_ j: Int) -> Float {
            if j < 0 || j >= height { return 0 }
            let base = j * width
            @inline(__always) func at(_ i: Int) -> Float { i < 0 || i >= width ? 0 : p[base + i] }
            return at(ix - 1) * wx.0 + at(ix) * wx.1 + at(ix + 1) * wx.2 + at(ix + 2) * wx.3
        }
        return row(iy - 1) * wy.0 + row(iy) * wy.1 + row(iy + 1) * wy.2 + row(iy + 2) * wy.3
    }

    static func premultiplied(_ p: Picture) -> (r: [Float], g: [Float], b: [Float], a: [Float]) {
        var r = p.r, g = p.g, b = p.b
        for i in 0..<p.a.count {
            r[i] *= p.a[i]; g[i] *= p.a[i]; b[i] *= p.a[i]
        }
        return (r, g, b, p.a)
    }

    static func resample(_ source: Picture, width: Int, height: Int, region: Box, cubic useCubic: Bool,
                         map: (Int, Int) -> (Float, Float)) -> Picture {
        var out = Picture(width: width, height: height)
        if region.isEmpty { return out }
        let pm = premultiplied(source)
        let sw = source.width, sh = source.height
        pm.r.withUnsafeBufferPointer { sr in
            pm.g.withUnsafeBufferPointer { sg in
                pm.b.withUnsafeBufferPointer { sb in
                    pm.a.withUnsafeBufferPointer { sa in
                        for y in region.y0..<region.y1 {
                            for x in region.x0..<region.x1 {
                                let (mx, my) = map(x, y)
                                let al = useCubic ? sampleCubic(sa, sw, sh, mx, my) : sample(sa, sw, sh, mx, my)
                                if al <= 0.0005 { continue }
                                let cr = useCubic ? sampleCubic(sr, sw, sh, mx, my) : sample(sr, sw, sh, mx, my)
                                let cg = useCubic ? sampleCubic(sg, sw, sh, mx, my) : sample(sg, sw, sh, mx, my)
                                let cb = useCubic ? sampleCubic(sb, sw, sh, mx, my) : sample(sb, sw, sh, mx, my)
                                let ca = clamp01(al)
                                let d = max(ca, 1e-4)
                                let i = y * width + x
                                out.r[i] = clamp01(cr / d); out.g[i] = clamp01(cg / d); out.b[i] = clamp01(cb / d); out.a[i] = ca
                            }
                        }
                    }
                }
            }
        }
        out.box = region
        return out
    }

    static func warp(_ source: Picture, _ m: Affine, width: Int, height: Int, cubic: Bool = true) -> Picture {
        let region = bounds(source.box.isEmpty ? source.full : source.box, m, width, height)
        let inv = m.inverse
        let a = Float(inv.a), b = Float(inv.b), tx = Float(inv.tx), c = Float(inv.c), d = Float(inv.d), ty = Float(inv.ty)
        return resample(source, width: width, height: height, region: region, cubic: cubic) { x, y in
            (a * Float(x) + b * Float(y) + tx, c * Float(x) + d * Float(y) + ty)
        }
    }

    static func bounds(_ box: Box, _ m: Affine, _ width: Int, _ height: Int) -> Box {
        if box.isEmpty { return .empty }
        let pts = [Point(Double(box.x0), Double(box.y0)), Point(Double(box.x1), Double(box.y0)),
                   Point(Double(box.x0), Double(box.y1)), Point(Double(box.x1), Double(box.y1))].map { m.apply($0) }
        let x0 = max(0, Int(pts.map { $0.x }.min()!.rounded(.down)) - 3)
        let x1 = min(width, Int(pts.map { $0.x }.max()!.rounded(.up)) + 3)
        let y0 = max(0, Int(pts.map { $0.y }.min()!.rounded(.down)) - 3)
        let y1 = min(height, Int(pts.map { $0.y }.max()!.rounded(.up)) + 3)
        return x1 > x0 && y1 > y0 ? Box(x0, y0, x1, y1) : .empty
    }
}
