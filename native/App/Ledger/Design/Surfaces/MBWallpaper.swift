import SwiftUI
import Simulation
#if canImport(UIKit)
import UIKit

struct MBWallpaper: View {
    enum Dim: Hashable {
        case flat(Double)
        case company
    }

    let reward: SeasonReward
    let dim: Dim
    let size: CGSize

    @Environment(\.displayScale) private var scale
    @State private var baked: UIImage?

    static func source(for reward: SeasonReward) -> ArtSource? {
        if let tall = CosmeticArt.tallSource(reward) { return tall }
        return CosmeticArt.source(reward)
    }

    private var key: String { "wallpaper|\(reward.id)|\(Int(size.width))x\(Int(size.height))@\(Int(scale))|\(dim)" }

    var body: some View {
        ZStack {
            if let image = baked ?? ArtLoader.shared.cached(key: key), let cg = image.cgImage {
                Image(decorative: cg, scale: image.scale).resizable().frame(width: size.width, height: size.height)
            } else {
                MB.ground
            }
        }
        .frame(width: size.width, height: size.height)
        .task(id: key) {
            guard baked == nil, ArtLoader.shared.cached(key: key) == nil else { return }
            baked = await bake()
        }
    }

    private func bake() async -> UIImage? {
        guard let source = Self.source(for: reward), size.width > 1, size.height > 1 else { return nil }
        let pixels = ArtLoader.bucket(points: size, scale: scale)
        guard let art = await ArtLoader.shared.image(source, pixels: pixels, scale: scale) else { return nil }
        let size = self.size
        let scale = self.scale
        let dim = self.dim
        return await ArtLoader.shared.render(key: key) { Self.draw(art: art, size: size, scale: scale, dim: dim) }
    }

    private static func draw(art: UIImage, size: CGSize, scale: CGFloat, dim: Dim) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.opaque = true
        let ground = UIColor(hex: 0x0B0A09, alpha: 1)
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            let cg = context.cgContext
            ground.setFill()
            cg.fill(CGRect(origin: .zero, size: size))
            let fit = max(size.width / art.size.width, size.height / art.size.height)
            let drawn = CGSize(width: art.size.width * fit, height: art.size.height * fit)
            cg.interpolationQuality = .high
            art.draw(in: CGRect(x: (size.width - drawn.width) / 2, y: (size.height - drawn.height) / 2, width: drawn.width, height: drawn.height))
            switch dim {
            case .flat(let strength):
                ground.withAlphaComponent(strength).setFill()
                cg.fill(CGRect(origin: .zero, size: size))
            case .company:
                let colors = [ground.withAlphaComponent(0.18).cgColor, ground.withAlphaComponent(0.34).cgColor, ground.withAlphaComponent(0.62).cgColor]
                guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: [0, 0.45, 1]) else { return }
                cg.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: size.height), options: [])
            }
        }
    }
}
#endif
