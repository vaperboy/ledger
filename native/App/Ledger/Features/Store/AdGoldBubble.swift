import SwiftUI
import Simulation

/// The small floating "watch an ad for gold" button, on Home and the Store tab only.
/// Hidden while a popup or sheet is open, while an ad runs, for administrators and where no ad can be shown.
struct AdGoldBubble: View {
    @Environment(\.popupHost) private var host
    @StateObject private var spare = PopupHost()

    var body: some View {
        AdGoldBubbleBody(host: host ?? spare)
    }
}

private struct AdGoldBubbleBody: View {
    @ObservedObject var host: PopupHost
    @Environment(GameStore.self) private var store
    @Environment(AdCoordinator.self) private var ads
    private let session = StoreSession.shared
    @State private var busy = false
    @State private var paid: Int?
    @State private var waitUntil: Date?

    private var hidden: Bool {
        !ads.available || ads.isShowing || session.isAdmin || store.popupOpen || !host.gathered().isEmpty
    }

    var body: some View {
        Group {
            if !hidden { bubble }
        }
        .animation(MBMotion.fade, value: hidden)
    }

    /// When the next ad can pay: the server's time, or a wait the server just named.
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
            HStack(spacing: 6) {
                if busy {
                    MBLoadingDots(color: MB.brassHi)
                } else if let paid {
                    Text("+\(paid)").mbText(.buttonS)
                    MBIconView(.coin, size: 16, color: MB.brassHi)
                } else if left == 0 {
                    MBIconView(.calendar, size: 14, color: MB.brassHi)
                    Text("Tomorrow").mbText(.buttonS)
                } else if let waiting {
                    MBIconView(.hourglass, size: 14, color: MB.brassHi)
                    TimelineView(.periodic(from: .now, by: 1)) { (tl: TimelineViewDefaultContext) in
                        Text(Self.clock(waiting.timeIntervalSince(tl.date))).mbText(.buttonS).monospacedDigit()
                    }
                } else {
                    MBIconView(.play, size: 14, color: MB.brassHi)
                    Text("+\(gold)").mbText(.buttonS)
                    MBIconView(.coin, size: 16, color: MB.brassHi)
                }
            }
            .padding(.horizontal, 14)
            .frame(height: 40)
            .background(Capsule().fill(MB.chromeTop))
            .overlay(Capsule().strokeBorder(MB.brassEdge, lineWidth: MB.Stroke.hair))
            .mbLift(.chrome)
        }
        .buttonStyle(MBPressStyle())
        .disabled(!ready)
        .opacity(ready || paid != nil || busy ? 1 : 0.4)
        .transition(.opacity)
        .accessibilityLabel(label(left: left, gold: gold, next: waiting))
        .accessibilityIdentifier("ad-gold-bubble")
    }

    private func label(left: Int, gold: Int, next: Date?) -> String {
        if left == 0 { return "Ad gold: back tomorrow" }
        if let next { return "Next ad for gold in " + Self.clock(next.timeIntervalSince(Date())) }
        return "Watch an ad for \(StoreText.gold(gold)). \(left) left today."
    }

    static func clock(_ seconds: TimeInterval) -> String {
        let s: Int = max(0, Int(seconds.rounded(.up)))
        return "\(s / 60):" + String(format: "%02d", s % 60)
    }

    private func watch() {
        busy = true
        Task {
            guard await ads.watchForGold() else { busy = false; return }
            let out: StoreSession.AdGold = await session.claimAdGold()
            busy = false
            switch out {
            case .paid(let n):
                paid = n
                try? await Task.sleep(nanoseconds: 2_000_000_000)
                paid = nil
            case .wait(let s):
                waitUntil = Date().addingTimeInterval(TimeInterval(s))
            case .doneToday, .failed:
                break
            }
        }
    }
}
