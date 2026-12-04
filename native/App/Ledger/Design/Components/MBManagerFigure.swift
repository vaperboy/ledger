import SwiftUI

enum MBManager {
    static let name = "Mia"
    static let role = "Your manager"
}

enum MBManagerMood: Equatable, Sendable, CaseIterable {
    case happy, worried, celebrating

    var word: String {
        switch self {
        case .happy: return "smiling"
        case .worried: return "worried"
        case .celebrating: return "celebrating"
        }
    }

    static func forDay(net: Double, average: Double, cashLow: Bool, bestDay: Bool) -> MBManagerMood {
        if cashLow || net < 0 { return .worried }
        if bestDay || (net > 0 && net > average * 1.25) { return .celebrating }
        return .happy
    }

    static func forAnswer(good: Bool, cash: Double) -> MBManagerMood {
        if !good { return .worried }
        return cash > 0 ? .celebrating : .happy
    }

    static func forEffect(good: Bool, day: MBManagerMood) -> MBManagerMood {
        good ? day : .worried
    }

    static func forTone(_ tone: MBEvent.Tone) -> MBManagerMood {
        switch tone {
        case .bad, .warn: return .worried
        case .good: return .celebrating
        default: return .happy
        }
    }

    fileprivate var look: MBManagerLook {
        switch self {
        case .happy:
            return MBManagerLook(smile: 0.7, open: 0, browTilt: 4, browLift: 0, cheek: 0.35, leftArm: 7, rightArm: -7, arcEyes: 0, eyeScale: 1)
        case .worried:
            return MBManagerLook(smile: -0.6, open: 0, browTilt: -17, browLift: 1.5, cheek: 0.08, leftArm: 7, rightArm: 118, arcEyes: 0, eyeScale: 1.12)
        case .celebrating:
            return MBManagerLook(smile: 1, open: 1, browTilt: 6, browLift: 3, cheek: 0.6, leftArm: 158, rightArm: -158, arcEyes: 1, eyeScale: 1)
        }
    }

    fileprivate var gesture: MBManagerGesture {
        switch self {
        case .happy: return MBManagerGesture(lift: -2, tilt: 5, pump: 0)
        case .worried: return MBManagerGesture(lift: 0, tilt: 4, pump: 5)
        case .celebrating: return MBManagerGesture(lift: -7, tilt: 3, pump: 14)
        }
    }
}

private struct MBManagerLook: Equatable {
    var smile: Double
    var open: Double
    var browTilt: Double
    var browLift: Double
    var cheek: Double
    var leftArm: Double
    var rightArm: Double
    var arcEyes: Double
    var eyeScale: Double
}

private struct MBManagerGesture {
    var lift: Double
    var tilt: Double
    var pump: Double
}

private struct MBManagerPulse: Equatable {
    var count: Int = 0
    var strong: Bool = false
}

private struct MBManagerFrame {
    var lift: Double = 0
    var squash: Double = 0
    var tilt: Double = 0
    var pump: Double = 0
}

private enum MBManagerPalette {
    static let skin = Color(hex: 0xE9BC98)
    static let skinShade = Color(hex: 0xD2A07C)
    static let hair = Color(hex: 0x3B2519)
    static let hairHi = Color(hex: 0x5A3A28)
    static let blazer = Color(hex: 0x35506A)
    static let sleeve = Color(hex: 0x436682)
    static let feature = Color(hex: 0x2A1A12)
    static let cheek = Color(hex: 0xE98B7B)
    static let sweat = Color(hex: 0x8FCBEA)
    static let mouthInside = Color(hex: 0x6B2B2B)
}

struct MBManagerFigure: View {
    let mood: MBManagerMood
    var size: CGFloat = 48
    var lively: Bool = true

    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @Environment(\.mbAmbient) private var ambient

    @State private var blinking = false
    @State private var breathing = false
    @State private var swaying = false
    @State private var pulse = MBManagerPulse()

    private var animated: Bool { lively && !reduceMotion }
    private var looping: Bool { animated && ambient.isRunning }
    private var poseAnimation: Animation { reduceMotion ? MBMotion.fade : MBManagerMotion.pose }

