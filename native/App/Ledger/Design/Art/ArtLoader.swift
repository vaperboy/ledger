import SwiftUI
import Employees
#if canImport(UIKit)
import UIKit
import ImageIO

enum ArtSource: Hashable, Sendable {
    case file(URL)
    case catalogue(String)
    case face(FaceKey)
}

enum ArtIndex {
    private static let imageExtensions: [String] = ["webp", "png", "jpg", "jpeg"]

    private struct Listing {
        var images: [String: URL] = [:]
        var clips: [String: URL] = [:]
    }

    private static let listing: Listing = {
        var out = Listing()
        guard let root = Bundle.main.resourcePath.map({ $0 + "/Content/art" }),
              let names = try? FileManager.default.contentsOfDirectory(atPath: root) else { return out }
        var best: [String: Int] = [:]
        for name in names {
            let url = URL(fileURLWithPath: root + "/" + name)
            let ext = url.pathExtension.lowercased()
            if let rank = imageExtensions.firstIndex(of: ext) {
                let stem = url.deletingPathExtension().lastPathComponent
                if let current = best[stem], current <= rank { continue }
                best[stem] = rank
                out.images[stem] = url
            } else {
                out.clips[name] = url
            }
        }
        return out
    }()

    static func url(_ stem: String) -> URL? { listing.images[stem] }
    static func has(_ stem: String) -> Bool { listing.images[stem] != nil }
    static func clip(_ fileName: String) -> URL? { listing.clips[fileName] }
}

enum ArtCatalogue {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var known: [String: Bool] = [:]

    static func has(_ name: String) -> Bool {
        guard !name.isEmpty else { return false }
        lock.lock()
        if let hit = known[name] { lock.unlock(); return hit }
        lock.unlock()
        let found = UIImage(named: name) != nil
        lock.lock()
        known[name] = found
        lock.unlock()
        return found
    }
}

enum ArtPhase {
    case loading, image(Image), missing

    var image: Image? { if case .image(let i) = self { return i }; return nil }
}

final class ArtLoader: @unchecked Sendable {
    static let shared = ArtLoader()

    private let cache = NSCache<NSString, UIImage>()
    private let queue: OperationQueue
    private let lock = NSLock()
    private var inFlight: [String: Task<UIImage?, Never>] = [:]

    private init() {
        cache.totalCostLimit = 64 * 1024 * 1024
        cache.countLimit = 800
        queue = OperationQueue()
        queue.maxConcurrentOperationCount = 4
        queue.qualityOfService = .userInitiated
        NotificationCenter.default.addObserver(forName: UIApplication.didReceiveMemoryWarningNotification, object: nil, queue: nil) { [weak self] _ in
            self?.cache.removeAllObjects()
            FaceSheet.releaseSheets()
        }
    }

    private static func key(_ source: ArtSource, _ pixels: Int) -> String { "\(source)|\(pixels)" }

    func cached(_ source: ArtSource, pixels: Int) -> UIImage? {
        cache.object(forKey: Self.key(source, pixels) as NSString)
    }

    func image(_ source: ArtSource, pixels: Int, scale: CGFloat) async -> UIImage? {
        let key = Self.key(source, pixels)
        if let hit = cache.object(forKey: key as NSString) { return hit }
        lock.lock()
        let task: Task<UIImage?, Never>
        if let existing = inFlight[key] {
            task = existing
        } else {
            task = Task { [self] in
                let result = await run(source, pixels: pixels, scale: scale)
                if let result {
                    cache.setObject(result, forKey: key as NSString, cost: Self.cost(result))
                }
                lock.lock()
                inFlight[key] = nil
                lock.unlock()
                return result
            }
            inFlight[key] = task
        }
        lock.unlock()
        return await task.value
    }

    func cached(key: String) -> UIImage? {
        cache.object(forKey: key as NSString)
    }

    func store(_ image: UIImage, key: String) {
        cache.setObject(image, forKey: key as NSString, cost: Self.cost(image))
    }

