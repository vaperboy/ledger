import Foundation

public struct CharacterManifest: Decodable, Sendable {
    public struct FaceAnchors: Decodable, Sendable {
        public var pupil_l: [Double]?
        public var pupil_r: [Double]?
        public var ear_l: [Double]?
        public var ear_r: [Double]?
        public var bridge: [Double]?
        public var crown: [Double]?
        public var brow_y: Double?
        public var head_l: Double?
        public var head_r: Double?
        public var tilt: Double?
        public var seat: [Double]?
        public var head_w: Double?
        public var lens_l: [Double]?
        public var lens_r: [Double]?
        public var hinge_l: [Double]?
        public var hinge_r: [Double]?
        public var eye_l: [Double]?
        public var eye_r: [Double]?
    }

    public struct Arm: Decodable, Sendable {
        public var hinge: [Double]
        public var ear: [Double]
        public var half_px: Double
    }

    public struct Entry: Decodable, Sendable {
        public var build: Double?
        public var collar_lift: Double?
        public var cut: String?
        public var anchors: FaceAnchors?
        public var arm: Arm?
        public var rule: String?
        public var brim_line: [[Double]]?
        public var neckwear: Bool?
    }

    public struct Head: Decodable, Sendable {
        public var layer: String
        public var rule: String
        public var rarity: String
        public var source: String
    }

    public var canvas: [Int]
    public var scale: Double
    public var layers: [String: [Int]]
    public var entries: [String: Entry]
    public var outfits: [String: [String: String]]
    public var hair: [String: String?]
    public var head: [String: Head]
    public var faces: [String: String]?
    public var stand_in: [String: String]?

    public static func decode(_ data: Data) -> CharacterManifest? { try? JSONDecoder().decode(CharacterManifest.self, from: data) }

    public func has(_ layer: String) -> Bool { layers[layer] != nil }

    public func outfitLayer(_ outfit: String, cut: String) -> String? {
        guard let cuts = outfits[outfit], let name = cuts[cut] ?? cuts["both"] ?? cuts.values.sorted().first, has(name) else { return nil }
        return name
    }
}

public struct LayerBytes: Sendable {
    public var width: Int
    public var height: Int
    public var premultiplied: [UInt8]
    public init(width: Int, height: Int, premultiplied: [UInt8]) {
        self.width = width; self.height = height; self.premultiplied = premultiplied
    }
}

public protocol LayerSource {
    func bytes(_ name: String) -> LayerBytes?
}

public struct LayerLoader {
    public let manifest: CharacterManifest
    public let source: any LayerSource
    public let scale: Double
    public let width: Int
    public let height: Int

    public init(manifest: CharacterManifest, source: any LayerSource, scale: Double) {
        self.manifest = manifest
        self.source = source
        self.scale = scale
        width = Int((Double(manifest.canvas[0]) * scale).rounded())
        height = Int((Double(manifest.canvas[1]) * scale).rounded())
    }

    public func picture(_ name: String) -> Picture? {
        guard let box = manifest.layers[name], box.count == 4, let bytes = source.bytes(name),
              bytes.premultiplied.count >= bytes.width * bytes.height * 4 else { return nil }
        var out = Picture(width: width, height: height)
        let ratio = manifest.scale / scale
        let n = max(1, Int((ratio - 0.001).rounded(.up)))
        let left = Double(box[0]), top = Double(box[1])
        let x0 = max(0, Int((left * scale).rounded(.down))), y0 = max(0, Int((top * scale).rounded(.down)))
        let x1 = min(width, Int(((left + Double(bytes.width) / manifest.scale) * scale).rounded(.up)))
        let y1 = min(height, Int(((top + Double(bytes.height) / manifest.scale) * scale).rounded(.up)))
        if x1 <= x0 || y1 <= y0 { return out }
        let bw = bytes.width, bh = bytes.height
        bytes.premultiplied.withUnsafeBufferPointer { p in
            var sum = [Float](repeating: 0, count: 4)
            for y in y0..<y1 {
                for x in x0..<x1 {
                    sum[0] = 0; sum[1] = 0; sum[2] = 0; sum[3] = 0
                    for j in 0..<n {
                        let cy = (Double(y) + (Double(j) + 0.5) / Double(n)) / scale
                        let fy = Float((cy - top) * manifest.scale - 0.5)
                        let iy = Int(fy.rounded(.down)), dy = fy - Float(iy)
                        for i in 0..<n {
                            let cx = (Double(x) + (Double(i) + 0.5) / Double(n)) / scale
                            let fx = Float((cx - left) * manifest.scale - 0.5)
                            let ix = Int(fx.rounded(.down)), dx = fx - Float(ix)
                            for (ox, oy, w) in [(0, 0, (1 - dx) * (1 - dy)), (1, 0, dx * (1 - dy)), (0, 1, (1 - dx) * dy), (1, 1, dx * dy)] where w > 0.0001 {
                                let px = ix + ox, py = iy + oy
                                if px < 0 || py < 0 || px >= bw || py >= bh { continue }
                                let at = (py * bw + px) * 4
                                sum[0] += w * Float(p[at]); sum[1] += w * Float(p[at + 1]); sum[2] += w * Float(p[at + 2]); sum[3] += w * Float(p[at + 3])
                            }
                        }
                    }
                    if sum[3] <= 0 { continue }
                    let i = y * width + x
                    out.a[i] = sum[3] / (255 * Float(n * n))
                    out.r[i] = min(1, sum[0] / sum[3])
                    out.g[i] = min(1, sum[1] / sum[3])
                    out.b[i] = min(1, sum[2] / sum[3])
                }
            }
        }
        out.box = Box(x0, y0, x1, y1)
        return out
    }

    public func strip(_ name: String) -> Picture? {
        guard let bytes = source.bytes(name) else { return nil }
        var out = Picture(width: bytes.width, height: bytes.height)
        for i in 0..<(bytes.width * bytes.height) {
            let al = Float(bytes.premultiplied[i * 4 + 3])
            if al <= 0 { continue }
            out.r[i] = Float(bytes.premultiplied[i * 4]) / al
            out.g[i] = Float(bytes.premultiplied[i * 4 + 1]) / al
            out.b[i] = Float(bytes.premultiplied[i * 4 + 2]) / al
            out.a[i] = al / 255
        }
        out.box = out.full
        return out
    }
}
