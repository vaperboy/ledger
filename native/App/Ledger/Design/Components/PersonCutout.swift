import SwiftUI
import UIKit
import Vision
import CoreImage
import CoreImage.CIFilterBuiltins
import Employees

enum PersonLift {
    nonisolated(unsafe) private static let cache = NSCache<NSString, UIImage>()
    static let pixels = 768

    static func cached(_ face: String) -> UIImage? { cache.object(forKey: face as NSString) }

    static func lift(_ face: String) async -> UIImage? {
        if let hit = cached(face) { return hit }
        let made: UIImage? = await Task.detached(priority: .userInitiated) { () -> UIImage? in cut(face) }.value
        if let made { cache.setObject(made, forKey: face as NSString) }
        return made
    }

    private static func cut(_ face: String) -> UIImage? {
        guard let key = FaceKey(face), let picture = FaceSheet.crop(key, maxPixel: pixels) else { return nil }
        let request = VNGeneratePersonSegmentationRequest()
        request.qualityLevel = .accurate
        request.outputPixelFormat = kCVPixelFormatType_OneComponent8
        guard (try? VNImageRequestHandler(cgImage: picture).perform([request])) != nil,
              let found = request.results?.first?.pixelBuffer else { return nil }
        let source = CIImage(cgImage: picture)
        let small = CIImage(cvPixelBuffer: found)
        let blend = CIFilter.blendWithMask()
        blend.inputImage = source
        blend.backgroundImage = CIImage.empty()
        blend.maskImage = small.transformed(by: CGAffineTransform(scaleX: source.extent.width / small.extent.width, y: source.extent.height / small.extent.height))
        guard let out = blend.outputImage, let lifted = CIContext().createCGImage(out, from: source.extent) else { return nil }
        return UIImage(cgImage: lifted)
    }
}

struct PersonCutout: View {
    var key: MBArtKey
    var name: String
    var height: CGFloat = 240
    var leaving = false
    @State private var lifted: (face: String, image: UIImage)?

    private var face: String? {
        if case .face(let text) = key { return text }
        return nil
    }

    private var ready: UIImage? {
        guard let face else { return nil }
        if let lifted, lifted.face == face { return lifted.image }
        return PersonLift.cached(face)
    }

    var body: some View {
        picture
            .frame(width: height, height: height)
            .frame(maxWidth: .infinity)
            .mask(LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.72), .init(color: .clear, location: 1)],
                                 startPoint: .top, endPoint: .bottom))
            .saturation(leaving ? 0 : 1)
            .accessibilityElement()
            .accessibilityLabel(name)
            .accessibilityAddTraits(.isImage)
            .task(id: face) {
                guard let face, let image = await PersonLift.lift(face) else { return }
                lifted = (face, image)
            }
    }

    @ViewBuilder private var picture: some View {
        if let ready {
            Image(uiImage: ready).resizable().scaledToFit()
        } else {
            MBArt(key, contentMode: .fit)
                .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.22), .init(color: .black, location: 0.78), .init(color: .clear, location: 1)],
                                     startPoint: .leading, endPoint: .trailing))
                .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.14)], startPoint: .top, endPoint: .bottom))
        }
    }
}
