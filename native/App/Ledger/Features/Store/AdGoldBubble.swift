import SwiftUI
import Simulation
import GameCore

struct AdGoldBubble: View {
    var listed = false
    @Environment(\.mbPopupHost) private var host
    @StateObject private var spare = MBPopupHost()

    var body: some View {
        AdGoldBubbleBody(host: host ?? spare, listed: listed)
    }
}

private struct AdGoldBubbleBody: View {
    @ObservedObject var host: MBPopupHost
    var listed: Bool
    @Environment(GameStore.self) private var store
    @Environment(AdCoordinator.self) private var ads
    @Environment(OnlineSession.self) private var online
    private let session = StoreSession.shared
    @Environment(\.dynamicTypeSize) private var type
    @State private var busy = false
    @State private var paid: Int?
    @State private var waitUntil: Date?
    @State private var missed: String?

    private var hidden: Bool {
        !ads.available || ads.isShowing || session.adminPowers || covered || (session.isServerBacked && !online.isLinked)
    }

    private var covered: Bool { !listed && (store.popupOpen || !host.gathered().isEmpty) }

    var body: some View {
        Group {
            if !hidden {
                bubble
            } else if listed && !ads.isShowing {
                Text("Not now").mbText(.caption, color: MB.inkSoft)
            }
        }
        .animation(MBMotion.fade, value: hidden)
    }

    private func nextAt(_ now: Date) -> Date? {
        let server: Date? = session.adTerms?.nextAt.map { (t: Double) -> Date in Date(timeIntervalSince1970: t) }
        let skew: TimeInterval = TrustedClock.now().timeIntervalSince(now)
        let local: Date? = server.map { (d: Date) -> Date in d.addingTimeInterval(-skew) }
        let soonest: Date? = [local, waitUntil].compactMap { $0 }.max()
        guard let s = soonest, s > now else { return nil }
        return s
    }

    private var bubble: some View {
        let terms: ServerStoreInfo.AdTerms? = session.adTerms
        let left: Int = terms?.left ?? 1
        let gold: Int = terms?.gold ?? 1
        let waiting: Date? = nextAt(Date())
        let ready: Bool = left > 0 && waiting == nil && !busy && (session.canSpend || !session.isServerBacked)
        return Button { watch() } label: {
            HStack(spacing: MB.Space.snug) {
                if busy {
                    MBLoadingDots(color: MB.brassHi)
                } else if let missed {
                    Text(missed).mbText(.buttonS)
                } else if let paid {
                    Text("+\(paid)").mbText(.buttonS)
                    MBIconView(.coin, size: 16, color: MB.brassHi)
                } else if left == 0 {
                    MBIconView(.clock, size: 14, color: MB.brassHi)
                    Text(RealTimeWords.wait(Self.untilMidnight)).mbText(.buttonS)
                } else if let waiting {
                    MBIconView(.hourglass, size: 14, color: MB.brassHi)
                    TimelineView(.periodic(from: .now, by: 1)) { (tl: TimelineViewDefaultContext) in
                        Text(Self.clock(waiting.timeIntervalSince(tl.date))).mbText(.buttonS).monospacedDigit()
                    }
                } else {
                    MBIconView(.play, size: 14, color: MB.brassHi)
                    Text(type.isAccessibilitySize ? "+\(gold)" : "Watch ad +\(gold)").mbText(.buttonS)
                }
            }
            .padding(.horizontal, MB.Space.s)
            .frame(minHeight: 40)
            .background(Capsule().fill(MB.chromeTop))
            .overlay(Capsule().strokeBorder(MB.brassEdge, lineWidth: MB.Stroke.hair))
            .mbLift(.chrome)
            .frame(minHeight: MB.Space.touch)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .disabled(!ready)
        .opacity(ready || paid != nil || busy || missed != nil ? 1 : 0.4)
        .transition(.opacity)
        .accessibilityLabel(missed ?? label(left: left, gold: gold, next: waiting))
        .accessibilityIdentifier("ad-gold-bubble")
    }

    private func label(left: Int, gold: Int, next: Date?) -> String {
        if left == 0 { return "Ad gold: back in " + RealTimeWords.wait(Self.untilMidnight) + ", real time" }
        if let next { return "Next ad for gold in " + Self.clock(next.timeIntervalSince(Date())) }
        return "Watch an ad for \(StoreText.gold(gold)). \(left) left today."
    }

    static var untilMidnight: Double { 86_400 - Date().timeIntervalSince1970.truncatingRemainder(dividingBy: 86_400) }

    static func clock(_ seconds: TimeInterval) -> String {
        let s: Int = max(0, Int(seconds.rounded(.up)))
        return "\(s / 60):" + String(format: "%02d", s % 60)
    }

    private func watch() {
        busy = true
        Task {
            let proof: AdVerification? = await session.adVerification()
            guard await ads.watchForGold(verification: proof) else { busy = false; await say("Ad did not finish"); return }
            let out: StoreSession.AdGold = await session.claimAdGold(claim: proof?.claim)
            busy = false
            switch out {
            case .paid(let n):
                paid = n
                try? await Task.sleep(nanoseconds: 2_000_000_000)
                paid = nil
            case .wait(let s):
                waitUntil = Date().addingTimeInterval(TimeInterval(s))
            case .doneToday:
                break
            case .checking:
                await say("Still checking")
            case .failed:
                await say("Not paid. Try later")
            }
        }
    }

    private func say(_ line: String) async {
        missed = line
        try? await Task.sleep(nanoseconds: 2_500_000_000)
        missed = nil
    }
}
