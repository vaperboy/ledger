import SwiftUI
import AVFoundation

final class LoadingLoopView: UIView {
    override static var layerClass: AnyClass { AVPlayerLayer.self }

    var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
}

struct LoadingLoop: UIViewRepresentable {
    let url: URL
    var playing: Bool

    final class Coordinator {
        var player: AVQueuePlayer?
        var looper: AVPlayerLooper?
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> LoadingLoopView {
        let view = LoadingLoopView()
        view.isUserInteractionEnabled = false
        view.backgroundColor = .clear
        let player = AVQueuePlayer()
        player.isMuted = true
        player.volume = 0
        player.preventsDisplaySleepDuringVideoPlayback = false
        player.audiovisualBackgroundPlaybackPolicy = .pauses
        let item = AVPlayerItem(url: url)
        context.coordinator.looper = AVPlayerLooper(player: player, templateItem: item)
        context.coordinator.player = player
        view.playerLayer.player = player
        view.playerLayer.videoGravity = .resizeAspectFill
        if playing { player.play() }
        return view
    }

    func updateUIView(_ uiView: LoadingLoopView, context: Context) {
        guard let player = context.coordinator.player else { return }
        if playing { player.play() } else { player.pause() }
    }

    static func dismantleUIView(_ uiView: LoadingLoopView, coordinator: Coordinator) {
        coordinator.player?.pause()
        coordinator.looper?.disableLooping()
        uiView.playerLayer.player = nil
        coordinator.looper = nil
        coordinator.player = nil
    }
}

struct LoadingBackdrop: View {
    var playing: Bool

    private static let loopURL: URL? = Bundle.main.url(forResource: "LoadingLoop", withExtension: "mp4")

    var body: some View {
        ZStack {
            if let url = Self.loopURL {
                LoadingLoop(url: url, playing: playing)
            } else {
                MBGround()
            }
            LinearGradient(
                stops: [
                    .init(color: MB.groundDeep.opacity(0.55), location: 0),
                    .init(color: MB.groundDeep.opacity(0.25), location: 0.35),
                    .init(color: MB.groundDeep.opacity(0.8), location: 0.75),
                    .init(color: MB.groundDeep.opacity(0.96), location: 1)
                ],
                startPoint: .top, endPoint: .bottom)
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

struct LoadingProgressLine: View {
    var fraction: Double

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(MB.hair)
                Capsule().fill(MB.brassHi).frame(width: proxy.size.width * min(1, max(0, fraction)))
            }
        }
        .frame(height: MB.Stroke.rim)
        .accessibilityHidden(true)
    }
}

enum LoadingTips {
    static let all: [String] = [
        "Tap Next day on Home to play the day. Week by week, your companies grow.",
        "Marketing opens at level 2. Run a small ad to bring in more customers.",
        "The Store opens at level 3. Open boxes there and spend gold on plans and looks.",
        "Managers unlock at level 4. Hire one on a company's Manage page to run it day to day.",
        "Level 5 opens the Phone: your inbox, news and every app in one place.",
        "Suppliers open at level 6. Each company chooses one supplier for each good it uses.",
        "Insurance opens at level 6. Cover your companies against fire, theft and lawsuits.",
        "Auctions open at level 7. List one of your artifacts or bid on another player's piece.",
        "Rivals open at level 8. Open one to see how they price and answer their moves.",
        "Group opens at level 10. It shows all your companies, and their cash, as one group.",
        "Rankings open at level 11. Climb the board to bring in customers.",
        "Market research opens at level 12. Study a market before you spend on it.",
        "The Marketplace opens at level 13. Buy used items from private sellers and haggle.",
        "The weekly plan opens at level 14. Pick one thing each company focuses on this week.",
        "Big trades open at level 16: hotels, store chains and factories."
    ]

    static func pick(launch: Int) -> String { all[((launch % all.count) + all.count) % all.count] }

    private static let counterKey = "ledger.loadingTip"

    @MainActor static let tonight: String = {
        let n: Int = UserDefaults.standard.integer(forKey: counterKey)
        UserDefaults.standard.set(n + 1, forKey: counterKey)
        return pick(launch: n)
    }()
}
