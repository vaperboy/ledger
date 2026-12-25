import Observation
import SwiftUI

@MainActor @Observable
final class MBAmbient {
    static let shared = MBAmbient()
    static let parked: MBAmbient = {
        let a = MBAmbient()
        a.sceneActive = false
        return a
    }()

    var covered: Bool = false
    var dayTurning: Bool = false
    var scrolling: Bool = false
    var sceneActive: Bool = true
    var phase: MBDayPhase = .day

    var loops: Bool { MBMotionContext.shared.decorates && !TestHooks.shared.calm }

    var isRunning: Bool {
        loops && sceneActive && !covered && !dayTurning && !scrolling
    }

    @ObservationIgnored private var clock: Task<Void, Never>?
    @ObservationIgnored private var scrollEnd: Task<Void, Never>?

    func dayTurned() {
        setPhase(.morning)
        clock?.cancel()
        clock = Task { [weak self] in
            var foreground = 0
            while !Task.isCancelled && foreground < 180 {
                try? await Task.sleep(for: .seconds(1))
                guard let self, !Task.isCancelled else { return }
                guard self.sceneActive else { continue }
                foreground += 1
                if foreground == 45 { self.setPhase(.day) }
                if foreground == 180 { self.setPhase(.evening) }
            }
        }
    }

    func dayTurnBegan() {
        clock?.cancel()
        setPhase(.night)
    }

    func dawn() {
        clock?.cancel()
        setPhase(.dawn)
    }

    func scrollPhaseChanged(idle: Bool) {
        scrollEnd?.cancel()
        if idle {
            scrollEnd = Task { [weak self] in
                try? await Task.sleep(for: .seconds(0.4))
                guard !Task.isCancelled else { return }
                self?.scrolling = false
            }
        } else {
            scrolling = true
        }
    }

    private func setPhase(_ p: MBDayPhase) {
        if MBMotionContext.shared.reduceMotion {
            withAnimation(MBMotion.fade) { phase = p }
        } else {
            phase = p
        }
    }
}

private struct MBAmbientKey: EnvironmentKey {
    static var defaultValue: MBAmbient { MainActor.assumeIsolated { MBAmbient.shared } }
}

extension EnvironmentValues {
    var mbAmbient: MBAmbient {
        get { self[MBAmbientKey.self] }
        set { self[MBAmbientKey.self] = newValue }
    }
}

@MainActor @Observable
final class MBSheenTurns {
    static let shared = MBSheenTurns()

    private(set) var queue: [UUID] = []
    private(set) var current: UUID?

    func request(_ id: UUID) {
        if !queue.contains(id) && current != id { queue.append(id) }
        advance()
    }

    func release(_ id: UUID) {
        queue.removeAll { $0 == id }
        if current == id { current = nil }
        advance()
    }

    func granted(_ id: UUID) -> Bool { current == id }

    private func advance() {
        guard current == nil, let next = queue.first else { return }
        queue.removeFirst()
        current = next
    }
}

private struct MBLoop: ViewModifier {
    let duration: Double
    let enabled: Bool
    let apply: (Content, Double) -> AnyView
    @Environment(\.mbAmbient) private var ambient
    @State private var visible = false
    @State private var value: Double = 0

    private var running: Bool { enabled && visible && ambient.isRunning }

    func body(content: Content) -> some View {
        apply(content, value)
            .onScrollVisibilityChange(threshold: 0.2) { visible = $0 }
            .onAppear { visible = true }
            .onDisappear { visible = false }
            .task(id: running) {
                guard running else {
                    withAnimation(.easeOut(duration: 0.2)) { value = 0 }
                    return
                }
                await MBMotion.sleep(MBMotion.loopStart)
                guard !Task.isCancelled else { return }
                withAnimation(.easeInOut(duration: duration).repeatForever(autoreverses: true)) { value = 1 }
            }
    }
}

private struct MBTickerLoop: ViewModifier {
    let rowWidth: CGFloat
    let speed: CGFloat
    @Environment(\.mbAmbient) private var ambient
    @State private var visible = false
    @State private var offset: CGFloat = 0

