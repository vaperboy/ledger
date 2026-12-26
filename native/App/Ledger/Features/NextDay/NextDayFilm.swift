import SwiftUI
import AVFoundation
import UIKit

enum NextDayFilmPlan {
    static let dissolve: Double = 0.6
    static let tick: Double = 0.1
    static let patience: Double = 1.0

    enum Step: Equatable { case carryOn, resume, dissolve, restart }

    static func step(time: Double, duration: Double, rate: Float, stuck: Double, failed: Bool) -> Step {
        if failed || stuck >= patience { return .restart }
        if duration > 0 && time >= duration - dissolve { return .dissolve }
        if rate == 0 { return .resume }
        return .carryOn
    }

    static func sky(at seconds: Double) -> Double {
        let sweep: Double = DayCoverTiming.minimum
        if seconds < sweep { return max(0, seconds / sweep) }
        return 0.8 + 0.2 * cos((seconds - sweep) * .pi / sweep)
    }
}

@MainActor
final class NextDayFilmPlayer {
    let player: AVPlayer

    init(item: AVPlayerItem) {
        let player = AVPlayer(playerItem: item)
        player.isMuted = true
        player.actionAtItemEnd = .pause
        player.preventsDisplaySleepDuringVideoPlayback = false
        self.player = player
    }

    private(set) static var playing: Int = 0
    private var isPlaying = false

    var time: Double {
        let now: Double = player.currentTime().seconds
        return now.isFinite ? now : 0
    }

    var duration: Double {
        let whole: Double = player.currentItem?.duration.seconds ?? 0
        return whole.isFinite ? whole : 0
    }

    var failed: Bool { player.status == .failed || player.currentItem?.status == .failed }

    func start() {
        guard !isPlaying else { return }
        isPlaying = true
        Self.playing += 1
        player.play()
    }

    func resume() {
        guard isPlaying else { return }
        player.play()
    }

    func stop() {
        guard isPlaying else { return }
        isPlaying = false
        Self.playing -= 1
        player.pause()
    }
}

final class NextDayFilmView: UIView {
    private struct Shot {
        let film: NextDayFilmPlayer
        let layer: AVPlayerLayer
    }

    private var url: URL?
    private var current: Shot?
    private var spare: Shot?
    private var leaving: Shot?
    private var watch: Task<Void, Never>?
    private var lastTime: Double = -1
    private var stuck: Double = 0
    private var reported = false
    var shown: () -> Void = {}

    var film: NextDayFilmPlayer? { current?.film }

    func play(_ film: NextDayFilmPlayer, from url: URL) {
        stop()
        self.url = url
        let first: Shot = shot(film)
        first.layer.opacity = 1
        current = first
        film.start()
        spare = shot(fresh(url))
        watch = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(NextDayFilmPlan.tick))
                self?.tick()
            }
        }
    }

    func stop() {
        watch?.cancel()
        watch = nil
        for gone in [current, spare, leaving] { drop(gone) }
        current = nil
        spare = nil
        leaving = nil
        lastTime = -1
        stuck = 0
        reported = false
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for sub in layer.sublayers ?? [] { sub.frame = bounds }
        CATransaction.commit()
    }

    private func fresh(_ url: URL) -> NextDayFilmPlayer { NextDayFilmPlayer(item: AVPlayerItem(url: url)) }

    private func shot(_ film: NextDayFilmPlayer) -> Shot {
        let screen = AVPlayerLayer(player: film.player)
        screen.videoGravity = .resizeAspectFill
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        screen.frame = bounds
        screen.opacity = 0
        layer.addSublayer(screen)
        CATransaction.commit()
        return Shot(film: film, layer: screen)
    }

    private func drop(_ gone: Shot?) {
        gone?.film.stop()
        gone?.layer.player = nil
        gone?.layer.removeFromSuperlayer()
    }

    private func tick() {
        guard let now = current, UIApplication.shared.applicationState == .active else { return }
        if !reported && now.layer.isReadyForDisplay {
            reported = true
            shown()
        }
        let time: Double = now.film.time
        let duration: Double = now.film.duration
        let ending: Bool = duration > 0 && time >= duration - NextDayFilmPlan.dissolve
        stuck = !ending && abs(time - lastTime) < 0.001 ? stuck + NextDayFilmPlan.tick : 0
        lastTime = time
        switch NextDayFilmPlan.step(time: time, duration: duration, rate: now.film.player.rate, stuck: stuck, failed: now.film.failed) {
        case .carryOn:
            break
        case .resume:
            now.film.resume()
        case .dissolve:
            bringIn()
        case .restart:
            drop(spare)
            spare = nil
            bringIn()
        }
    }

    private func bringIn() {
        guard let url, let old = current else { return }
        drop(leaving)
        let next: Shot = spare ?? shot(fresh(url))
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 0
        fade.toValue = 1
        fade.duration = NextDayFilmPlan.dissolve
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.addSublayer(next.layer)
        next.layer.opacity = 1
        next.layer.add(fade, forKey: "opacity")
        CATransaction.commit()
        next.film.start()
        leaving = old
        current = next
        spare = shot(fresh(url))
        lastTime = -1
        stuck = 0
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
        guard let film = ready[season], !film.failed else { return nil }
        return film
    }
}

struct NextDayFilm: UIViewRepresentable {
    let season: DayCoverSeason
    var shown: () -> Void = {}

    final class Coordinator {}

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> NextDayFilmView {
        let view = NextDayFilmView()
        view.isUserInteractionEnabled = false
        view.shown = shown
        if let url = NextDayFilmFiles.url(for: season) {
            view.play(NextDayFilmPool.take(season) ?? NextDayFilmPlayer(item: AVPlayerItem(url: url)), from: url)
        }
        NextDayFilmPool.warm(season)
        return view
    }

    func updateUIView(_ uiView: NextDayFilmView, context: Context) {}

    static func dismantleUIView(_ uiView: NextDayFilmView, coordinator: Coordinator) {
        uiView.stop()
    }
}

enum NextDayFilmFiles {
    static func url(for season: DayCoverSeason) -> URL? {
        Bundle.main.url(forResource: season.filmName, withExtension: "mp4")
    }
}
