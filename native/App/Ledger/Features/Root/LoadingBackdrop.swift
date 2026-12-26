import SwiftUI
import GameCore
import AVFoundation
import UIKit
import Businesses

final class LoadingLoopView: UIView {
    override static var layerClass: AnyClass { AVPlayerLayer.self }

    var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
}

@MainActor
final class LoadingFilm {
    let player: AVQueuePlayer
    let looper: AVPlayerLooper

    private init(asset: AVURLAsset) {
        let player = AVQueuePlayer()
        player.isMuted = true
        player.volume = 0
        player.preventsDisplaySleepDuringVideoPlayback = false
        player.audiovisualBackgroundPlaybackPolicy = .pauses
        self.looper = AVPlayerLooper(player: player, templateItem: AVPlayerItem(asset: asset))
        self.player = player
    }

    static func prepare(_ url: URL) async -> LoadingFilm? {
        let asset = AVURLAsset(url: url)
        guard (try? await asset.load(.isPlayable)) == true else { return nil }
        _ = try? await asset.load(.tracks, .duration)
        return Task.isCancelled ? nil : LoadingFilm(asset: asset)
    }
}

struct LoadingLoop: UIViewRepresentable {
    let film: LoadingFilm
    var playing: Bool

    func makeUIView(context: Context) -> LoadingLoopView {
        let view = LoadingLoopView()
        view.isUserInteractionEnabled = false
        view.backgroundColor = .clear
        view.playerLayer.player = film.player
        view.playerLayer.videoGravity = .resizeAspectFill
        if playing { film.player.play() }
        return view
    }

    func updateUIView(_ uiView: LoadingLoopView, context: Context) {
        if playing { film.player.play() } else { film.player.pause() }
    }

    static func dismantleUIView(_ uiView: LoadingLoopView, coordinator: ()) {
        uiView.playerLayer.player?.pause()
        uiView.playerLayer.player = nil
    }
}

struct LoadingBackdrop: View {
    var playing: Bool
    var menuReady: Bool

    @State private var film: LoadingFilm?

    private static let loopURL: URL? = Bundle.main.url(forResource: "LoadingLoop", withExtension: "mp4")
    private static let still: UIImage? = Bundle.main.path(forResource: "LoadingStill", ofType: "jpg").flatMap { UIImage(contentsOfFile: $0) }

    private var wantsFilm: Bool { playing && !menuReady }

    var body: some View {
        ZStack {
            if let still = Self.still {
                Color.clear.overlay { Image(uiImage: still).resizable().scaledToFill() }.clipped()
            } else {
                MBGround()
            }
            if let film {
                LoadingLoop(film: film, playing: playing)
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
        .task(id: wantsFilm) { await prepareFilm() }
    }

    private func prepareFilm() async {
        guard wantsFilm, film == nil, let url = Self.loopURL else { return }
        await MBMotion.sleep(0.05)
        guard !Task.isCancelled else { return }
        let made = await LoadingFilm.prepare(url)
        guard !Task.isCancelled else { return }
        film = made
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
    static let all: [String] = tips.filter { (tip: String) -> Bool in
        (LaterFeatures.offers(.marketResearch) || !tip.hasPrefix("Market research"))
            && (LaterFeatures.offers(.weeklyPlan) || !tip.hasPrefix("The weekly plan"))
    }

    private static let tips: [String] = [
        "Tap Next day on Home to play the day. Week by week, your companies grow.",
        "Run a small ad on a company's Marketing page to bring in more customers.",
        "Hire a manager on a company's Manage page to run it day to day.",
        "The Phone holds your inbox, news and every app in one place.",
        "Every company buys from suppliers. Compare them to pay less or get goods sooner.",
        "Insurance covers your companies against fire, theft and lawsuits.",
        "The Marketplace has used items from other players. Find a bargain and haggle.",
        "\(opening(.store, "The Store opens")). Open boxes there and spend gold on plans and looks.",
        "\(opening(.auctions, "Auctions open")). List one of your artifacts or bid on another player's piece.",
        "\(opening(.rivals, "Rivals open")). Open one to see how they price and answer their moves.",
        "\(opening(.group, "Group opens")). It shows all your companies as one group.",
        "\(opening(.rankings, "Rankings open")). Climb the board to bring in customers.",
        "\(opening(.research, "Market research opens")). Study a market before you spend on it.",
        "\(opening(.weeklyPlan, "The weekly plan opens")). Pick one thing each company focuses on this week.",
        "\(opening(.bigTrades, "Big trades open")): hotels, store chains and factories."
    ]

    private static func opening(_ f: LevelFeature, _ start: String) -> String { "\(start) at level \(FeatureUnlocks.unlockLevel(f))" }

    static func pick(launch: Int) -> String { all[((launch % all.count) + all.count) % all.count] }

    private static let counterKey = "ledger.loadingTip"

    @MainActor static let tonight: String = {
        let n: Int = UserDefaults.standard.integer(forKey: counterKey)
        UserDefaults.standard.set(n + 1, forKey: counterKey)
        return pick(launch: n)
    }()
}
