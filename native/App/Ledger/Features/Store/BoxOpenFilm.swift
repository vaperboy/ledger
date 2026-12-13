import SwiftUI
import AVFoundation
import CoreImage
import UIKit
import Simulation

enum BoxOpenFilmFile {
    static func url(_ kind: BoxKind) -> URL? { ArtIndex.clip(BoxPicture.name(kind) + ".open.mp4") }
    static func still(_ kind: BoxKind) -> String? {
        let name: String = BoxPicture.name(kind) + ".open.poster"
        return ArtAsset.exists(name) ? name : nil
    }
}

struct BoxFilmPlayback: Equatable {
    var url: URL
    var rate: Double
    var lid: Double
    var back: SIMD3<Double>
    var tint: MBRarity
}

enum BoxFilmGrade {
    static func tint(_ best: BoxRarity) -> MBRarity { MBRarity(best) }

    static func composition(asset: AVAsset, back: SIMD3<Double>, lid: Double, tint: MBRarity) -> AVVideoComposition {
        let ground: SIMD3<Double> = BoxFilmProfile.ground
        let scale: SIMD3<Double> = (SIMD3<Double>(repeating: 1) - ground) / (SIMD3<Double>(repeating: 1) - back)
        let bias: SIMD3<Double> = ground - scale * back
        let color: CIColor = CIColor(color: UIColor(tint.vivid))
        let levels: [String: Any] = [
            "inputRVector": CIVector(x: CGFloat(scale.x), y: 0, z: 0, w: 0),
            "inputGVector": CIVector(x: 0, y: CGFloat(scale.y), z: 0, w: 0),
            "inputBVector": CIVector(x: 0, y: 0, z: CGFloat(scale.z), w: 0),
            "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 1),
            "inputBiasVector": CIVector(x: CGFloat(bias.x), y: CGFloat(bias.y), z: CGFloat(bias.z), w: 0)
        ]
        let lumaRow: CIVector = CIVector(x: 0.9, y: 1.77, z: 0.33, w: 0)
        let brightMask: [String: Any] = [
            "inputRVector": lumaRow,
            "inputGVector": lumaRow,
            "inputBVector": lumaRow,
            "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 1),
            "inputBiasVector": CIVector(x: -1.35, y: -1.35, z: -1.35, w: 0)
        ]
        return AVMutableVideoComposition(asset: asset, applyingCIFiltersWithHandler: { (request: AVAsynchronousCIImageFilteringRequest) in
            let extent: CGRect = request.sourceImage.extent
            var image: CIImage = request.sourceImage.applyingFilter("CILinearToSRGBToneCurve").applyingFilter("CIColorMatrix", parameters: levels)
            let t: Double = CMTimeGetSeconds(request.compositionTime)
            let ramp: Double = min(1, max(0, (t - (lid - 0.1)) / 0.5))
            let strength: Double = ramp * ramp * (3 - 2 * ramp)
            if strength > 0.01 {
                let cap: CGFloat = CGFloat(strength * 0.9)
                let mask: CIImage = image
                    .applyingFilter("CIColorMatrix", parameters: brightMask)
                    .applyingFilter("CIColorClamp", parameters: [
                        "inputMinComponents": CIVector(x: 0, y: 0, z: 0, w: 0),
                        "inputMaxComponents": CIVector(x: cap, y: cap, z: cap, w: 1)
                    ])
                let tinted: CIImage = image
                    .applyingFilter("CIColorMonochrome", parameters: ["inputColor": color, "inputIntensity": 1.0])
                    .applyingFilter("CIExposureAdjust", parameters: ["inputEV": 0.8])
                image = tinted.applyingFilter("CIBlendWithMask", parameters: ["inputBackgroundImage": image, "inputMaskImage": mask])
            }
            request.finish(with: image.applyingFilter("CISRGBToneCurveToLinear").cropped(to: extent), context: nil)
        })
    }
}

final class BoxOpenFilmView: UIView {
    override static var layerClass: AnyClass { AVPlayerLayer.self }