    func render(key: String, _ make: @escaping @Sendable () -> UIImage?) async -> UIImage? {
        if let hit = cache.object(forKey: key as NSString) { return hit }
        return await withCheckedContinuation { (continuation: CheckedContinuation<UIImage?, Never>) in
            queue.addOperation { [self] in
                if let hit = cache.object(forKey: key as NSString) {
                    continuation.resume(returning: hit)
                    return
                }
                let result = make()
                if let result { store(result, key: key) }
                continuation.resume(returning: result)
            }
        }
    }

    static func bucket(points: CGSize, scale: CGFloat) -> Int {
        let raw = Int((max(points.width, points.height) * scale).rounded(.up))
        return max(32, (raw + 31) / 32 * 32)
    }

    static func decode(_ url: URL, maxPixel: Int) -> CGImage? {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
        ]
        return CGImageSourceCreateThumbnailAtIndex(src, 0, options as CFDictionary)
    }

    private static func cost(_ image: UIImage) -> Int {
        if let cg = image.cgImage { return cg.width * cg.height * 4 }
        return Int(image.size.width * image.size.height * image.scale * image.scale * 4)
    }

    private func run(_ source: ArtSource, pixels: Int, scale: CGFloat) async -> UIImage? {
        await withCheckedContinuation { (continuation: CheckedContinuation<UIImage?, Never>) in
            queue.addOperation {
                let state = Perf.begin(.imageDecode)
                let result = Self.load(source, pixels: pixels, scale: scale)
                Perf.end(.imageDecode, state)
                continuation.resume(returning: result)
            }
        }
    }

    private static func load(_ source: ArtSource, pixels: Int, scale: CGFloat) -> UIImage? {
        switch source {
        case .file(let url):
            return decode(url, maxPixel: pixels).map { UIImage(cgImage: $0, scale: scale, orientation: .up) }
        case .catalogue(let name):
            guard let image = UIImage(named: name) else { return nil }
            let longest = max(image.size.width, image.size.height) * image.scale
            guard longest > 0 else { return nil }
            let ratio = min(1, CGFloat(pixels) / longest)
            let fitted = CGSize(width: (image.size.width * image.scale * ratio).rounded(), height: (image.size.height * image.scale * ratio).rounded())
            return image.preparingThumbnail(of: fitted) ?? image
        case .face(let key):
            return FaceSheet.crop(key, maxPixel: pixels).map { UIImage(cgImage: $0, scale: scale, orientation: .up) }
        }
    }
}

struct ArtLoaded<Content: View>: View {
    var source: ArtSource?
    var size: CGSize
    @ViewBuilder var content: (ArtPhase) -> Content
    @Environment(\.displayScale) private var scale
    @State private var loaded: UIImage?
    @State private var failed = false

    private var pixels: Int { ArtLoader.bucket(points: size, scale: scale) }

    private var phase: ArtPhase {
        guard let source, !failed else { return .missing }
        if let loaded { return .image(Self.decorative(loaded)) }
        if let hit = ArtLoader.shared.cached(source, pixels: pixels) { return .image(Self.decorative(hit)) }
        return .loading
    }

    private static func decorative(_ image: UIImage) -> Image {
        guard let cg = image.cgImage else { return Image(uiImage: image) }
        return Image(decorative: cg, scale: image.scale)
    }

    var body: some View {
        content(phase)
            .task(id: "\(String(describing: source))|\(pixels)") {
                guard let source else { return }
                if ArtLoader.shared.cached(source, pixels: pixels) != nil && loaded == nil && !failed { return }
                let img = await ArtLoader.shared.image(source, pixels: pixels, scale: scale)
                withAnimation(MBMotion.fade) {
                    loaded = img
                    failed = img == nil
                }
            }
    }
}

struct ArtPlaceholder: View {
    enum Shape: Equatable {
        case round
        case rounded(CGFloat)
    }

    var shape: Shape = .rounded(0.22)

