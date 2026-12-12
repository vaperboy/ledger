import SwiftUI
import AVFoundation
import UIKit

final class NextDayFilmView: UIView {
    override static var layerClass: AnyClass { AVPlayerLayer.self }

    var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
}

struct NextDayFilm: UIViewRepresentable {
    let url: URL

    final class Coordinator {
        var player: AVQueuePlayer?
        var looper: AVPlayerLooper?
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> NextDayFilmView {
        let view = NextDayFilmView()
        view.isUserInteractionEnabled = false
        let item = AVPlayerItem(url: url)
        let player = AVQueuePlayer()
        player.isMuted = true
        player.preventsDisplaySleepDuringVideoPlayback = false
        context.coordinator.looper = AVPlayerLooper(player: player, templateItem: item)
        context.coordinator.player = player
        view.playerLayer.player = player
        view.playerLayer.videoGravity = .resizeAspectFill
        player.play()
        return view
    }

    func updateUIView(_ uiView: NextDayFilmView, context: Context) {}

    static func dismantleUIView(_ uiView: NextDayFilmView, coordinator: Coordinator) {
        coordinator.player?.pause()
        coordinator.looper?.disableLooping()
        uiView.playerLayer.player = nil
        coordinator.player = nil
        coordinator.looper = nil
    }
}

enum NextDayFilmFiles {
    static func url(for season: DayCoverSeason) -> URL? {
        Bundle.main.url(forResource: season.filmName, withExtension: "mp4")
    }
}
