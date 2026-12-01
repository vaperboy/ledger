import SwiftUI
import QuartzCore
import Observation

/// Frame rate and dropped frames, measured with a display link, for checking smoothness on a real phone.
@MainActor @Observable final class FrameClock {
    static let shared = FrameClock()
    private(set) var fps: Double = 0
    private(set) var dropped: Int = 0
    private(set) var worstMs: Double = 0
    private(set) var recent: [Double] = []
    private(set) var expectedMs: Double = 8.33

    @ObservationIgnored private var link: CADisplayLink?
    @ObservationIgnored private var ticker: Ticker?
    @ObservationIgnored private var last: CFTimeInterval = 0
    @ObservationIgnored private var lastPublish: CFTimeInterval = 0
    @ObservationIgnored private var window: [(at: CFTimeInterval, missed: Int, ms: Double)] = []
    @ObservationIgnored private var frames: [Double] = []

    func start() {
        guard link == nil else { return }
        let t = Ticker { [weak self] link in self?.tick(link) }
        let l = CADisplayLink(target: t, selector: #selector(Ticker.fire(_:)))
        l.preferredFrameRateRange = CAFrameRateRange(minimum: 80, maximum: 120, preferred: 120)
        l.add(to: .main, forMode: .common)
        ticker = t
        link = l
        last = 0
        lastPublish = 0
    }

    func stop() {
        link?.invalidate()
        link = nil
        ticker = nil
        window.removeAll()
        frames.removeAll()
    }

    private func tick(_ link: CADisplayLink) {
        let now = link.timestamp
        defer { last = now }
        guard last > 0 else { return }
        let interval = now - last
        let expected = max(0.001, link.targetTimestamp - link.timestamp)
        let missed = max(0, Int((interval / expected).rounded()) - 1)
        let ms = interval * 1000
        window.append((now, missed, ms))
        while let first = window.first, now - first.at > 10 { window.removeFirst() }
        frames.append(ms)
        if frames.count > 60 { frames.removeFirst(frames.count - 60) }
        guard now - lastPublish >= 0.25 else { return }
        lastPublish = now
        let tail = frames.suffix(30)
        let mean = tail.reduce(0, +) / Double(max(1, tail.count))
        fps = mean > 0 ? 1000 / mean : 0
        dropped = window.reduce(0) { $0 + $1.missed }
        worstMs = window.map(\.ms).max() ?? 0
        recent = frames
        expectedMs = expected * 1000
    }

    private final class Ticker: NSObject {
        let handler: @MainActor (CADisplayLink) -> Void

        init(_ handler: @escaping @MainActor (CADisplayLink) -> Void) {
            self.handler = handler
        }

        @MainActor @objc func fire(_ link: CADisplayLink) {
            handler(link)
        }
    }
}

enum FrameMeter {
    static var isOn: Bool {
        UserDefaults.standard.bool(forKey: "ledger.frameMeter") || ProcessInfo.processInfo.arguments.contains("-frameMeter")
    }
}

struct FrameMeterOverlay: View {
    private let clock = FrameClock.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("\(Int(clock.fps)) fps")
                .font(.caption.weight(.semibold).monospacedDigit())
            Text("\(clock.dropped) dropped · worst \(Int(clock.worstMs)) ms")
                .font(.system(size: 9).monospacedDigit())
            Canvas { ctx, size in
                let barW = size.width / 60
                let limit = clock.expectedMs * 1.5
                for (i, ms) in clock.recent.enumerated() {
                    let h = min(size.height, size.height * ms / (clock.expectedMs * 4))
                    let rect = CGRect(x: CGFloat(i) * barW, y: size.height - h, width: max(1, barW - 0.5), height: h)
                    ctx.fill(Path(rect), with: .color(ms > limit ? Theme.loss : Theme.ink))
                }
            }
            .frame(height: 12)
        }
        .foregroundStyle(Theme.ink)
        .padding(.horizontal, 8)
        .frame(width: 136, height: 46, alignment: .leading)
        .background(Theme.page.opacity(0.86), in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.borderStrong, lineWidth: 1))
        .padding(.top, 8)
        .padding(.trailing, 8)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear { clock.start() }
        .onDisappear { clock.stop() }
    }
}
