import CoreGraphics
import Property
import UIKit

enum CityMapOverview {
    static let longest: CGFloat = 1600

    static func scale(for size: CGSize) -> CGFloat { min(1, longest / max(size.width, size.height, 1)) }

    static func draw(_ scene: CityMapScene) -> CGImage? {
        let scale: CGFloat = scale(for: scene.size)
        return picture(of: scene, rect: CGRect(origin: .zero, size: scene.size), zoom: scale, density: 1)?.cgImage
    }

    static func picture(of scene: CityMapScene, rect: CGRect, zoom: CGFloat, density: CGFloat) -> UIImage? {
        let size = CGSize(width: (rect.width * zoom).rounded(), height: (rect.height * zoom).rounded())
        guard size.width >= 1, size.height >= 1 else { return nil }
        let format = UIGraphicsImageRendererFormat()
        format.scale = density
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { (renderer: UIGraphicsImageRendererContext) in
            let context: CGContext = renderer.cgContext
            context.scaleBy(x: zoom, y: zoom)
            context.translateBy(x: -rect.minX, y: -rect.minY)
            CityMapPainter(scene: scene, zoom: zoom, clip: rect, density: density).draw(context)
        }
    }
}

enum CityMapLastView {
    static var version: String {
        let build: String = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "0"
        return "v\(CityTuning.bundled.rules.layoutVersion).b\(build)"
    }

    static func name(_ key: CityKey, version: String = CityMapLastView.version) -> String { "citymap-\(key.text).\(version).jpg" }

    static var folder: URL? { FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first }

    static func save(_ image: UIImage, key: CityKey, in folder: URL? = CityMapLastView.folder) {
        guard let folder, let data = image.jpegData(compressionQuality: 0.8) else { return }
        try? data.write(to: folder.appendingPathComponent(name(key)), options: .atomic)
    }

    static func load(_ key: CityKey, in folder: URL? = CityMapLastView.folder) -> UIImage? {
        guard let folder, let image = ArtLoader.decode(folder.appendingPathComponent(name(key)), maxPixel: 3000) else { return nil }
        return UIImage(cgImage: image)
    }
}
