import SwiftUI
import AVFoundation
import UIKit
import Simulation

enum BoxOpenFilmFile {
    static func url(_ kind: BoxKind) -> URL? { ArtIndex.clip(BoxPicture.name(kind) + ".open.mp4") }
}

final class BoxOpenFilmView: UIView {
    override static var layerClass: AnyClass { AVPlayerLayer.self }

    var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
}

struct BoxOpenFilm: UIViewRepresentable {
    let url: URL
    var finished: () -> Void

    final class Coordinator {
        var player: AVPlayer?
        var observer: NSObjectProtocol?
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> BoxOpenFilmView {
        let view = BoxOpenFilmView()
        view.isUserInteractionEnabled = false
        let item = AVPlayerItem(url: url)
        let player = AVPlayer(playerItem: item)
        player.isMuted = true
        player.preventsDisplaySleepDuringVideoPlayback = false
        context.coordinator.observer = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main) { _ in finished() }
        context.coordinator.player = player
        view.playerLayer.player = player
        view.playerLayer.videoGravity = .resizeAspect
        player.play()
        return view
    }

    func updateUIView(_ uiView: BoxOpenFilmView, context: Context) {}

    static func dismantleUIView(_ uiView: BoxOpenFilmView, coordinator: Coordinator) {
        coordinator.player?.pause()
        if let o = coordinator.observer { NotificationCenter.default.removeObserver(o) }
        uiView.playerLayer.player = nil
        coordinator.player = nil
    }
}

struct BoxOpenFilmLayer: View {
    var kind: BoxKind
    var opening: Int
    var playing: Bool
    var calm: Bool
    @State private var done = false

    var body: some View {
        Group {
            if playing, !calm, !done, let url = BoxOpenFilmFile.url(kind) {
                BoxOpenFilm(url: url, finished: { done = true })
                    .id(opening)
                    .transition(.opacity)
                    .accessibilityHidden(true)
            }
        }
        .onChange(of: opening) { _, _ in done = false }
    }
}
