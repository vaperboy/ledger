import SwiftUI
#if canImport(UIKit)
import UIKit

struct AvatarPlan: Hashable, Sendable {
    var outfitBack: URL?
    var hairBack: URL?
    var base: URL?
    var face: URL
    var faceFades: Bool
    var body: URL
    var hairFront: URL
    var tint: Color.Resolved

    static func make(_ look: AvatarLook, in env: EnvironmentValues) -> AvatarPlan? {
        guard let outfit = AvatarParts.outfit(look.outfit) ?? AvatarParts.outfits.first,
              let face = AvatarParts.face(look.face) ?? AvatarParts.faces.first else { return nil }
        let hairKey = AvatarParts.hair(look.hair)?.id ?? "short"
        let names: [String] = [
            "avatar.face.\(face.id)", "avatar.body.\(outfit.id)", "avatar.hair.\(hairKey)",
            "avatar.body.\(outfit.id).back", "avatar.hair.\(hairKey).back",
            "avatar.base.\(face.tone)\(face.variant >= 2 ? ".f" : ".m")",
        ]
        if names.contains(where: { ArtCatalogue.has($0) }) { return nil }
        guard let faceURL = ArtIndex.url(names[0]), let bodyURL = ArtIndex.url(names[1]), let frontURL = ArtIndex.url(names[2]) else { return nil }
        let base = ArtIndex.url(names[5])
        return AvatarPlan(outfitBack: ArtIndex.url(names[3]), hairBack: ArtIndex.url(names[4]), base: base, face: faceURL,
                          faceFades: base != nil, body: bodyURL, hairFront: frontURL,
                          tint: AvatarParts.hairColour(look.hairColour).resolve(in: env))
    }
}

enum AvatarComposer {
    private static let inked = NSCache<NSURL, NSNumber>()
    private static let space = CGColorSpaceCreateDeviceRGB()

    static func hasInk(_ image: CGImage, url: URL) -> Bool {
        if let known = inked.object(forKey: url as NSURL) { return known.boolValue }
        let side = 32
        var drawn = 0
        if let ctx = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4, space: space,
                               bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) {
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
            if let raw = ctx.data {
                let px = raw.assumingMemoryBound(to: UInt8.self)
                for i in 0..<(side * side) where px[i * 4 + 3] > 40 { drawn += 1 }
            }
        }
        let ok = drawn >= 20
        inked.setObject(NSNumber(value: ok), forKey: url as NSURL)
        return ok
    }

    private static func context(_ width: Int, _ height: Int) -> CGContext? {
        CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    }

    private static func tinted(_ layer: CGImage, tint: CGColor, width: Int, height: Int) -> CGImage? {
        guard let ctx = context(width, height) else { return nil }
        let rect = CGRect(x: 0, y: 0, width: width, height: height)
        ctx.draw(layer, in: rect)
        ctx.setBlendMode(.multiply)
        ctx.setFillColor(tint)
        ctx.fill(rect)
        ctx.setBlendMode(.destinationIn)
        ctx.draw(layer, in: rect)
        return ctx.makeImage()
    }

    private static func fadeMask(height: Int) -> CGImage? {
        let h = CGFloat(height)
        let start = h * AvatarArt.faceFade.0
        let end = h * AvatarArt.faceFade.1
        var rows = [UInt8](repeating: 0, count: height)
        for r in 0..<height {
            let y = CGFloat(r) + 0.5
            let v: CGFloat = y <= start ? 1 : (y >= end ? 0 : 1 - (y - start) / (end - start))
            rows[r] = UInt8((v * 255).rounded())
        }
        guard let provider = CGDataProvider(data: Data(rows) as CFData) else { return nil }
        return CGImage(width: 1, height: height, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: 1, space: CGColorSpaceCreateDeviceGray(),
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue), provider: provider, decode: nil,
                       shouldInterpolate: true, intent: .defaultIntent)
    }

    static func body(_ plan: AvatarPlan, pixelWidth: Int) -> CGImage? {
        let state = Perf.begin(.avatarFlatten)
        defer { Perf.end(.avatarFlatten, state) }
        let w = pixelWidth
        let h = Int((CGFloat(w) * AvatarArt.aspect).rounded())
        guard w > 0, let ctx = context(w, h) else { return nil }
        let rect = CGRect(x: 0, y: 0, width: w, height: h)
        let tint = plan.tint.cgColor

        let dropped: CGRect = rect.offsetBy(dx: 0, dy: -CGFloat(h) * AvatarArt.bodyDrop)

        func clothes(_ url: URL?) {
            guard let url, let layer = ArtLoader.decode(url, maxPixel: h) else { return }
            ctx.draw(layer, in: dropped)
        }
        func hair(_ url: URL?) {
            guard let url, let layer = ArtLoader.decode(url, maxPixel: h), hasInk(layer, url: url),
                  let colored = tinted(layer, tint: tint, width: w, height: h) else { return }
            ctx.draw(colored, in: rect)
        }

        clothes(plan.outfitBack)
        hair(plan.hairBack)
        clothes(plan.base)
        if let face = ArtLoader.decode(plan.face, maxPixel: h) {
            if plan.faceFades, let mask = fadeMask(height: h) {
                ctx.saveGState()
                ctx.clip(to: rect, mask: mask)
                ctx.draw(face, in: rect)
                ctx.restoreGState()
            } else {
                ctx.draw(face, in: rect)
            }
        }
        clothes(plan.body)
        hair(plan.hairFront)
        return ctx.makeImage()
    }

    static func head(_ plan: AvatarPlan, pointSize: CGFloat, scale: CGFloat, backdrop: Color.Resolved) -> CGImage? {
        let s = pointSize * scale
        let p = Int(s.rounded())
        let bodyWidth = Int((1.6 * s).rounded())
        guard p > 0, let art = body(plan, pixelWidth: bodyWidth), let ctx = context(p, p) else { return nil }
        let square = CGRect(x: 0, y: 0, width: p, height: p)
        ctx.setFillColor(backdrop.cgColor)
        ctx.fillEllipse(in: square)
        ctx.addEllipse(in: square)
        ctx.clip()
        let bodyHeight = CGFloat(art.height)
        ctx.draw(art, in: CGRect(x: -0.3 * s, y: CGFloat(p) + 0.22 * s - bodyHeight, width: CGFloat(art.width), height: bodyHeight))
        return ctx.makeImage()
    }
}
#endif
