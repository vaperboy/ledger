import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

struct ArtSprite: Decodable, Equatable, Sendable {
    var name: String
    var w: Double
    var h: Double
    var anchor: [Double]

    var anchorX: Double { anchor.first ?? w / 2 }
    var anchorY: Double { anchor.last ?? h }
}

struct SpriteCatalogue: Decodable, Sendable {
    var sprites: [ArtSprite]

    static let bundled: SpriteCatalogue = {
        guard let root = Bundle.main.resourcePath,
              let data = try? Data(contentsOf: URL(fileURLWithPath: root + "/Content/sprites.json")),
              let found = try? JSONDecoder().decode(SpriteCatalogue.self, from: data) else { return SpriteCatalogue(sprites: []) }
        return found
    }()
}

struct BuildingArtIndex: Sendable {
    static let footprint: Double = 256
    static let stages = 4
    static let pointsPerPixel: Double = 0.86 * 44 / footprint

    private let named: [String: ArtSprite]

    static let bundled = BuildingArtIndex(.bundled)

    init(_ catalogue: SpriteCatalogue) {
        named = Dictionary(catalogue.sprites.map { ($0.name, $0) }, uniquingKeysWith: { first, _ in first })
    }

    func sprite(_ name: String) -> ArtSprite? { named[name] }

    func site(progress: Double) -> ArtSprite? {
        named["building.site.\(Swift.min(Swift.max(Int(progress * Double(Self.stages)) + 1, 1), Self.stages))"]
    }

    func shape(_ sprite: ArtSprite, side: Int = 1) -> ArtShape {
        ArtShape(name: sprite.name, floors: 0, width: sprite.w, height: sprite.h, anchorX: sprite.anchorX, anchorY: sprite.anchorY,
                 scale: Self.pointsPerPixel * Double(Swift.max(side, 1)))
    }
}

#if canImport(UIKit)
final class SpriteShelf: @unchecked Sendable {
    static let shared = SpriteShelf()

    private final class Held {
        let image: CGImage
        init(_ image: CGImage) { self.image = image }
    }

    private static func cache(megabytes: Int) -> NSCache<NSString, Held> {
        let cache = NSCache<NSString, Held>()
        cache.totalCostLimit = megabytes * 1024 * 1024
        return cache
    }

    private let pictures = SpriteShelf.cache(megabytes: 96)
    private let tiles = SpriteShelf.cache(megabytes: 32)

    static let sharpest: Double = 2.5

    static func share(bucket: Int, longest: Double) -> Double { min(sharpest, Double(bucket) / max(longest, 1)) }

    static func snapped(x: Double, y: Double, width: Double, height: Double, share: Double) -> CGRect {
        let left: Double = (x * share).rounded(.down) / share
        let top: Double = (y * share).rounded(.down) / share
        let right: Double = ((x + width) * share).rounded(.up) / share
        let bottom: Double = ((y + height) * share).rounded(.up) / share
        return CGRect(x: left, y: top, width: right - left, height: bottom - top)
    }

    private static func bucket(_ pixels: Int) -> Int {
        var bucket = 32
        while bucket < pixels && bucket < 2048 { bucket *= 2 }
        return bucket
    }

    private func keep(_ image: CGImage, in cache: NSCache<NSString, Held>, key: NSString) -> CGImage {
        cache.setObject(Held(image), forKey: key, cost: image.bytesPerRow * image.height)
        return image
    }

    func image(_ name: String, pixels: Int) -> CGImage? {
        let bucket = Self.bucket(pixels)
        let key = "\(name)|\(bucket)" as NSString
        if let held = pictures.object(forKey: key) { return held.image }
        guard let url = ArtIndex.url(name), let decoded = ArtLoader.decode(url, maxPixel: bucket) else { return nil }
        return keep(decoded, in: pictures, key: key)
    }

    func tile(_ file: String) -> CGImage? {
        let key = file as NSString
        if let held = tiles.object(forKey: key) { return held.image }
        let url = URL(fileURLWithPath: TileSet.folder + "/" + file)
        guard let decoded = ArtLoader.decode(url, maxPixel: 1024) else { return nil }
        return keep(decoded, in: tiles, key: key)
    }

    func image(_ art: ArtShape, pixels: Int) -> CGImage? {
        if art.wear > 0 {
            var fresh = art
            fresh.wear = 0
            let key = "\(art.name)|wear\(art.wear)|\(Self.bucket(pixels))" as NSString
            if let held = pictures.object(forKey: key) { return held.image }
            return image(fresh, pixels: pixels).flatMap { worn($0, by: art.wear) }.map { keep($0, in: pictures, key: key) }
        }
        if art.parts.isEmpty { return image(art.name, pixels: pixels) }
        let longest: Double = max(art.width, art.height, 1)
        let bucket = Self.bucket(pixels)
        let key = "\(art.name)|\(bucket)" as NSString
        if let held = pictures.object(forKey: key) { return held.image }
        return bake(art, share: Self.share(bucket: bucket, longest: longest)).map { keep($0, in: pictures, key: key) }
    }

