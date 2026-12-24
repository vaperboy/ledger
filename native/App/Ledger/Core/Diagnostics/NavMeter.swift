import SwiftUI
import QuartzCore
import Observation

@MainActor @Observable
final class NavMeter {
    static let shared = NavMeter()
    static let argument = "-ui-perf"
    static let window: CFTimeInterval = 0.8
    nonisolated static let slow: Double = 1.5

    static var isOn: Bool { ProcessInfo.processInfo.arguments.contains(argument) }

    private(set) var line: String = "0;none;0;0"
    @ObservationIgnored private var count: Int = 0
    @ObservationIgnored private var link: CADisplayLink?
    @ObservationIgnored private var kind: String = ""
    @ObservationIgnored private var began: CFTimeInterval = 0
    @ObservationIgnored private var last: CFTimeInterval = 0
    @ObservationIgnored private var first: Double?
    @ObservationIgnored private var late: Double = 0

    static func begin(_ kind: String) {
        #if DEBUG
        if isOn { shared.start(kind) }
        #endif
    }

    nonisolated static func hitch(interval: Double, expected: Double) -> Double {
        interval > expected * slow ? interval - expected : 0
    }

    private func start(_ kind: String) {
        link?.invalidate()
        self.kind = kind
        began = CACurrentMediaTime()
        last = 0
        first = nil
        late = 0
        let made = CADisplayLink(target: NavMeterTicker { [weak self] (link: CADisplayLink) in self?.tick(link) }, selector: #selector(NavMeterTicker.fire(_:)))
        made.preferredFrameRateRange = CAFrameRateRange(minimum: 80, maximum: 120, preferred: 120)
        made.add(to: .main, forMode: .common)
        link = made
    }

    private func tick(_ link: CADisplayLink) {
        let now: CFTimeInterval = CACurrentMediaTime()
        let expected: Double = max(0.001, link.targetTimestamp - link.timestamp)
        if last > 0 {
            if first == nil { first = (now - began) * 1000 }
            late += Self.hitch(interval: now - last, expected: expected)
        }
        last = now
        let spent: CFTimeInterval = now - began
        guard spent >= Self.window else { return }
        link.invalidate()
        self.link = nil
        count += 1
        line = "\(count);\(kind);\(first ?? 0);\(late * 1000 / spent)"
    }
}

@MainActor
private final class NavMeterTicker: NSObject {
    private let handler: @MainActor (CADisplayLink) -> Void

    init(_ handler: @escaping @MainActor (CADisplayLink) -> Void) { self.handler = handler }

    @objc func fire(_ link: CADisplayLink) { handler(link) }
}

struct NavMeterProbe: View {
    var body: some View {
        Color.clear
            .frame(width: 1, height: 1)
            .allowsHitTesting(false)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(NavMeter.shared.line)
            .accessibilityIdentifier("nav-meter")
    }
}
