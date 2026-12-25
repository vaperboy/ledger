import SwiftUI

extension MBMotion {
    static var count: Animation { timed(.easeOut, 0.7).speed(speed) }
    static var pulse: Animation { timed(.easeOut, 0.45).speed(speed) }
    static var fillIn: Animation { timed(.easeOut, 0.6).speed(speed) }
}

private struct MBCountFrame<Content: View>: View, Animatable {
    var value: Double
    let content: (Double) -> Content

    var animatableData: Double {
        get { value }
        set { value = newValue }
    }

    var body: some View { content(value) }
}

struct MBCountUp<Content: View>: View {
    let value: Double
    let content: (Double) -> Content

    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @Environment(\.mbScrolling) private var scrolling
    @State private var shown: Double
    @State private var appeared = false

    init(value: Double, from: Double? = nil, @ViewBuilder content: @escaping (Double) -> Content) {
        self.value = value
        self.content = content
        _shown = State(initialValue: MBMotionContext.shared.reduceMotion ? value : from ?? value)
    }

    var body: some View {
        MBCountFrame(value: shown, content: content)
            .onAppear {
                guard !appeared else { return }
                appeared = true
                guard shown != value else { return }
                if reduceMotion || scrolling {
                    shown = value
                    return
                }
                DispatchQueue.main.async {
                    withAnimation(MBMotion.count) { shown = value }
                }
            }
            .onChange(of: value) { _, new in
                if reduceMotion {
                    shown = new
                } else {
                    withAnimation(MBMotion.count) { shown = new }
                }
            }
    }
}

struct MBCountText: View {
    let value: Double
    var format: (Double) -> String = { (v: Double) -> String in String(Int(v.rounded())) }

    var body: some View {
        MBCountUp(value: value) { (v: Double) in
            Text(format(v)).monospacedDigit()
        }
    }
}

private struct MBSuccessPulse<Trigger: Equatable>: ViewModifier {
    var trigger: Trigger
    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @State private var lit = false

    func body(content: Content) -> some View {
        content
            .scaleEffect(lit && !reduceMotion ? 1.06 : 1)
            .brightness(lit ? 0.12 : 0)
            .onChange(of: trigger) { _, _ in
                withAnimation(MBMotion.flashIn) { lit = true }
                Task { @MainActor in
                    await MBMotion.sleep(0.12)
                    withAnimation(MBMotion.pulse) { lit = false }
                }
            }
    }
}

extension View {
    func mbSuccessPulse<Trigger: Equatable>(_ trigger: Trigger) -> some View {
        modifier(MBSuccessPulse(trigger: trigger))
    }
}
