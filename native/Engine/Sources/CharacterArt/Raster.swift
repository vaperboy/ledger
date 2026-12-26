import Foundation

public struct Box: Equatable, Sendable {
    public var x0: Int, y0: Int, x1: Int, y1: Int
    public init(_ x0: Int, _ y0: Int, _ x1: Int, _ y1: Int) { self.x0 = x0; self.y0 = y0; self.x1 = x1; self.y1 = y1 }
    public static let empty = Box(0, 0, 0, 0)
    public var isEmpty: Bool { x1 <= x0 || y1 <= y0 }
    func grown(_ n: Int, _ w: Int, _ h: Int) -> Box { isEmpty ? self : Box(max(0, x0 - n), max(0, y0 - n), min(w, x1 + n), min(h, y1 + n)) }
    func union(_ o: Box) -> Box { isEmpty ? o : (o.isEmpty ? self : Box(min(x0, o.x0), min(y0, o.y0), max(x1, o.x1), max(y1, o.y1))) }
}

public struct Picture: Sendable {
    public let width: Int
    public let height: Int
    public var r: [Float]
    public var g: [Float]
    public var b: [Float]
    public var a: [Float]
    public var box: Box

    public init(width: Int, height: Int) {
        self.width = width
        self.height = height
        let zero = [Float](repeating: 0, count: width * height)
        r = zero; g = zero; b = zero; a = zero
        box = .empty
    }

    public var full: Box { Box(0, 0, width, height) }

    public mutating func findBox() {
        var x0 = width, y0 = height, x1 = 0, y1 = 0
        for y in 0..<height {
            let row = y * width
            var x = 0
            while x < width && a[row + x] <= 0 { x += 1 }
            if x == width { continue }
            var e = width - 1
            while a[row + e] <= 0 { e -= 1 }
            x0 = min(x0, x); x1 = max(x1, e + 1); y0 = min(y0, y); y1 = y + 1
        }
        box = x1 > x0 ? Box(x0, y0, x1, y1) : .empty
    }

    public func rgba8() -> [UInt8] {
        var out = [UInt8](repeating: 0, count: width * height * 4)
        for i in 0..<(width * height) {
            let al = clamp01(a[i])
            out[i * 4] = UInt8(clamp01(r[i]) * al * 255 + 0.5)
            out[i * 4 + 1] = UInt8(clamp01(g[i]) * al * 255 + 0.5)
            out[i * 4 + 2] = UInt8(clamp01(b[i]) * al * 255 + 0.5)
            out[i * 4 + 3] = UInt8(al * 255 + 0.5)
        }
        return out
    }
}

@inline(__always) func clamp01(_ v: Float) -> Float { v < 0 ? 0 : (v > 1 ? 1 : v) }
@inline(__always) func smooth(_ t: Float) -> Float { let c = clamp01(t); return c * c * (3 - 2 * c) }

public struct Affine: Equatable, Sendable {
    public var a: Double, b: Double, tx: Double, c: Double, d: Double, ty: Double

    public init(a: Double, b: Double, tx: Double, c: Double, d: Double, ty: Double) {
        self.a = a; self.b = b; self.tx = tx; self.c = c; self.d = d; self.ty = ty
    }

    public func apply(_ p: Point) -> Point { Point(a * p.x + b * p.y + tx, c * p.x + d * p.y + ty) }

    public static func similarity(_ from: Point, _ to: Point, scale: Double, turn: Double) -> Affine {
        let t = turn * Double.pi / 180
        let co = scale * cos(t), si = scale * sin(t)
        return Affine(a: co, b: -si, tx: to.x - (co * from.x - si * from.y), c: si, d: co, ty: to.y - (si * from.x + co * from.y))
    }

    var inverse: Affine {
        let det = a * d - b * c
        let ia = d / det, ib = -b / det, ic = -c / det, id = a / det
        return Affine(a: ia, b: ib, tx: -(ia * tx + ib * ty), c: ic, d: id, ty: -(ic * tx + id * ty))
    }
}

public struct Point: Equatable, Sendable {
    public var x: Double
    public var y: Double
    public init(_ x: Double, _ y: Double) { self.x = x; self.y = y }
}