    var body: some View {
        let strong: Bool = pulse.strong
        let gesture: MBManagerGesture = mood.gesture
        Color.clear
            .frame(width: 100, height: 100)
            .keyframeAnimator(initialValue: MBManagerFrame(), trigger: pulse) { _, motion in
                art(motion)
            } keyframes: { _ in
                KeyframeTrack(\.lift) {
                    SpringKeyframe(strong ? -7 : gesture.lift, duration: 0.2, spring: MBManagerMotion.hop)
                    SpringKeyframe(0, duration: 0.5, spring: MBManagerMotion.settle)
                }
                KeyframeTrack(\.squash) {
                    SpringKeyframe(strong ? 0.05 : 0, duration: 0.12, spring: MBManagerMotion.hop)
                    SpringKeyframe(0, duration: 0.4, spring: MBManagerMotion.settle)
                }
                KeyframeTrack(\.tilt) {
                    SpringKeyframe(gesture.tilt, duration: 0.18, spring: MBManagerMotion.gesture)
                    SpringKeyframe(-gesture.tilt, duration: 0.22, spring: MBManagerMotion.gesture)
                    SpringKeyframe(0, duration: 0.3, spring: MBManagerMotion.settle)
                }
                KeyframeTrack(\.pump) {
                    SpringKeyframe(gesture.pump, duration: 0.16, spring: MBManagerMotion.gesture)
                    SpringKeyframe(-gesture.pump * 0.6, duration: 0.2, spring: MBManagerMotion.gesture)
                    SpringKeyframe(0, duration: 0.3, spring: MBManagerMotion.settle)
                }
            }
            .scaleEffect(size / 100)
            .frame(width: size, height: size)
            .animation(poseAnimation, value: mood)
            .onChange(of: mood) { _, _ in
                if animated { pulse = MBManagerPulse(count: pulse.count + 1, strong: true) }
            }
            .task(id: looping) { await idle() }
            .accessibilityHidden(true)
    }

    private func art(_ motion: MBManagerFrame) -> some View {
        let look: MBManagerLook = mood.look
        return ZStack {
            MBManagerSparkles(visible: mood == .celebrating, animated: looping)
            MBManagerBody()
            MBManagerHead(look: look, blinking: blinking, motion: motion, breathing: breathing, swaying: swaying)
            MBManagerArms(look: look, motion: motion)
            if mood == .worried { MBManagerSweat(animated: looping) }
        }
        .frame(width: 100, height: 100)
        .scaleEffect(x: 1 + CGFloat(motion.squash), y: 1 - CGFloat(motion.squash), anchor: .bottom)
        .offset(y: CGFloat(motion.lift))
    }

    private func idle() async {
        guard looping else {
            withAnimation(MBMotion.fade) {
                breathing = false
                swaying = false
                blinking = false
            }
            return
        }
        withAnimation(MBManagerMotion.breath) { breathing = true }
        withAnimation(MBManagerMotion.sway) { swaying = true }
        pulse = MBManagerPulse(count: pulse.count + 1, strong: true)
        var beat = 0
        while !Task.isCancelled {
            await MBManagerMotion.pause(minimum: 2.2, maximum: 4.6)
            guard !Task.isCancelled else { return }
            withAnimation(MBManagerMotion.blink) { blinking = true }
            await MBMotion.sleep(0.12)
            withAnimation(MBManagerMotion.blink) { blinking = false }
            beat += 1
            if beat % 3 == 0 { pulse = MBManagerPulse(count: pulse.count + 1, strong: false) }
        }
    }
}

private struct MBManagerBody: View {
    var body: some View {
        ZStack {
            Rectangle().fill(MBManagerPalette.skinShade).frame(width: 12, height: 16).position(x: 50, y: 64)
            MBManagerShoulders().fill(MBManagerPalette.blazer)
            MBManagerCollar().fill(MB.ink)
            Circle().fill(MB.brassHi).frame(width: 4, height: 4).position(x: 68, y: 82)
        }
        .frame(width: 100, height: 100)
    }
}

private struct MBManagerHead: View {
    let look: MBManagerLook
    let blinking: Bool
    let motion: MBManagerFrame
    let breathing: Bool
    let swaying: Bool

