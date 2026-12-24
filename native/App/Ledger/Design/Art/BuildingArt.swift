import Foundation
import CoreGraphics
import ImageIO

enum BuildingArt {
    static let standIns: [String: String] = [
        "redbrick": "brick", "victorian": "brick", "georgian": "brick", "georgianie": "brick", "redbrickca": "brick",
        "mainstreet": "brick", "brownstone": "brick", "mudejar": "brick", "villa": "brick", "dkbrick": "brick",
    ]
    private static let tallest = 40

    static func trade(_ type: String) -> String { "building.trade." + type }

    static func name(style: String?, floors: Int, trade type: String?, has: (String) -> Bool) -> String? {
        if let type, has(trade(type)) { return trade(type) }
        guard let style else { return nil }
        for family in [style, standIns[style]].compactMap({ $0 }) {
            let heights: [Int] = (1...tallest).filter { has("building.\(family).\($0)") }
            if let nearest = heights.min(by: { (abs($0 - floors), $0) < (abs($1 - floors), $1) }) { return "building.\(family).\(nearest)" }
        }
        return nil
    }
}

#if canImport(UIKit)
extension BuildingArt {
    static func name(style: String?, floors: Int, trade: String?) -> String? {
        name(style: style, floors: floors, trade: trade, has: { ArtIndex.has($0) })
    }
}

final class SpriteShelf: @unchecked Sendable {
    static let shared = SpriteShelf()

    private let lock = NSLock()
    private var shapes: [String: Double] = [:]
    private var pictures: [String: CGImage] = [:]

    func aspect(_ name: String) -> Double? {
        lock.lock()
        let known: Double? = shapes[name]
        lock.unlock()
        if let known { return known }
        guard let url = ArtIndex.url(name), let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let facts = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = facts[kCGImagePropertyPixelWidth] as? Double, let height = facts[kCGImagePropertyPixelHeight] as? Double, width > 0 else { return nil }
        lock.lock()
        shapes[name] = height / width
        lock.unlock()
        return height / width
    }

    func image(_ name: String, pixels: Int) -> CGImage? {
        var bucket = 64
        while bucket < pixels && bucket < 2048 { bucket *= 2 }
        let key = "\(name)|\(bucket)"
        lock.lock()
        let held: CGImage? = pictures[key]
        lock.unlock()
        if let held { return held }
        guard let url = ArtIndex.url(name), let made = ArtLoader.decode(url, maxPixel: bucket) else { return nil }
        lock.lock()
        pictures[key] = made
        lock.unlock()
        return made
    }
}
#endif
