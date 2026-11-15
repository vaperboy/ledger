import SwiftUI
import Simulation
#if canImport(UIKit)
import UIKit
import AVFoundation
import CoreImage
#endif

extension ArtLibrary {
    /// File stem of an item's art, as the art folder names it: outfits use their avatar slot, everything else category.id.
    static func artStem(_ category: ArtCategory, _ id: String) -> String {
        if category == .outfit, let art = SeasonRewards.item(id)?.art, !art.isEmpty { return art }
        return category.rawValue + "." + id
    }

    #if canImport(UIKit)
    /// The short loop of a legendary item or box (<stem>.anim.mp4 in Content/art); nil until the clip exists.
    static func animationURL(_ category: ArtCategory, _ id: String) -> URL? {
        guard let root = Bundle.main.resourcePath else { return nil }
        let path: String = root + "/Content/art/" + artStem(category, id) + ".anim.mp4"
        return FileManager.default.fileExists(atPath: path) ? URL(fileURLWithPath: path) : nil
    }

    /// The opening clip of a box (box.<kind>.open.mp4); a box without one borrows the cabinet's, a card pack the basic pack's.
    static func openingClip(_ kind: BoxKind) -> OpeningClip? {
        guard let root = Bundle.main.resourcePath else { return nil }
        let shared: String = kind.isCardPack ? "cardBasic" : "cabinet"
        // An event box opens with its own set's clip (box.event.<set>.open.mp4).
        let own: String? = EventBoxes.box(kind).map { (b: EventBox) -> String in String(b.art.dropFirst(4)) }
        for name in [own, kind.rawValue, shared].compactMap({ (n: String?) -> String? in n }) {
            let path: String = root + "/Content/art/box." + name + ".open.mp4"
            guard FileManager.default.fileExists(atPath: path) else { continue }
            // The two paper packs tear open late in their clip; every other clip opens within its first second.
            let late: Bool = name == "cardBasic" || name == "cardPremium"
            let gold: Bool = name == "cabinet" || name == "free" || name == "cardElite" || name == "elite"
            // The Elite chest glows for two seconds before its lid lifts.
            if name == "elite" { return OpeningClip(url: URL(fileURLWithPath: path), lead: 2.2, peak: 3.1, goldGlow: gold) }
            return OpeningClip(url: URL(fileURLWithPath: path), lead: late ? 1.6 : 0.6, peak: late ? 3.6 : 2.6, goldGlow: gold)
        }
        return nil
    }
    #endif
}

/// Plays an item's loop over its still where the item is shown large. Nothing is drawn (the still stays) when the clip is missing,
/// Reduce Motion is on or Low Power Mode is on.
struct AnimatedClip: View {
    var category: ArtCategory
    var id: String
    /// Fill the frame (backdrops) instead of fitting inside it.
    var fill: Bool = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var lowPower: Bool = ProcessInfo.processInfo.isLowPowerModeEnabled

    var body: some View {
        Group {
            #if canImport(UIKit)
            if !reduceMotion, !lowPower, let url = ArtLibrary.animationURL(category, id) {
                LoopingPlayer(url: url, fill: fill).allowsHitTesting(false).accessibilityHidden(true)
            }
            #endif
        }
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name.NSProcessInfoPowerStateDidChange)) { (_: Notification) in
            lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        }
    }
}

#if canImport(UIKit)
/// A muted, seamless AVPlayer loop on a transparent layer (clips with an alpha channel keep it).
private struct LoopingPlayer: UIViewRepresentable {
    var url: URL
    var fill: Bool

    func makeUIView(context: Context) -> PlayerView {
        let v: PlayerView = PlayerView()
        v.backgroundColor = .clear
        v.isOpaque = false
        v.start(url: url, fill: fill)
        return v
    }

    func updateUIView(_ view: PlayerView, context: Context) {}

    static func dismantleUIView(_ view: PlayerView, coordinator: Void) { view.stop() }
}