    var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
}

struct BoxOpenFilm: UIViewRepresentable {
    let playback: BoxFilmPlayback
    var shown: () -> Void

    final class Coordinator {
        var player: AVPlayer?
        var ready: NSKeyValueObservation?
        var boundary: Any?
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> BoxOpenFilmView {
        let view = BoxOpenFilmView()
        view.isUserInteractionEnabled = false
        view.backgroundColor = .clear
        let asset = AVURLAsset(url: playback.url)
        let item = AVPlayerItem(asset: asset)
        item.videoComposition = BoxFilmGrade.composition(asset: asset, back: playback.back, lid: playback.lid, tint: playback.tint)
        let player = AVPlayer(playerItem: item)
        player.isMuted = true
        player.automaticallyWaitsToMinimizeStalling = false
        player.preventsDisplaySleepDuringVideoPlayback = false
        view.playerLayer.player = player
        view.playerLayer.videoGravity = .resizeAspect
        let onShown = shown
        context.coordinator.ready = view.playerLayer.observe(\.isReadyForDisplay, options: [.new]) { (layer: AVPlayerLayer, _) in
            if layer.isReadyForDisplay { DispatchQueue.main.async { onShown() } }
        }
        let lid = NSValue(time: CMTime(seconds: playback.lid, preferredTimescale: 600))
        context.coordinator.boundary = player.addBoundaryTimeObserver(forTimes: [lid], queue: .main) { [weak player] in
            player?.rate = 1
        }
        context.coordinator.player = player
        player.playImmediately(atRate: Float(playback.rate))
        return view
    }

    func updateUIView(_ uiView: BoxOpenFilmView, context: Context) {}

    static func dismantleUIView(_ uiView: BoxOpenFilmView, coordinator: Coordinator) {
        coordinator.player?.pause()
        if let b = coordinator.boundary { coordinator.player?.removeTimeObserver(b) }
        coordinator.ready?.invalidate()
        uiView.playerLayer.player = nil
        coordinator.player = nil
    }
}

struct BoxFilmStill: View {
    var square: CGFloat
    @State private var picture: CGImage?

    init(name: String, square: CGFloat) {
        self.square = square
        _picture = State(initialValue: ArtIndex.url(name).flatMap { (u: URL) -> CGImage? in ArtLoader.decode(u, maxPixel: 1080) })
    }

    var body: some View {
        if let picture {
            Image(decorative: picture, scale: 1).resizable().scaledToFit().frame(width: square, height: square)
        } else {
            Color.clear.frame(width: square, height: square)
        }
    }
}

struct BoxFilmFrame: View {
    var still: String
    var square: CGFloat
    var playback: BoxFilmPlayback?
    var arrived: () -> Void = {}
    @State private var videoShown = false

    private static let soft: CGFloat = 0.07

    private var edge: LinearGradient {
        LinearGradient(stops: [
            .init(color: .clear, location: 0),
            .init(color: .white, location: Self.soft),
            .init(color: .white, location: 1 - Self.soft),
            .init(color: .clear, location: 1)
        ], startPoint: .leading, endPoint: .trailing)
    }

    private var edgeUp: LinearGradient {
        LinearGradient(stops: [
            .init(color: .clear, location: 0),
            .init(color: .white, location: Self.soft),
            .init(color: .white, location: 1 - Self.soft),
            .init(color: .clear, location: 1)
        ], startPoint: .top, endPoint: .bottom)
    }

    var body: some View {
        ZStack {
            BoxFilmStill(name: still, square: square)
                .opacity(videoShown ? 0 : 1)
            if let playback {
                BoxOpenFilm(playback: playback, shown: {
                    var t = Transaction()
                    t.disablesAnimations = true
                    withTransaction(t) { videoShown = true }
                    arrived()
                })
                .frame(width: square, height: square)
            }
        }
        .frame(width: square, height: square)
        .mask { Rectangle().fill(edge).mask { Rectangle().fill(edgeUp) } }
        .accessibilityHidden(true)
    }
}
