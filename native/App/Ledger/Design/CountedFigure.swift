import SwiftUI

struct CountingText: View, Animatable {
    var shown: Double
    var format: (Double) -> String

    var animatableData: Double {
        get { shown }
        set { shown = newValue }
    }

    var body: some View {
        Text(format(shown)).monospacedDigit()
    }
}

private struct CountKey: Hashable {
    var value: Double
    var instant: Bool
}

struct CountedFigure: View {
    var value: Double
    var format: (Double) -> String
    var tint: Color? = nil
    var duration: Double = 0.4
    var delay: Double = 0
    var instant: Bool = false
    @State private var shown: Double
    /// False until the first value is in place, so a figure appearing in a list shows its final value without counting.
    @State private var settled: Bool = false

    init(value: Double, format: @escaping (Double) -> String, tint: Color? = nil, duration: Double = 0.4, delay: Double = 0, instant: Bool = false) {
        self.value = value
        self.format = format
        self.tint = tint
        self.duration = duration
        self.delay = delay
        self.instant = instant
        _shown = State(initialValue: value)
    }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let current: Double = (reduceMotion || instant) ? value : shown
        let key = CountKey(value: value, instant: instant)
        label(current)
            .task(id: key) { await count(to: key.value, instant: key.instant) }
    }

    @ViewBuilder private func label(_ current: Double) -> some View {
        if let tint {
            CountingText(shown: current, format: format).foregroundStyle(tint)
        } else {
            CountingText(shown: current, format: format)
        }
    }

    private func count(to target: Double, instant now: Bool) async {
        let from: Double = shown
        // The first appearance shows the final value; only a later change counts, and never in Low Power Mode or with Reduce Motion.
        guard settled else { settled = true; shown = target; return }
        if Motion.still(reduceMotion) || now || abs(from - target) < 0.0001 { shown = target; return }
        let start: Date = Date()
        let span: Double = min(duration, 0.35)
        while !Task.isCancelled {
            let t: Double = Date().timeIntervalSince(start) / span
            if t >= 1 { break }
            let eased: Double = 1 - pow(1 - t, 3)
            shown = from + (target - from) * eased
            try? await Task.sleep(nanoseconds: 33_000_000)
        }
        if !Task.isCancelled { shown = target }
    }
}