    var body: some View {
        StaticCanvas(key: "placeholder-\(String(describing: shape))") { (ctx: inout GraphicsContext, size: CGSize) in
            let rect = CGRect(origin: .zero, size: size)
            let path: Path
            switch shape {
            case .round: path = Path(ellipseIn: rect.insetBy(dx: 0.5, dy: 0.5))
            case .rounded(let factor): path = Path(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), cornerRadius: factor * size.height, style: .continuous)
            }
            ctx.fill(path, with: .linearGradient(Gradient(colors: [MB.brass.opacity(0.14), MB.brass.opacity(0.05)]), startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
            ctx.stroke(path, with: .color(MB.brass.opacity(0.22)), lineWidth: 1)
        }
    }
}

struct ArtImage<Fallback: View>: View {
    var source: ArtSource?
    var size: CGSize
    var contentMode: ContentMode = .fill
    var shape: ArtPlaceholder.Shape = .rounded(0.22)
    @ViewBuilder var fallback: () -> Fallback

    var body: some View {
        ArtLoaded(source: source, size: size) { phase in
            switch phase {
            case .image(let img):
                img.resizable().aspectRatio(contentMode: contentMode).frame(width: size.width, height: size.height).clipped()
                    .clipShape(clip)
            case .loading:
                ArtPlaceholder(shape: shape).frame(width: size.width, height: size.height)
            case .missing:
                fallback()
            }
        }
    }

    private var clip: AnyShape {
        switch shape {
        case .round: return AnyShape(Circle())
        case .rounded(let factor): return AnyShape(RoundedRectangle(cornerRadius: factor * size.height, style: .continuous))
        }
    }
}

struct ArtPicture: View {
    var source: ArtSource?
    var size: CGSize
    @Environment(\.displayScale) private var scale
    @State private var loaded: UIImage?
    @State private var failed = false

    private var pixels: Int { ArtLoader.bucket(points: size, scale: scale) }

    private var image: UIImage? {
        if let loaded { return loaded }
        guard let source else { return nil }
        return ArtLoader.shared.cached(source, pixels: pixels)
    }

    var body: some View {
        Group {
            if let image {
                FilledPicture(image: image)
                    .accessibilityHidden(true)
                    .transition(.opacity)
            } else if source != nil && !failed {
                ArtPlaceholder(shape: .rounded(0))
            }
        }
        .task(id: "\(String(describing: source))|\(pixels)") {
            guard let source else { return }
            if ArtLoader.shared.cached(source, pixels: pixels) != nil && loaded == nil && !failed { return }
            let img = await ArtLoader.shared.image(source, pixels: pixels, scale: scale)
            withAnimation(MBMotion.fade) {
                loaded = img
                failed = img == nil
            }
        }
    }
}

struct FilledPicture: UIViewRepresentable {
    var image: UIImage

    func makeUIView(context: Context) -> UIImageView {
        let view = UIImageView(image: image)
        view.contentMode = .scaleAspectFill
        view.clipsToBounds = true
        view.isAccessibilityElement = false
        view.accessibilityElementsHidden = true
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        view.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        view.setContentHuggingPriority(.defaultLow, for: .horizontal)
        view.setContentHuggingPriority(.defaultLow, for: .vertical)
        return view
    }

    func updateUIView(_ view: UIImageView, context: Context) {
        if view.image !== image { view.image = image }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UIImageView, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? 1, height: proposal.height ?? 1)
    }
}

struct StaticCanvas: View {
    var key: String
    var draw: (inout GraphicsContext, CGSize) -> Void
    @Environment(\.displayScale) private var scale

    @MainActor private static var cache: [String: UIImage] = [:]

    var body: some View {
        GeometryReader { (geo: GeometryProxy) in
            if let image = rendered(geo.size) {
                FilledPicture(image: image)
                    .frame(width: geo.size.width, height: geo.size.height)
            }
        }
        .accessibilityHidden(true)
    }

    @MainActor private func rendered(_ size: CGSize) -> UIImage? {
        guard size.width > 1, size.height > 1 else { return nil }
        let id = "\(key)|\(Int(size.width))x\(Int(size.height))|\(scale)"
        if let hit = Self.cache[id] { return hit }
        let canvas = Canvas { (ctx: inout GraphicsContext, s: CGSize) in draw(&ctx, s) }
            .frame(width: size.width, height: size.height)
            .environment(\.colorScheme, .dark)
        let renderer = ImageRenderer(content: canvas)
        renderer.scale = scale
        guard let image = renderer.uiImage else { return nil }
        Self.cache[id] = image
        return image
    }
}
#endif