    var body: some View {
        ZStack {
            Ellipse().fill(MBManagerPalette.hair).frame(width: 48, height: 52).position(x: 50, y: 40)
            Capsule().fill(MBManagerPalette.hair).frame(width: 9, height: 26).position(x: 27, y: 52)
            Capsule().fill(MBManagerPalette.hair).frame(width: 9, height: 26).position(x: 73, y: 52)
            Circle().fill(MBManagerPalette.skin).frame(width: 7, height: 7).position(x: 30, y: 46)
            Circle().fill(MBManagerPalette.skin).frame(width: 7, height: 7).position(x: 70, y: 46)
            Ellipse().fill(MBManagerPalette.skin).frame(width: 40, height: 44).position(x: 50, y: 42)
            MBManagerFringe().fill(MBManagerPalette.hair)
            MBManagerFringe().stroke(MBManagerPalette.hairHi, lineWidth: 0.8)
            Circle().fill(MBManagerPalette.cheek.opacity(look.cheek)).frame(width: 7, height: 7).position(x: 36, y: 52)
            Circle().fill(MBManagerPalette.cheek.opacity(look.cheek)).frame(width: 7, height: 7).position(x: 64, y: 52)
            eye(x: 42)
            eye(x: 58)
            brow(x: 42, tilt: look.browTilt)
            brow(x: 58, tilt: -look.browTilt)
            MBManagerMouth(smile: look.smile, open: look.open)
                .fill(MBManagerPalette.mouthInside)
                .overlay { MBManagerMouth(smile: look.smile, open: look.open).stroke(MBManagerPalette.feature, style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round)) }
        }
        .frame(width: 100, height: 100)
        .rotationEffect(.degrees(motion.tilt + (swaying ? 1.6 : -1.6)), anchor: UnitPoint(x: 0.5, y: 0.66))
        .offset(y: CGFloat(breathing ? -0.9 : 0))
    }

    private func eye(x: CGFloat) -> some View {
        ZStack {
            ZStack {
                Ellipse().fill(MBManagerPalette.feature).frame(width: 4.6, height: 5.8)
                Circle().fill(MB.inkBright).frame(width: 1.6, height: 1.6).offset(x: 0.9, y: -1.3)
            }
            .scaleEffect(y: CGFloat(blinking ? 0.1 : look.eyeScale))
            .opacity(1 - look.arcEyes)
            MBManagerArcEye()
                .stroke(MBManagerPalette.feature, style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
                .frame(width: 7, height: 4)
                .opacity(look.arcEyes)
        }
        .position(x: x, y: 45)
    }

    private func brow(x: CGFloat, tilt: Double) -> some View {
        Capsule()
            .fill(MBManagerPalette.hair)
            .frame(width: 8, height: 1.8)
            .rotationEffect(.degrees(tilt))
            .position(x: x, y: 37 - CGFloat(look.browLift))
    }
}

private struct MBManagerArms: View {
    let look: MBManagerLook
    let motion: MBManagerFrame

    var body: some View {
        ZStack {
            arm(pivotX: 28, angle: look.leftArm + motion.pump)
            arm(pivotX: 72, angle: look.rightArm - motion.pump)
        }
        .frame(width: 100, height: 100)
    }

    private func arm(pivotX: CGFloat, angle: Double) -> some View {
        ZStack(alignment: .top) {
            Capsule().fill(MBManagerPalette.sleeve).frame(width: 9, height: 28)
            Circle().fill(MBManagerPalette.skin).frame(width: 8, height: 8).offset(y: 24)
        }
        .frame(width: 9, height: 32, alignment: .top)
        .rotationEffect(.degrees(angle), anchor: .top)
        .position(x: pivotX, y: 74 + 16)
    }
}

private struct MBManagerSparkles: View {
    let visible: Bool
    let animated: Bool

    @State private var twinkling = false

    private let spots: [(x: CGFloat, y: CGFloat, size: CGFloat)] = [(15, 20, 9), (86, 16, 11), (80, 40, 7)]

    var body: some View {
        ZStack {
            ForEach(0..<spots.count, id: \.self) { (i: Int) in
                MBManagerSpark()
                    .fill(i == 1 ? MB.brassHi : MB.brassPale)
                    .frame(width: spots[i].size, height: spots[i].size)
                    .scaleEffect(visible ? (twinkling && i != 1 ? 1.25 : 0.9) : 0.01)
                    .rotationEffect(.degrees(visible ? 0 : -60))
                    .opacity(visible ? 1 : 0)
                    .animation(animated ? MBManagerMotion.sparkle.delay(Double(i) * 0.06) : MBMotion.fade, value: visible)
                    .position(x: spots[i].x, y: spots[i].y)
            }
        }
        .frame(width: 100, height: 100)
        .task(id: animated && visible) {
            guard animated && visible else {
                twinkling = false
                return
            }
            withAnimation(MBManagerMotion.twinkle) { twinkling = true }
        }
    }
}

private struct MBManagerSweat: View {
    let animated: Bool

    @State private var falling = false

    var body: some View {
        MBManagerDrop()
            .fill(MBManagerPalette.sweat)
            .frame(width: 5, height: 8)
            .offset(y: falling ? 12 : 0)
            .opacity(falling ? 0 : 1)
            .position(x: 68, y: 30)
            .frame(width: 100, height: 100)
            .task(id: animated) {
                guard animated else {
                    falling = false
                    return
                }
                withAnimation(MBManagerMotion.drip) { falling = true }
            }
            .transition(.opacity)
    }
}