private final class PlayerView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    private var player: AVQueuePlayer?
    private var looper: AVPlayerLooper?

    private var playerLayer: AVPlayerLayer? { layer as? AVPlayerLayer }

    func start(url: URL, fill: Bool) {
        let item: AVPlayerItem = AVPlayerItem(url: url)
        let queue: AVQueuePlayer = AVQueuePlayer()
        queue.isMuted = true
        queue.preventsDisplaySleepDuringVideoPlayback = false
        looper = AVPlayerLooper(player: queue, templateItem: item)
        player = queue
        playerLayer?.player = queue
        playerLayer?.videoGravity = fill ? .resizeAspectFill : .resizeAspect
        queue.play()
    }

    func stop() {
        player?.pause()
        looper?.disableLooping()
        playerLayer?.player = nil
        looper = nil
        player = nil
    }
}

/// A box's opening clip and its beats in clip seconds: the lid starts to move at `lead` and the burst is at its fullest at `peak`.
struct OpeningClip {
    var url: URL
    var lead: Double
    var peak: Double
    /// The clip's own light is gold, so a legendary opening can end on it untouched.
    var goldGlow: Bool
}

/// How a clip's own light is recoloured while it plays: smoke grey at first, turning to the tint between `from` and `to` (clip seconds).
struct ClipLook: Sendable {
    var red: Double
    var green: Double
    var blue: Double
    var from: Double
    var to: Double
    /// Let the clip's own colour come back instead of the tint (a gold clip opening a legendary).
    var keepsOwnLight: Bool
}

/// Recolours one clip frame: everything bright and saturated (the light, smoke and sparks the clip was drawn with) takes the
/// look's colour, the studio backdrop is crushed to black and the corners fade out, so only the box and its light are left.
enum ClipGrade {
    static let smokeRed: Double = 0.80
    static let smokeGreen: Double = 0.84
    static let smokeBlue: Double = 0.90

    static func apply(_ source: CIImage, seconds: Double, look: ClipLook) -> CIImage {
        let extent: CGRect = source.extent
        let x: Double = min(1, max(0, (seconds - look.from) / max(0.01, look.to - look.from)))
        let k: Double = x * x * (3 - 2 * x)
        let amount: Double = look.keepsOwnLight ? 1 - k : 1
        let red: Double = smokeRed + (look.red - smokeRed) * k
        let green: Double = smokeGreen + (look.green - smokeGreen) * k
        let blue: Double = smokeBlue + (look.blue - smokeBlue) * k

        // The thresholds below are in display values, so the frame leaves the linear working space first.
        let image: CIImage = source.applyingFilter("CILinearToSRGBToneCurve")
        let top: CIImage = image.applyingFilter("CIMaximumComponent")
        let low: CIImage = image.applyingFilter("CIMinimumComponent")
        let spread: CIImage = top.applyingFilter("CIDifferenceBlendMode", parameters: [kCIInputBackgroundImageKey: low])
        let light: CIImage = spread.applyingFilter("CIMultiplyCompositing", parameters: [kCIInputBackgroundImageKey: top])
        let mask: CIImage = scaled(light, by: amount / 0.18, bias: -amount * 0.10 / 0.18)
        let tinted: CIImage = top.applyingFilter("CIColorPolynomial", parameters: [
            "inputRedCoefficients": ramp(red),
            "inputGreenCoefficients": ramp(green),
            "inputBlueCoefficients": ramp(blue)
        ])
        let mixed: CIImage = tinted.applyingFilter("CIBlendWithMask", parameters: [kCIInputBackgroundImageKey: image, kCIInputMaskImageKey: mask])
        var out: CIImage = scaled(mixed, by: 1.28, bias: -0.16)
        let side: CGFloat = min(extent.width, extent.height)
        let gradient: CIFilter? = CIFilter(name: "CIRadialGradient", parameters: [
            "inputCenter": CIVector(x: extent.midX, y: extent.midY),
            "inputRadius0": NSNumber(value: Double(side) * 0.38),
            "inputRadius1": NSNumber(value: Double(side) * 0.52),
            "inputColor0": CIColor(red: 1, green: 1, blue: 1),
            "inputColor1": CIColor(red: 0, green: 0, blue: 0)
        ])
        if let fade = gradient?.outputImage?.cropped(to: extent) {
            out = out.applyingFilter("CIMultiplyCompositing", parameters: [kCIInputBackgroundImageKey: fade])
        }
        return out.applyingFilter("CISRGBToneCurveToLinear").cropped(to: extent)
    }