    private var running: Bool { visible && rowWidth > 0 && ambient.isRunning }

    func body(content: Content) -> some View {
        content
            .offset(x: offset)
            .onScrollVisibilityChange(threshold: 0.2) { visible = $0 }
            .onAppear { visible = true }
            .onDisappear { visible = false }
            .task(id: running) {
                withTransaction(Transaction(animation: nil)) { offset = 0 }
                guard running else { return }
                await MBMotion.sleep(MBMotion.loopStart)
                guard !Task.isCancelled else { return }
                withAnimation(.linear(duration: rowWidth / speed).repeatForever(autoreverses: false)) { offset = -rowWidth }
            }
    }
}

private struct MBSheen: ViewModifier {
    let cornerRadius: CGFloat
    let period: Double
    @Environment(\.mbAmbient) private var ambient
    @State private var visible = false
    @State private var progress: Double = -0.4
    @State private var id = UUID()

    private var running: Bool { visible && ambient.isRunning }

    func body(content: Content) -> some View {
        content
            .overlay {
                GeometryReader { geo in
                    LinearGradient(
                        colors: [.clear, Color.white.opacity(0.18), .clear],
                        startPoint: UnitPoint(x: 0, y: 0.43),
                        endPoint: UnitPoint(x: 1, y: 0.57)
                    )
                    .frame(width: geo.size.width * 0.4)
                    .offset(x: geo.size.width * progress)
                }
                .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                .allowsHitTesting(false)
            }
            .onScrollVisibilityChange(threshold: 0.2) { visible = $0 }
            .onAppear { visible = true }
            .onDisappear { visible = false }
            .task(id: running) {
                guard running else {
                    progress = -0.4
                    return
                }
                let turns = MBSheenTurns.shared
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(period))
                    if Task.isCancelled { break }
                    turns.request(id)
                    while !Task.isCancelled && !turns.granted(id) {
                        try? await Task.sleep(for: .milliseconds(100))
                    }
                    if Task.isCancelled { break }
                    progress = -0.4
                    withAnimation(.easeInOut(duration: 1.2)) { progress = 1.4 }
                    try? await Task.sleep(for: .seconds(1.2))
                    turns.release(id)
                    progress = -0.4
                }
                turns.release(id)
                progress = -0.4
            }
    }
}

extension View {
    func mbTickerLoop(rowWidth: CGFloat, speed: CGFloat = 28) -> some View {
        modifier(MBTickerLoop(rowWidth: rowWidth, speed: speed))
    }

    func mbBreathe(opacity: ClosedRange<Double> = 1...1, enabled: Bool = true) -> some View {
        modifier(MBLoop(duration: 2.1, enabled: enabled) { content, v in
            AnyView(
                content
                    .brightness(0.07 * v)
                    .opacity(opacity.lowerBound + (opacity.upperBound - opacity.lowerBound) * v)
            )
        })
    }

    func mbAmbientPulse(scale: CGFloat = 1.35, opacity: Double = 0.5, period: Double = 2.8) -> some View {
        modifier(MBLoop(duration: period / 2, enabled: true) { content, v in
            AnyView(
                content
                    .scaleEffect(1 + (scale - 1) * v)
                    .opacity(1 + (opacity - 1) * v)
            )
        })
    }

    func mbBob(period: Double, rise: CGFloat = 7) -> some View {
        modifier(MBLoop(duration: period / 2, enabled: true) { content, v in
            AnyView(content.offset(y: -rise * v))
        })
    }

    func mbLiveDot() -> some View {
        modifier(MBLoop(duration: 1.6, enabled: true) { content, v in
            AnyView(content.opacity(1 - 0.6 * v))
        })
    }

    func mbSheen(cornerRadius: CGFloat, period: Double = 6) -> some View {
        modifier(MBSheen(cornerRadius: cornerRadius, period: period))
    }

    func mbSealShimmer() -> some View {
        modifier(MBLoop(duration: 1.8, enabled: true) { content, v in
            AnyView(content.brightness(0.12 * v))
        })
    }
}
