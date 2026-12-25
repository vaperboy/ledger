import SwiftUI

struct MBPressEffect: ViewModifier {
    var pressed: Bool

    func body(content: Content) -> some View {
        content
            .scaleEffect(pressed ? 0.97 : 1)
            .animation(pressed ? MBMotion.pressDown : MBMotion.release, value: pressed)
    }
}

private struct MBStagger: ViewModifier {
    var index: Int
    @Environment(\.mbMotion) private var motion
    @Environment(\.mbScrolling) private var scrolling
    @State private var shown = false

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown || motion.reduceMotion ? 0 : 8)
            .onAppear {
                if scrolling {
                    var instant = Transaction()
                    instant.disablesAnimations = true
                    withTransaction(instant) { shown = true }
                    return
                }
                let delay = MBMotion.staggerDelay(index: index, reduceMotion: motion.reduceMotion)
                withAnimation(MBMotion.enter.delay(delay)) { shown = true }
            }
    }
}

private struct MBCardShift: ViewModifier {
    var p: Double
    var from: Double = 0.96

    func body(content: Content) -> some View {
        content
            .opacity(p)
            .offset(y: 24 * (1 - p))
            .scaleEffect(from + (1 - from) * p)
    }
}

private struct MBToastShift: ViewModifier {
    var p: Double

    func body(content: Content) -> some View {
        content
            .opacity(p)
            .offset(y: 24 * (1 - p))
            .scaleEffect(0.96 + 0.04 * p)
    }
}

private struct MBToastExit: ViewModifier {
    var p: Double

    func body(content: Content) -> some View {
        content
            .opacity(p)
            .offset(y: 16 * (1 - p))
    }
}

@MainActor
extension AnyTransition {
    static var mbCard: AnyTransition {
        if MBMotionContext.shared.reduceMotion { return .opacity.animation(MBMotion.fade) }
        return .asymmetric(
            insertion: .modifier(active: MBCardShift(p: 0), identity: MBCardShift(p: 1)).animation(MBMotion.enter),
            removal: .modifier(active: MBCardShift(p: 0), identity: MBCardShift(p: 1)).animation(MBMotion.exit)
        )
    }

    static var mbReward: AnyTransition {
        if MBMotionContext.shared.reduceMotion { return .opacity.animation(MBMotion.fade) }
        return .asymmetric(
            insertion: .modifier(active: MBCardShift(p: 0, from: 0.92), identity: MBCardShift(p: 1, from: 0.92)).animation(MBMotion.reward),
            removal: .modifier(active: MBCardShift(p: 0), identity: MBCardShift(p: 1)).animation(MBMotion.exit)
        )
    }

    static var mbSheet: AnyTransition {
        if MBMotionContext.shared.reduceMotion { return .opacity.animation(MBMotion.fade) }
        return .asymmetric(
            insertion: .move(edge: .bottom).animation(MBMotion.enter),
            removal: .move(edge: .bottom).animation(MBMotion.exit)
        )
    }

    static var mbPage: AnyTransition {
        if MBMotionContext.shared.reduceMotion { return .opacity.animation(MBMotion.fade) }
        return .asymmetric(
            insertion: .move(edge: .trailing).animation(MBMotion.enter),
            removal: .move(edge: .trailing).animation(MBMotion.exit)
        )
    }

    static var mbToast: AnyTransition {
        if MBMotionContext.shared.reduceMotion { return .opacity.animation(MBMotion.fade) }
        return .asymmetric(
            insertion: .modifier(active: MBToastShift(p: 0), identity: MBToastShift(p: 1)).animation(MBMotion.enter),
            removal: .modifier(active: MBToastExit(p: 0), identity: MBToastExit(p: 1)).animation(MBMotion.exit)
        )
    }
}

private struct MBDrawOnView<S: Shape>: View {
    var shape: S
    @Environment(\.mbMotion) private var motion
    @State private var p: Double = 0

    var body: some View {
        shape
            .trim(from: 0, to: motion.reduceMotion ? 1 : p)
            .opacity(motion.reduceMotion ? p : 1)
            .onAppear { withAnimation(motion.reduceMotion ? MBMotion.fade : MBMotion.draw) { p = 1 } }
    }
}

private struct MBSealLand: ViewModifier {
    var trigger: Bool
    @Environment(\.mbMotion) private var motion
    @State private var landed = false
    @State private var specks = false

    func body(content: Content) -> some View {
        content
            .scaleEffect(landed || motion.reduceMotion ? 1 : 1.3)
            .opacity(landed ? 1 : 0)
            .overlay {
                if !motion.reduceMotion {
                    ZStack {
                        ForEach(0..<8, id: \.self) { i in
                            let a = Double(i) * .pi / 4
                            Circle()
                                .fill(MB.brassHi)
                                .frame(width: 3, height: 3)
                                .offset(x: specks ? 24 * cos(a) : 0, y: specks ? 24 * sin(a) : 0)
                                .opacity(specks ? 0 : 1)
                        }
                    }
                    .opacity(specks || landed ? 1 : 0)
                    .allowsHitTesting(false)
                }
            }
            .onChange(of: trigger) { _, on in
                guard on else { return }
                MBHaptics.play(.sealThud)
                MBSound.play(.stamp)
                withAnimation(motion.reduceMotion ? MBMotion.fade : MBMotion.reward) { landed = true }
                guard !motion.reduceMotion else { return }
                Task { @MainActor in
                    await MBMotion.sleep(0.30)
                    withAnimation(MBMotion.timed(.easeOut, MBMotion.medium).speed(MBMotion.speed)) { specks = true }
                }
            }
    }
}