    /// Colour at low light, running to near white at full light.
    private static func ramp(_ c: Double) -> CIVector {
        CIVector(x: 0, y: CGFloat(c * 1.1), z: 0, w: CGFloat((1 - c) * 0.45))
    }

    private static func scaled(_ image: CIImage, by scale: Double, bias: Double) -> CIImage {
        let s: CGFloat = CGFloat(scale)
        let b: CGFloat = CGFloat(bias)
        let moved: CIImage = image.applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": CIVector(x: s, y: 0, z: 0, w: 0),
            "inputGVector": CIVector(x: 0, y: s, z: 0, w: 0),
            "inputBVector": CIVector(x: 0, y: 0, z: s, w: 0),
            "inputBiasVector": CIVector(x: b, y: b, z: b, w: 0)
        ])
        return moved.applyingFilter("CIColorClamp", parameters: [
            "inputMinComponents": CIVector(x: 0, y: 0, z: 0, w: 0),
            "inputMaxComponents": CIVector(x: 1, y: 1, z: 1, w: 1)
        ])
    }
}

/// Plays a box's opening clip once in two speeds: slowly up to the moment the lid moves, stretched over `lead` seconds, then
/// the burst over `burst` seconds. Frames are recoloured by `look` and drawn on black; screen-blended over a dark background
/// the black falls away.
struct OneShotClip: UIViewRepresentable {
    var clip: OpeningClip
    var lead: Double
    var burst: Double
    var look: ClipLook

    func makeUIView(context: Context) -> OneShotView {
        let v: OneShotView = OneShotView()
        v.backgroundColor = .clear
        v.isOpaque = false
        v.start(clip: clip, lead: lead, burst: burst, look: look)
        return v
    }

    func updateUIView(_ view: OneShotView, context: Context) {}

    static func dismantleUIView(_ view: OneShotView, coordinator: Void) { view.stop() }
}

final class OneShotView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    private var player: AVPlayer?
    private var speedUp: Task<Void, Never>?

    private var playerLayer: AVPlayerLayer? { layer as? AVPlayerLayer }

    func start(clip: OpeningClip, lead: Double, burst: Double, look: ClipLook) {
        let item: AVPlayerItem = AVPlayerItem(url: clip.url)
        item.videoComposition = AVVideoComposition(asset: item.asset, applyingCIFiltersWithHandler: { (request: AVAsynchronousCIImageFilteringRequest) in
            request.finish(with: ClipGrade.apply(request.sourceImage, seconds: request.compositionTime.seconds, look: look), context: nil)
        })
        let p: AVPlayer = AVPlayer(playerItem: item)
        p.isMuted = true
        p.actionAtItemEnd = .pause
        p.preventsDisplaySleepDuringVideoPlayback = false
        player = p
        playerLayer?.player = p
        playerLayer?.videoGravity = .resizeAspect
        playerLayer?.compositingFilter = "screenBlendMode"
        let slow: Float = Float(max(0.15, min(2, clip.lead / max(0.3, lead))))
        let fast: Float = Float(max(0.5, min(2.5, (clip.peak - clip.lead) / max(0.3, burst))))
        p.playImmediately(atRate: slow)
        speedUp = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(max(0, lead) * 1_000_000_000))
            if Task.isCancelled { return }
            self?.player?.rate = fast
        }
    }

    func stop() {
        speedUp?.cancel()
        speedUp = nil
        player?.pause()
        playerLayer?.player = nil
        player = nil
    }
}
#endif
