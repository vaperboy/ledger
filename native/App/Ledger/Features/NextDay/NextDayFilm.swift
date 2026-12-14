import SwiftUI
import AVFoundation
import UIKit

final class NextDayFilmView: UIView {
    override static var layerClass: AnyClass { AVPlayerLayer.self }

    var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
}

@MainActor
final class NextDayFilmPlayer {
    let player: AVQueuePlayer
    let looper: AVPlayerLooper

    init(item: AVPlayerItem) {
        let player = AVQueuePlayer()
        player.isMuted = true
        player.preventsDisplaySleepDuringVideoPlayback = false
        self.looper = AVPlayerLooper(player: player, templateItem: item)
        self.player = player
    }
}

@MainActor
enum NextDayFilmPool {
    private static var ready: [DayCoverSeason: NextDayFilmPlayer] = [:]
    private static var loading: Set<DayCoverSeason> = []

    static func warm(_ season: DayCoverSeason) {
        guard ready[season] == nil, !loading.contains(season), let url = NextDayFilmFiles.url(for: season) else { return }
        loading.insert(season)
        Task { @MainActor in
            let asset = AVURLAsset(url: url)
            _ = try? await asset.load(.isPlayable, .tracks, .duration)
            ready[season] = NextDayFilmPlayer(item: AVPlayerItem(asset: asset))
            loading.remove(season)
        }
    }

    static func take(_ season: DayCoverSeason) -> NextDayFilmPlayer? {
        defer { ready[season] = nil }
        return ready[season]
    }
}

struct NextDayFilm: UIViewRepresentable {
    let season: DayCoverSeason

    final class Coordinator {
        var film: NextDayFilmPlayer?
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> NextDayFilmView {
        let view = NextDayFilmView()
        view.isUserInteractionEnabled = false
        view.playerLayer.videoGravity = .resizeAspectFill
        if let film = NextDayFilmPool.take(season) {
            context.coordinator.film = film
            view.playerLayer.player = film.player
            film.player.play()
        }
        NextDayFilmPool.warm(season)
        return view
    }

    func updateUIView(_ uiView: NextDayFilmView, context: Context) {}

    static func dismantleUIView(_ uiView: NextDayFilmView, coordinator: Coordinator) {
        coordinator.film?.player.pause()
        coordinator.film?.looper.disableLooping()
        uiView.playerLayer.player = nil
        coordinator.film = nil
    }
}

enum NextDayFilmFiles {
    static func url(for season: DayCoverSeason) -> URL? {
        Bundle.main.url(forResource: season.filmName, withExtension: "mp4")
    }
}
