import SwiftUI
import Simulation
#if canImport(UIKit)
import UIKit
import AVFoundation
import CoreImage
#endif

extension ArtLibrary {

    #if canImport(UIKit)
    static func openingClip(_ kind: BoxKind) -> OpeningClip? {
        let shared: String = kind.isCardPack ? "cardBasic" : "cabinet"
        let own: String? = EventBoxes.box(kind).map { (b: EventBox) -> String in String(b.art.dropFirst(4)) }
        for name in [own, kind.rawValue, shared].compactMap({ (n: String?) -> String? in n }) {
            guard let url = ArtIndex.clip("box." + name + ".open.mp4") else { continue }
            let late: Bool = name == "cardBasic" || name == "cardPremium"
            let gold: Bool = name == "cabinet" || name == "free" || name == "cardElite" || name == "elite"
            if name == "elite" { return OpeningClip(url: url, lead: 2.2, peak: 3.1, goldGlow: gold) }
            return OpeningClip(url: url, lead: late ? 1.6 : 0.6, peak: late ? 3.6 : 2.6, goldGlow: gold)
        }
        return nil
    }
    #endif
}

#if canImport(UIKit)
struct OpeningClip {
    var url: URL
    var lead: Double
    var peak: Double
    var goldGlow: Bool
}

struct ClipLook: Sendable {
    var red: Double
    var green: Double
    var blue: Double
    var from: Double
    var to: Double
    var keepsOwnLight: Bool
}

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

@MainActor
final class ClipDriver {
    weak var view: OneShotView?

    func play(rate: Float) { view?.play(rate: rate) }
    func pause() { view?.pause() }
    func rewind(over seconds: Double) { view?.rewind(over: seconds) }
    func setRate(_ rate: Float) { view?.setRate(rate) }
}

struct OneShotClip: UIViewRepresentable {
    var clip: OpeningClip
    var look: ClipLook
    var driver: ClipDriver

    func makeUIView(context: Context) -> OneShotView {
        let v: OneShotView = OneShotView()
        v.backgroundColor = .clear
        v.isOpaque = false
        v.prepare(clip: clip, look: look)
        driver.view = v
        return v
    }

    func updateUIView(_ view: OneShotView, context: Context) {}

    static func dismantleUIView(_ view: OneShotView, coordinator: Void) { view.stop() }
}

final class OneShotView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    private var player: AVPlayer?
    private var rewinding: Task<Void, Never>?
    private var readiness: NSKeyValueObservation?

    private var playerLayer: AVPlayerLayer? { layer as? AVPlayerLayer }

    func prepare(clip: OpeningClip, look: ClipLook) {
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
        readiness = p.observe(\.status, options: [.initial, .new]) { [weak self] (observed: AVPlayer, _) in
            guard observed.status == .readyToPlay else { return }
            DispatchQueue.main.async { self?.prerollWhenIdle(observed) }
        }
    }

    private func prerollWhenIdle(_ p: AVPlayer) {
        readiness?.invalidate()
        readiness = nil
        guard p === player, p.status == .readyToPlay, p.rate == 0 else { return }
        p.preroll(atRate: 1) { _ in }
    }

    func play(rate: Float) {
        rewinding?.cancel()
        player?.rate = rate
    }

    func pause() { player?.rate = 0 }

    func setRate(_ rate: Float) { player?.rate = rate }

    func rewind(over seconds: Double) {
        rewinding?.cancel()
        player?.rate = 0
        rewinding = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(max(0, seconds) * 1_000_000_000))
            if Task.isCancelled { return }
            await self?.player?.seek(to: .zero, toleranceBefore: .zero, toleranceAfter: .zero)
        }
    }

    func stop() {
        readiness?.invalidate()
        readiness = nil
        rewinding?.cancel()
        rewinding = nil
        player?.pause()
        playerLayer?.player = nil
        player = nil
    }
}
#endif