private struct MBManagerShoulders: Shape {
    func path(in rect: CGRect) -> Path {
        let s: CGFloat = rect.width / 100
        var p = Path()
        p.move(to: CGPoint(x: 12 * s, y: 100 * s))
        p.addLine(to: CGPoint(x: 16 * s, y: 82 * s))
        p.addQuadCurve(to: CGPoint(x: 34 * s, y: 70 * s), control: CGPoint(x: 18 * s, y: 72 * s))
        p.addLine(to: CGPoint(x: 66 * s, y: 70 * s))
        p.addQuadCurve(to: CGPoint(x: 84 * s, y: 82 * s), control: CGPoint(x: 82 * s, y: 72 * s))
        p.addLine(to: CGPoint(x: 88 * s, y: 100 * s))
        p.closeSubpath()
        return p
    }
}

private struct MBManagerCollar: Shape {
    func path(in rect: CGRect) -> Path {
        let s: CGFloat = rect.width / 100
        var p = Path()
        p.move(to: CGPoint(x: 42 * s, y: 70 * s))
        p.addLine(to: CGPoint(x: 58 * s, y: 70 * s))
        p.addLine(to: CGPoint(x: 50 * s, y: 86 * s))
        p.closeSubpath()
        return p
    }
}

private struct MBManagerFringe: Shape {
    func path(in rect: CGRect) -> Path {
        let s: CGFloat = rect.width / 100
        var p = Path()
        p.move(to: CGPoint(x: 29 * s, y: 46 * s))
        p.addQuadCurve(to: CGPoint(x: 50 * s, y: 20 * s), control: CGPoint(x: 26 * s, y: 22 * s))
        p.addQuadCurve(to: CGPoint(x: 71 * s, y: 46 * s), control: CGPoint(x: 74 * s, y: 22 * s))
        p.addQuadCurve(to: CGPoint(x: 56 * s, y: 33 * s), control: CGPoint(x: 66 * s, y: 36 * s))
        p.addQuadCurve(to: CGPoint(x: 40 * s, y: 35 * s), control: CGPoint(x: 48 * s, y: 23 * s))
        p.addQuadCurve(to: CGPoint(x: 29 * s, y: 46 * s), control: CGPoint(x: 32 * s, y: 40 * s))
        p.closeSubpath()
        return p
    }
}

private struct MBManagerMouth: Shape {
    var smile: Double
    var open: Double

    var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(smile, open) }
        set {
            smile = newValue.first
            open = newValue.second
        }
    }

    func path(in rect: CGRect) -> Path {
        let s: CGFloat = rect.width / 100
        let left = CGPoint(x: 43.5 * s, y: 54 * s)
        let right = CGPoint(x: 56.5 * s, y: 54 * s)
        let lip: CGFloat = CGFloat(smile) * 5 * s
        var p = Path()
        p.move(to: left)
        p.addQuadCurve(to: right, control: CGPoint(x: 50 * s, y: 54 * s + lip))
        p.addQuadCurve(to: left, control: CGPoint(x: 50 * s, y: 54 * s + lip + CGFloat(open) * 5.5 * s))
        p.closeSubpath()
        return p
    }
}

private struct MBManagerArcEye: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.maxY), control: CGPoint(x: rect.midX, y: rect.minY - rect.height * 0.6))
        return p
    }
}

private struct MBManagerSpark: Shape {
    func path(in rect: CGRect) -> Path {
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let r: CGFloat = rect.width / 2
        let k: CGFloat = r * 0.28
        var p = Path()
        p.move(to: CGPoint(x: c.x, y: c.y - r))
        p.addQuadCurve(to: CGPoint(x: c.x + r, y: c.y), control: CGPoint(x: c.x + k, y: c.y - k))
        p.addQuadCurve(to: CGPoint(x: c.x, y: c.y + r), control: CGPoint(x: c.x + k, y: c.y + k))
        p.addQuadCurve(to: CGPoint(x: c.x - r, y: c.y), control: CGPoint(x: c.x - k, y: c.y + k))
        p.addQuadCurve(to: CGPoint(x: c.x, y: c.y - r), control: CGPoint(x: c.x - k, y: c.y - k))
        p.closeSubpath()
        return p
    }
}

private struct MBManagerDrop: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.midX, y: rect.minY))
        p.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.maxY * 0.7), control: CGPoint(x: rect.maxX, y: rect.maxY * 0.45))
        p.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.maxY * 0.7), control: CGPoint(x: rect.midX, y: rect.maxY * 1.1))
        p.addQuadCurve(to: CGPoint(x: rect.midX, y: rect.minY), control: CGPoint(x: rect.minX, y: rect.maxY * 0.45))
        p.closeSubpath()
        return p
    }
}
