import Foundation
import CoreGraphics
import ImageIO

struct ArtSprite: Decodable, Equatable, Sendable {
    var name: String
    var w: Double
    var h: Double
    var anchor: [Double]
    var storey: Double?
    var cut: Double?
    var floors: Int?
    var min: Int?
    var max: Int?
    var cells: Int?

    var anchorX: Double { anchor.first ?? w / 2 }
    var anchorY: Double { anchor.last ?? h }

    func covers(_ count: Int) -> Bool { (min ?? count)...Swift.max(max ?? count, min ?? count) ~= count }

    func added(_ count: Int) -> Int {
        guard let floors, storey != nil, cut != nil else { return 0 }
        let held: Int = Swift.min(Swift.max(count, min ?? count), Swift.max(max ?? count, min ?? count))
        return Swift.max(held - floors, -1)
    }
}

struct ArtShape: Equatable, Sendable {
    var name: String
    var floors: Int
    var width: Double
    var height: Double
    var anchorX: Double
    var anchorY: Double
    var cells: Int = 1
}

struct ArtCatalogue: Decodable, Sendable {
    var trades: [String: String]
    var sprites: [ArtSprite]

    static let bundled: ArtCatalogue = {
        guard let root = Bundle.main.resourcePath,
              let data = try? Data(contentsOf: URL(fileURLWithPath: root + "/Content/sprites.json")),
              let found = try? JSONDecoder().decode(ArtCatalogue.self, from: data) else { return ArtCatalogue(trades: [:], sprites: []) }
        return found
    }()
}

struct BuildingArtIndex: Sendable {
    static let footprint: Double = 256
    static let stages = 4

    let trades: [String: String]
    private let named: [String: ArtSprite]
    private let looks: [String: [ArtSprite]]

    static let bundled = BuildingArtIndex(.bundled)

    init(_ catalogue: ArtCatalogue) {
        trades = catalogue.trades
        named = Dictionary(catalogue.sprites.map { ($0.name, $0) }, uniquingKeysWith: { first, _ in first })
        var found: [String: [ArtSprite]] = [:]
        for sprite in catalogue.sprites where sprite.floors != nil {
            let parts = sprite.name.split(separator: ".")
            guard parts.count == 4 else { continue }
            found["\(parts[1]).\(parts[2])", default: []].append(sprite)
        }
        looks = found.mapValues { $0.sorted { $0.name < $1.name } }
    }

    func sprite(_ name: String) -> ArtSprite? { named[name] }

    func company(trade: String?) -> ArtSprite? { trade.flatMap { trades[$0] }.flatMap { named[$0] } }

    func house(country: String, style: String, floors: Int, seed: Int) -> ArtSprite? {
        guard let all = looks["\(country).\(style)"], !all.isEmpty else { return nil }
        let covering: [ArtSprite] = all.filter { $0.covers(floors) }
        let pool: [ArtSprite] = covering.isEmpty ? all : covering
        let distance: (ArtSprite) -> Int = { abs(floors - ($0.floors ?? floors)) }
        let best: Int = pool.map(distance).min() ?? 0
        let near: [ArtSprite] = pool.filter { distance($0) <= best + 1 }
        return near[abs(seed) % near.count]
    }

    func site(progress: Double) -> ArtSprite? {
        named["building.site.\(Swift.min(Swift.max(Int(progress * Double(Self.stages)) + 1, 1), Self.stages))"]
    }

    func shape(_ sprite: ArtSprite, floors: Int) -> ArtShape {
        let extra: Double = Double(Swift.max(sprite.added(floors), 0)) * (sprite.storey ?? 0)
        return ArtShape(name: sprite.name, floors: floors, width: sprite.w, height: sprite.h + extra, anchorX: sprite.anchorX, anchorY: sprite.anchorY + extra, cells: sprite.cells ?? 1)
    }
}

enum ArtStacker {
    static func stacked(_ image: CGImage, sprite: ArtSprite, floors: Int) -> CGImage? {
        let count: Int = sprite.added(floors)
        guard count != 0, let cut = sprite.cut, let storey = sprite.storey, sprite.w > 0 else { return image }
        let scale: Double = Double(image.width) / sprite.w
        let width: Double = Double(image.width), height: Double = Double(image.height)
        let step: Double = storey * scale, middle: Double = sprite.anchorX * scale, line: Double = cut * scale
        let tall: Double = height + Double(Swift.max(count, 0)) * step
        guard let context = CGContext(data: nil, width: image.width, height: Int(tall.rounded(.up)), bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.translateBy(x: 0, y: CGFloat(context.height))
        context.scaleBy(x: 1, y: -1)
        let lift: Double = Double(Swift.max(count, 0)) * step
        func chevron(_ offset: Double) -> [CGPoint] {
            [CGPoint(x: 0, y: line + offset - middle * 0.5), CGPoint(x: middle, y: line + offset),
             CGPoint(x: width, y: line + offset - (width - middle) * 0.5)]
        }
        func lay(_ outline: [CGPoint], shift: Double) {
            context.saveGState()
            context.translateBy(x: 0, y: CGFloat(shift))
            context.beginPath()
            context.addLines(between: outline)
            context.closePath()
            context.clip()
            context.translateBy(x: 0, y: CGFloat(height))
            context.scaleBy(x: 1, y: -1)
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            context.restoreGState()
        }
        let below: [CGPoint] = chevron(0) + [CGPoint(x: width, y: height), CGPoint(x: 0, y: height)]
        if count < 0 {
            lay(below, shift: 0)
            lay(chevron(-step + 1) + [CGPoint(x: width, y: -height), CGPoint(x: 0, y: -height)], shift: step)
        } else {
            lay(below, shift: lift)
            let band: [CGPoint] = chevron(1) + chevron(-step - 1).reversed()
            for j in 0..<count { lay(band, shift: lift - Double(j) * step) }
            lay(chevron(1) + [CGPoint(x: width, y: -height), CGPoint(x: 0, y: -height)], shift: 0)
        }
        return context.makeImage()
    }
}

#if canImport(UIKit)
final class SpriteShelf: @unchecked Sendable {
    static let shared = SpriteShelf()

    private final class Held {
        let image: CGImage
        init(_ image: CGImage) { self.image = image }
    }

    private let pictures: NSCache<NSString, Held> = {
        let cache = NSCache<NSString, Held>()
        cache.totalCostLimit = 96 * 1024 * 1024
        return cache
    }()

    func image(_ name: String, floors: Int, pixels: Int) -> CGImage? {
        var bucket = 64
        while bucket < pixels && bucket < 2048 { bucket *= 2 }
        let key = "\(name)|\(floors)|\(bucket)" as NSString
        if let held = pictures.object(forKey: key) { return held.image }
        guard let url = ArtIndex.url(name), let decoded = ArtLoader.decode(url, maxPixel: bucket) else { return nil }
        let made: CGImage
        if let sprite = BuildingArtIndex.bundled.sprite(name), let tall = ArtStacker.stacked(decoded, sprite: sprite, floors: floors) {
            made = tall
        } else {
            made = decoded
        }
        pictures.setObject(Held(made), forKey: key, cost: made.bytesPerRow * made.height)
        return made
    }
}
#endif