private struct MBCrestPop: ViewModifier {
    var fromLeading: Bool
    var trigger: Bool
    @Environment(\.mbMotion) private var motion
    @State private var landed = false
    @State private var ring = false

    func body(content: Content) -> some View {
        content
            .scaleEffect(landed || motion.reduceMotion ? 1 : 0.8)
            .offset(x: landed || motion.reduceMotion ? 0 : (fromLeading ? -40 : 40))
            .opacity(landed ? 1 : 0)
            .overlay {
                if !motion.reduceMotion {
                    Circle()
                        .strokeBorder(MB.brass, lineWidth: 1)
                        .frame(width: 78, height: 78)
                        .scaleEffect(ring ? 60.0 / 39.0 : 1)
                        .opacity(ring ? 0 : (landed ? 0.5 : 0))
                        .allowsHitTesting(false)
                }
            }
            .onChange(of: trigger) { _, on in
                guard on else { return }
                withAnimation(motion.reduceMotion ? MBMotion.fade : MBMotion.reward) { landed = true }
                guard !motion.reduceMotion else { return }
                withAnimation(MBMotion.timed(.easeOut, MBMotion.medium).speed(MBMotion.speed)) { ring = true }
            }
    }
}

private struct MBEdgeFlash: ViewModifier {
    var color: Color?
    var radius: CGFloat
    @State private var lit = false
    @State private var shownColor: Color = .clear

    func body(content: Content) -> some View {
        content
            .overlay {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(shownColor, lineWidth: 1.5)
                    .opacity(lit ? 1 : 0)
                    .allowsHitTesting(false)
            }
            .onChange(of: color) { _, new in
                guard let new else { return }
                shownColor = new
                withAnimation(MBMotion.flashIn) { lit = true }
                Task { @MainActor in
                    await MBMotion.sleep(0.32)
                    withAnimation(MBMotion.flashOut) { lit = false }
                }
            }
    }
}

private struct MBShake: ViewModifier {
    var trigger: Int
    @Environment(\.mbMotion) private var motion

    func body(content: Content) -> some View {
        if motion.reduceMotion {
            content.keyframeAnimator(initialValue: 1.0, trigger: trigger) { view, o in
                view.opacity(o)
            } keyframes: { _ in
                LinearKeyframe(0.5, duration: 0.15)
                LinearKeyframe(1.0, duration: 0.15)
            }
        } else {
            content.keyframeAnimator(initialValue: 0.0, trigger: trigger) { view, x in
                view.offset(x: x)
            } keyframes: { _ in
                LinearKeyframe(6.0, duration: 0.075)
                LinearKeyframe(-6.0, duration: 0.075)
                LinearKeyframe(4.0, duration: 0.075)
                LinearKeyframe(0.0, duration: 0.075)
            }
        }
    }
}

private struct MBBellRing: ViewModifier {
    var trigger: Int

    func body(content: Content) -> some View {
        content.keyframeAnimator(initialValue: 0.0, trigger: trigger) { view, angle in
            view.rotationEffect(.degrees(angle))
        } keyframes: { _ in
            LinearKeyframe(0.0, duration: 0.001)
            LinearKeyframe(12.0, duration: 0.1125 * TestHooks.shared.slow)
            LinearKeyframe(-12.0, duration: 0.1125 * TestHooks.shared.slow)
            LinearKeyframe(8.0, duration: 0.1125 * TestHooks.shared.slow)
            LinearKeyframe(0.0, duration: 0.1125 * TestHooks.shared.slow)
        }
    }
}

private struct MBFold<Outgoing: View, Incoming: View>: View {
    var folded: Bool
    var outgoing: Outgoing
    var incoming: Incoming
    @Environment(\.mbMotion) private var motion

    var body: some View {
        ZStack(alignment: .top) {
            if folded {
                incoming
                    .transition(AnyTransition.opacity.animation(MBMotion.fade.delay(motion.reduceMotion ? 0 : 0.12)))
            } else {
                outgoing
                    .transition(AnyTransition.opacity.animation(MBMotion.fade))
            }
        }
        .animation(MBMotion.enter, value: folded)
    }
}

extension View {
    func mbStagger(_ index: Int) -> some View { modifier(MBStagger(index: index)) }
    func mbGaugeSettle<V: VectorArithmetic>(_ value: V) -> some View { animation(MBMotion.gauge, value: value) }
    func mbSealLand(_ trigger: Bool) -> some View { modifier(MBSealLand(trigger: trigger)) }
    func mbCrestPop(fromLeading: Bool, trigger: Bool) -> some View { modifier(MBCrestPop(fromLeading: fromLeading, trigger: trigger)) }
    func mbEdgeFlash(_ color: Color?, radius: CGFloat) -> some View { modifier(MBEdgeFlash(color: color, radius: radius)) }
    func mbShake(_ trigger: Int) -> some View { modifier(MBShake(trigger: trigger)) }
    func mbBellRing(_ trigger: Int) -> some View { modifier(MBBellRing(trigger: trigger)) }
}

extension Shape {
    func mbDrawOn() -> some View { MBDrawOnView(shape: self) }
}

func mbFold<Outgoing: View, Incoming: View>(_ folded: Bool, outgoing: Outgoing, incoming: Incoming) -> some View {
    MBFold(folded: folded, outgoing: outgoing, incoming: incoming)
}
