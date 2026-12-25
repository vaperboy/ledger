import SwiftUI
#if canImport(UIKit)
import UIKit

enum ArtTone {
    struct Reading: Equatable, Sendable {
        var bounds: CGRect
        var low: Double
        var high: Double
    }

    private final class Book: @unchecked Sendable {
        let lock = NSLock()
        var pictures: [ArtSource: UIImage] = [:]
        var order: [ArtSource] = []
        var readings: [ArtSource: Reading] = [:]
        var crops: [ArtSource: UIImage] = [:]
    }

    private static let book = Book()
    private static let grid = 96

    static func picture(_ source: ArtSource) -> UIImage? {
        book.lock.lock()
        let hit: UIImage? = book.pictures[source]
        book.lock.unlock()
        if let hit { return hit }
        guard let image = ArtLoader.now(source, pixels: 768) else { return nil }
        book.lock.lock()
        if book.pictures[source] == nil { book.order.append(source) }
        book.pictures[source] = image
        while book.order.count > 24 { book.pictures[book.order.removeFirst()] = nil }
        book.lock.unlock()
        return image
    }

    static func reading(_ source: ArtSource) -> Reading? {
        book.lock.lock()
        let hit: Reading? = book.readings[source]
        book.lock.unlock()
        if let hit { return hit }
        guard let image = picture(source)?.cgImage, let found = measure(image) else { return nil }
        book.lock.lock()
        book.readings[source] = found
        book.lock.unlock()
        return found
    }

    static func cropped(_ source: ArtSource) -> UIImage? {
        book.lock.lock()
        let hit: UIImage? = book.crops[source]
        book.lock.unlock()
        if let hit { return hit }
        guard let found = reading(source), let image = picture(source)?.cgImage else { return nil }
        let w: CGFloat = CGFloat(image.width)
        let h: CGFloat = CGFloat(image.height)
        let box = CGRect(x: found.bounds.minX * w, y: found.bounds.minY * h, width: found.bounds.width * w, height: found.bounds.height * h)
        guard let cut = image.cropping(to: box.integral) else { return nil }
        let out = UIImage(cgImage: cut)
        book.lock.lock()
        book.crops[source] = out
        book.lock.unlock()
        return out
    }

    static func prepared(_ source: ArtSource) -> (reading: Reading, picture: UIImage)? {
        book.lock.lock()
        defer { book.lock.unlock() }
        guard let found = book.readings[source], let cut = book.crops[source] else { return nil }
        return (found, cut)
    }

    static func prepare(_ source: ArtSource) async {
        await Task.detached(priority: .userInitiated) { _ = cropped(source) }.value
    }

    private static func pixels(_ image: CGImage) -> [UInt8]? {
        var data = [UInt8](repeating: 0, count: grid * grid * 4)
        let drawn: Bool = data.withUnsafeMutableBytes { (raw: UnsafeMutableRawBufferPointer) -> Bool in
            guard let context = CGContext(data: raw.baseAddress, width: grid, height: grid, bitsPerComponent: 8, bytesPerRow: grid * 4,
                                          space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: grid, height: grid))
            return true
        }
        return drawn ? data : nil
    }

    private static func bounds(_ data: [UInt8]) -> (x0: Int, y0: Int, x1: Int, y1: Int)? {
        var x0 = grid
        var y0 = grid
        var x1 = -1
        var y1 = -1
        for y in 0..<grid {
            for x in 0..<grid where data[(y * grid + x) * 4 + 3] > 100 {
                x0 = min(x0, x)
                x1 = max(x1, x)
                y0 = min(y0, y)
                y1 = max(y1, y)
            }
        }
        return x1 < 0 ? nil : (x0, y0, x1 + 1, y1 + 1)
    }

    private static func measure(_ image: CGImage) -> Reading? {
        guard let data = pixels(image), let box = bounds(data) else { return nil }
        let width: Int = box.x1 - box.x0
        let height: Int = box.y1 - box.y0
        let ground: [Double] = [Double((LookContrast.ground >> 16) & 0xFF) / 255, Double((LookContrast.ground >> 8) & 0xFF) / 255, Double(LookContrast.ground & 0xFF) / 255]
        var values: [Double] = []
        for y in (box.y0 + height * 28 / 100)..<(box.y0 + height * 72 / 100) {
            for x in (box.x0 + width * 14 / 100)..<(box.x0 + width * 86 / 100) {
                let i: Int = (y * grid + x) * 4
                let rest: Double = 1 - Double(data[i + 3]) / 255
                let red: Double = Double(data[i]) / 255 + ground[0] * rest
                let green: Double = Double(data[i + 1]) / 255 + ground[1] * rest
                let blue: Double = Double(data[i + 2]) / 255 + ground[2] * rest
                values.append(LookContrast.luminance(red: min(1, red), green: min(1, green), blue: min(1, blue)))
            }
        }
        guard !values.isEmpty else { return nil }
        values.sort()
        let side: CGFloat = CGFloat(grid)
        let unit = CGRect(x: CGFloat(box.x0) / side, y: CGFloat(box.y0) / side, width: CGFloat(width) / side, height: CGFloat(height) / side)
        return Reading(bounds: unit, low: values[values.count / 20], high: values[values.count - 1 - values.count / 20])
    }
}
#endif
