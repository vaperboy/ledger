import SwiftUI
import AVFoundation

final class BackdropLoopView: UIView {
    override static var layerClass: AnyClass { AVPlayerLayer.self }

    var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
}

struct BackdropLoop: UIViewRepresentable {
    let url: URL
    var playing: Bool

    final class Coordinator {
        var player: AVQueuePlayer?
        var looper: AVPlayerLooper?
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> BackdropLoopView {
        let view = BackdropLoopView()
        view.isUserInteractionEnabled = false
        view.backgroundColor = .clear
        let player = AVQueuePlayer()
        player.isMuted = true
        player.preventsDisplaySleepDuringVideoPlayback = false
        context.coordinator.looper = AVPlayerLooper(player: player, templateItem: AVPlayerItem(url: url))
        context.coordinator.player = player
        view.playerLayer.player = player
        view.playerLayer.videoGravity = .resizeAspectFill
        return view
    }

    func updateUIView(_ uiView: BackdropLoopView, context: Context) {
        if playing { context.coordinator.player?.play() } else { context.coordinator.player?.pause() }
    }

    static func dismantleUIView(_ uiView: BackdropLoopView, coordinator: Coordinator) {
        coordinator.player?.pause()
        coordinator.looper?.disableLooping()
        uiView.playerLayer.player = nil
        coordinator.player = nil
        coordinator.looper = nil
    }
}