    func held(_ art: ArtShape, pixels: Int) -> CGImage? {
        let size: Int = Self.bucket(pixels)
        let key: String = art.wear > 0 ? "\(art.name)|wear\(art.wear)|\(size)" : "\(art.name)|\(size)"
        return pictures.object(forKey: key as NSString)?.image
    }

    private func worn(_ image: CGImage, by amount: Double) -> CGImage? {
        let box = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        guard let context = Self.canvas(width: Double(image.width), height: Double(image.height)) else { return nil }
        context.draw(image, in: box)
        context.clip(to: box, mask: image)
        context.setBlendMode(.saturation)
        context.setFillColor(CGColor(srgbRed: 0.5, green: 0.5, blue: 0.5, alpha: 0.85 * amount))
        context.fill(box)
        context.setBlendMode(.multiply)
        context.setFillColor(CGColor(srgbRed: 0.62, green: 0.56, blue: 0.48, alpha: 0.6 * amount))
        context.fill(box)
        return context.makeImage()
    }

    private static func canvas(width: Double, height: Double) -> CGContext? {
        CGContext(data: nil, width: max(1, Int(width.rounded(.up))), height: max(1, Int(height.rounded(.up))), bitsPerComponent: 8, bytesPerRow: 0,
                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    }

    private func bake(_ art: ArtShape, share: Double) -> CGImage? {
        guard let context = Self.canvas(width: art.width * share, height: art.height * share) else { return nil }
        context.translateBy(x: 0, y: CGFloat(context.height))
        context.scaleBy(x: CGFloat(share), y: -CGFloat(share))
        context.interpolationQuality = .high
        for part in art.parts {
            if let sheen = part.sheen {
                shine(sheen, context)
                continue
            }
            guard var image = tile(part.file) else { continue }
            if let mask = part.mask, let tint = part.tint, let painted = tinted(image, mask: mask, tint: tint) { image = painted }
            let box: CGRect = Self.snapped(x: part.x, y: part.y, width: part.width, height: part.height, share: share)
            context.saveGState()
            context.translateBy(x: part.flipped ? box.maxX : box.minX, y: box.maxY)
            context.scaleBy(x: part.flipped ? -1 : 1, y: -1)
            context.draw(image, in: CGRect(x: 0, y: 0, width: box.width, height: box.height))
            context.restoreGState()
        }
        return context.makeImage()
    }

    private func tinted(_ image: CGImage, mask: String, tint: UInt32) -> CGImage? {
        let box = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        guard let cover = tile(mask), let layer = Self.canvas(width: Double(image.width), height: Double(image.height)),
              let out = Self.canvas(width: Double(image.width), height: Double(image.height)) else { return nil }
        layer.draw(cover, in: box)
        layer.setBlendMode(.sourceIn)
        layer.setFillColor(CGColor(srgbRed: CGFloat((tint >> 16) & 0xFF) / 255, green: CGFloat((tint >> 8) & 0xFF) / 255,
                                   blue: CGFloat(tint & 0xFF) / 255, alpha: 1))
        layer.fill(box)
        guard let paint = layer.makeImage() else { return nil }
        out.draw(image, in: box)
        out.setBlendMode(.multiply)
        out.draw(paint, in: box)
        return out.makeImage()
    }

    private func shine(_ sheen: ArtSheen, _ context: CGContext) {
        let steps = 12
        var colours: [CGColor] = []
        var places: [CGFloat] = []
        let height: Double = sheen.to - sheen.from
        guard height > 0, sheen.total > 0 else { return }
        for step in 0...steps {
            let v: Double = sheen.from + height * Double(step) / Double(steps)
            let share: Double = min(max(v / sheen.total, 0), 1)
            let off: Double = (share - sheen.centre) / sheen.spread
            let light: Double = sheen.top * pow(share, sheen.power) + sheen.band * exp(-off * off)
            let strength: Double = light * (sheen.left ? 1 : 0.75)
            if share < 0.08 {
                colours.append(CGColor(srgbRed: 0, green: 0, blue: 0, alpha: CGFloat(sheen.shade * (1 - share / 0.08))))
            } else {
                colours.append(CGColor(srgbRed: 0.9, green: 0.95, blue: 1, alpha: CGFloat(strength)))
            }
            places.append(CGFloat(step) / CGFloat(steps))
        }
        guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colours as CFArray, locations: places) else { return }
        context.saveGState()
        context.concatenate(CGAffineTransform(a: sheen.left ? -1 : 1, b: -0.5, c: 0, d: -1, tx: CGFloat(sheen.x), ty: CGFloat(sheen.y)))
        context.clip(to: CGRect(x: 0, y: sheen.from, width: sheen.width, height: height))
        context.drawLinearGradient(gradient, start: CGPoint(x: 0, y: sheen.from), end: CGPoint(x: 0, y: sheen.to), options: [])
        context.restoreGState()
    }
}
#endif
