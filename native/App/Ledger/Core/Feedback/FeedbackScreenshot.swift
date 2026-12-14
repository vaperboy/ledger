import Foundation
import UIKit

enum FeedbackScreenshot {
    static let longestEdge: CGFloat = 1280
    static let quality: CGFloat = 0.7
    static let smallerQuality: CGFloat = 0.45
    static let byteLimit = 580_000

    static func targetSize(for pixels: CGSize) -> CGSize {
        let longest: CGFloat = max(pixels.width, pixels.height)
        guard longest > longestEdge else { return pixels }
        let factor: CGFloat = longestEdge / longest
        return CGSize(width: (pixels.width * factor).rounded(), height: (pixels.height * factor).rounded())
    }

    static func jpeg(_ image: UIImage) -> Data? {
        guard let first = image.jpegData(compressionQuality: quality) else { return nil }
        if first.count <= byteLimit { return first }
        guard let second = image.jpegData(compressionQuality: smallerQuality), second.count <= byteLimit else { return nil }
        return second
    }

    static func encode(_ image: UIImage) -> Data? {
        let pixels = CGSize(width: image.size.width * image.scale, height: image.size.height * image.scale)
        let target: CGSize = targetSize(for: pixels)
        if target == pixels, image.scale == 1 { return jpeg(image) }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let resized: UIImage = UIGraphicsImageRenderer(size: target, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
        return jpeg(resized)
    }

    @MainActor static func captureScreen() -> Data? {
        let scenes: [UIWindowScene] = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene: UIWindowScene? = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
        guard let window = scene?.windows.first(where: { $0.isKeyWindow }) ?? scene?.windows.first else { return nil }
        let points: CGSize = window.bounds.size
        guard points.width > 0, points.height > 0 else { return nil }
        let format = UIGraphicsImageRendererFormat()
        format.scale = min(window.screen.scale, longestEdge / max(points.width, points.height))
        format.opaque = true
        let image: UIImage = UIGraphicsImageRenderer(size: points, format: format).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: false)
        }
        return jpeg(image)
    }
}

@MainActor
final class FeedbackScreenMemory {
    static let shared = FeedbackScreenMemory()

    private(set) var screenshot: Data?

    func remember() { screenshot = FeedbackScreenshot.captureScreen() }

    func take() -> Data? {
        defer { screenshot = nil }
        return screenshot ?? FeedbackScreenshot.captureScreen()
    }
}
