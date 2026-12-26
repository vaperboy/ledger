import SwiftUI
import Simulation
import CharacterArt
#if canImport(UIKit)
import UIKit
#endif

enum CharacterLibrary {
    static let folder: URL? = Bundle.main.resourceURL?.appendingPathComponent("Content/art/character", isDirectory: true)

    static let manifest: CharacterManifest? = folder
        .flatMap { try? Data(contentsOf: $0.appendingPathComponent("characters.json")) }
        .flatMap { CharacterManifest.decode($0) }

    static func isDrawn(_ itemID: String) -> Bool { !itemID.hasPrefix("outfit.") || manifest?.isDrawn(itemID) != false }

    static func cut(face: Int) -> String {
        guard let manifest else { return "m" }
        return manifest.entries[manifest.person(face: face) + ".calm"]?.cut ?? "m"
    }

    static func recipe(_ look: AvatarLook, mood: OwnerMood = .calm) -> CharacterRecipe? {
        guard let manifest else { return nil }
        var recipe = CharacterRecipe(person: manifest.person(face: look.face), mood: CharacterMood(rawValue: mood.rawValue) ?? .calm,
                                     outfit: manifest.drawnOutfit("outfit." + look.outfit).key, hair: manifest.hairLayer(look.hair),
                                     hairColour: CharacterManifest.hairColour(look.hairColour))
        for item in look.wear.compactMap({ HeadWear.item($0) }) {
            let layer: String? = manifest.head[item.id]?.layer
            switch item.slot {
            case .beard: recipe.beard = cut(face: look.face) == "m"
            case .glasses: recipe.glasses = layer
            case .hat: recipe.hat = layer
            case .mask: recipe.mask = layer
            case .scarf: recipe.scarf = layer
            case .neck: recipe.neck = layer
            }
        }
        return recipe
    }
}

#if canImport(UIKit)
private struct BundleLayerSource: LayerSource {
    private final class Box { let value: LayerBytes; init(_ value: LayerBytes) { self.value = value } }
    nonisolated(unsafe) private static let cache: NSCache<NSString, Box> = {
        let cache = NSCache<NSString, Box>()
        cache.totalCostLimit = 24 * 1024 * 1024
        return cache
    }()

    func bytes(_ name: String) -> LayerBytes? {
        if let hit = Self.cache.object(forKey: name as NSString) { return hit.value }
        guard let url = CharacterLibrary.folder?.appendingPathComponent(name + ".webp"),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        let width = image.width, height = image.height
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let drawn: Bool = pixels.withUnsafeMutableBytes { raw -> Bool in
            guard let context = CharacterPictures.context(raw.baseAddress, width, height) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard drawn else { return nil }
        let value = LayerBytes(width: width, height: height, premultiplied: pixels)
        Self.cache.setObject(Box(value), forKey: name as NSString, cost: pixels.count)
        return value
    }
}

enum CharacterPictures {
    private static let space = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
    private static let queue: OperationQueue = {
        let queue = OperationQueue()
        queue.maxConcurrentOperationCount = 2
        queue.qualityOfService = .userInitiated
        return queue
    }()
    private static let headSide: CGFloat = 620
    private static let headTop: CGFloat = 150
    private static let headCentre: CGFloat = 522

    static func context(_ data: UnsafeMutableRawPointer?, _ width: Int, _ height: Int) -> CGContext? {
        CGContext(data: data, width: width, height: height, bitsPerComponent: 8, bytesPerRow: data == nil ? 0 : width * 4, space: space,
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    }

    static func composeScale(_ needed: CGFloat) -> Double { needed <= 0.25 ? 0.25 : (needed <= 0.5 ? 0.5 : 0.75) }

    static func composed(_ recipe: CharacterRecipe, scale: Double) -> UIImage? {
        let key = "character|\(recipe)|\(scale)"
        if let hit = ArtLoader.shared.cached(key: key) { return hit }
        guard let manifest = CharacterLibrary.manifest else { return nil }
        let state = Perf.begin(.avatarFlatten)
        defer { Perf.end(.avatarFlatten, state) }
        guard let picture = CharacterComposer(manifest: manifest, source: BundleLayerSource(), scale: scale).compose(recipe),
              let provider = CGDataProvider(data: Data(picture.rgba8()) as CFData),
              let image = CGImage(width: picture.width, height: picture.height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: picture.width * 4,
                                  space: space, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue), provider: provider,
                                  decode: nil, shouldInterpolate: true, intent: .defaultIntent) else { return nil }
        let result = UIImage(cgImage: image)
        ArtLoader.shared.store(result, key: key)
        return result
    }

    static func body(_ recipe: CharacterRecipe, pixelWidth: Int, scale: CGFloat) -> UIImage? {
        guard pixelWidth > 0, let manifest = CharacterLibrary.manifest,
              let full = composed(recipe, scale: composeScale(CGFloat(pixelWidth) / CGFloat(manifest.canvas[0])))?.cgImage else { return nil }
        let height = Int((CGFloat(pixelWidth) * AvatarArt.aspect).rounded())
        guard let context = context(nil, pixelWidth, height) else { return nil }
        context.interpolationQuality = .high
        context.draw(full, in: CGRect(x: 0, y: 0, width: pixelWidth, height: height))
        return context.makeImage().map { UIImage(cgImage: $0, scale: scale, orientation: .up) }
    }

    static func head(_ recipe: CharacterRecipe, pixels: Int, scale: CGFloat, backdrop: CGColor) -> UIImage? {
        let composeAt = composeScale(CGFloat(pixels) / headSide)
        guard pixels > 0, let full = composed(recipe, scale: composeAt)?.cgImage else { return nil }
        let s = CGFloat(composeAt)
        var side = headSide, top = headTop
        if recipe.hat != nil {
            side = headSide + 70
            top = headTop - 70
        }
        let crop = CGRect(x: (headCentre - side / 2) * s, y: top * s, width: side * s, height: side * s).integral
        guard let cut = full.cropping(to: crop), let context = context(nil, pixels, pixels) else { return nil }
        let square = CGRect(x: 0, y: 0, width: pixels, height: pixels)
        context.interpolationQuality = .high
        context.setFillColor(backdrop)
        context.fillEllipse(in: square)
        context.addEllipse(in: square)
        context.clip()
        context.draw(cut, in: square)
        return context.makeImage().map { UIImage(cgImage: $0, scale: scale, orientation: .up) }
    }

    static func render(key: String, _ make: @escaping @Sendable () -> UIImage?) async -> UIImage? {
        if let hit = ArtLoader.shared.cached(key: key) { return hit }
        return await withCheckedContinuation { (continuation: CheckedContinuation<UIImage?, Never>) in
            queue.addOperation {
                if let hit = ArtLoader.shared.cached(key: key) {
                    continuation.resume(returning: hit)
                    return
                }
                let result = make()
                if let result { ArtLoader.shared.store(result, key: key) }
                continuation.resume(returning: result)
            }
        }
    }
}
#endif
