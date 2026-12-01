import SwiftUI
import Simulation

enum LootTiming {
    static let holdFull: Double = 1.4
    static let holdRepeat: Double = 0.5
    static let burstFull: Double = 1.0
    static let burstShort: Double = 0.4
    static let faceDownFull: Double = 0.45
    static let faceDownShort: Double = 0.15
    static let flipFull: Double = 0.75
    static let flipShort: Double = 0.4
    static let fanDeal: Double = 0.04
    static let fanStep: Double = 0.18
    static let fanFlip: Double = 0.45
    static let drumTick: Double = 0.08
    static let drumTicks: Int = 5
    static let waitCaption: Double = 1.0
    static let timeout: Double = 10.0

    static func shakePhase(_ t: Double, lead: Double) -> Double {
        t * (0.9 + 1.1 * t / max(0.1, lead))
    }
}

enum LootLight {
    static let brass: (red: Double, green: Double, blue: Double) = (red: 0.941, green: 0.831, blue: 0.604)

    static func shade(_ k: Double) -> Color {
        let x: Double = min(1, max(0, k))
        return Color(red: ClipGrade.smokeRed + (brass.red - ClipGrade.smokeRed) * x,
                     green: ClipGrade.smokeGreen + (brass.green - ClipGrade.smokeGreen) * x,
                     blue: ClipGrade.smokeBlue + (brass.blue - ClipGrade.smokeBlue) * x)
    }
}

struct LootPulse {
    var build: Double
    var burst: Double
    var shake: Double
    var wobble: Double
    var gas: Double
    var colour: Double
    var flash: Double

    init(hold p: Double, strain s: Double, burst b: Double) {
        let now: Double = Date().timeIntervalSinceReferenceDate
        let phase: Double = LootTiming.shakePhase(p * LootTiming.holdFull, lead: LootTiming.holdFull)
        let jolt: Double = 0.5 - 0.5 * cos(2 * Double.pi * phase)
        let envelope: Double = b > 0 ? max(jolt * jolt, min(1, b * 4)) : jolt * jolt
        let force: Double
        if b > 0 {
            force = 1 - 0.75 * b
        } else if s > 0 {
            force = 1
        } else {
            force = LootPulse.smooth((p - 0.15) / 0.85)
        }
        build = p
        burst = b
        shake = force
        wobble = sin(now * 42) * (s > 0 && b == 0 ? 1 : envelope)
        gas = 0.14 + 0.36 * p * p + 0.5 * LootPulse.smooth(b * 1.4) + 0.05 * s * sin(now * 2 * Double.pi / 1.2)
        colour = LootPulse.smooth((b - 0.1) / 0.5)
        flash = LootPulse.smooth((b - 0.76) / 0.24)
    }

    static func smooth(_ x: Double) -> Double {
        let c: Double = min(1, max(0, x))
        return c * c * (3 - 2 * c)
    }
}

struct BoxShake: View {
    var kind: BoxKind
    var pulse: LootPulse
    var t: Double
    var clip: OpeningClip?
    var driver: ClipDriver
    var calm: Bool
    var side: CGFloat

    var body: some View {
        let shade: Color = LootLight.shade(pulse.colour)
        let seam: CGPoint = CGPoint(x: side / 2, y: side / 2 - side * 0.06)
        ZStack {
            RadialGradient(colors: [shade.opacity(0.4 * pulse.gas), shade.opacity(0)], center: .center, startRadius: 0, endRadius: side * 0.8)
            if calm {
                BoxPicture(kind: kind, size: side * 0.6)
            } else {
                TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { (_: TimelineViewDefaultContext) in
                    LootGas(t: t, amount: pulse.gas, color: shade, front: false, seam: seam, reach: side * 0.5)
                }
                chest
                TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { (_: TimelineViewDefaultContext) in
                    ZStack {
                        LootGas(t: t, amount: pulse.gas, color: shade, front: true, seam: seam, reach: side * 0.5)
                        LootSparks(t: t, rise: pulse.burst, color: shade, count: 20, center: seam, reach: side * 0.5)
                    }
                }
                RadialGradient(colors: [Color.white.opacity(0.9 * pulse.flash), MB.brassHi.opacity(0.7 * pulse.flash), MB.brassHi.opacity(0)],
                               center: .center, startRadius: 0, endRadius: side * (0.3 + 0.6 * CGFloat(pulse.flash)))
                    .blendMode(.plusLighter)
            }
        }
        .frame(width: side, height: side)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var chest: some View {
        let force: Double = pulse.shake
        return art
            .scaleEffect(1 + 0.04 * force + 0.06 * pulse.burst)
            .rotationEffect(.degrees(pulse.wobble * (0.15 + 4.5 * force)))
            .offset(x: CGFloat(pulse.wobble * (0.2 + 3.5 * force)))
    }

    @ViewBuilder private var art: some View {
        if let clip {
            OneShotClip(clip: clip, look: look(clip), driver: driver)
                .frame(width: side, height: side)
                .mask(RadialGradient(stops: [Gradient.Stop(color: .white, location: 0), Gradient.Stop(color: .white, location: 0.74), Gradient.Stop(color: .clear, location: 1)],
                                     center: .center, startRadius: 0, endRadius: side * 0.5))
                .blendMode(.screen)
        } else {
            BoxPicture(kind: kind, size: side * 0.6)
        }
    }

    private func look(_ clip: OpeningClip) -> ClipLook {
        let fast: Double = (clip.peak - clip.lead) / LootTiming.burstFull
        return ClipLook(red: LootLight.brass.red, green: LootLight.brass.green, blue: LootLight.brass.blue,
                        from: clip.lead + 0.1 * fast, to: clip.lead + 0.6 * fast, keepsOwnLight: clip.goldGlow)
    }
}

/// Soft wisps of gas leaking from the lid seam: they rise, spread and fade. The back layer is wide and drifts up past the
/// box; the front layer is small and hugs the seam.
struct LootGas: View {
    var t: Double
    var amount: Double
    var color: Color
    var front: Bool
    var seam: CGPoint
    var reach: CGFloat

    var body: some View {
        Canvas { (ctx: inout GraphicsContext, size: CGSize) in
            ctx.blendMode = .plusLighter
            let count: Int = front ? 8 : 16
            let level: Double = min(1, max(0, amount))
            for i in 0..<count {
                let seed: Double = Double(i) * 2.399 + (front ? 1.3 : 0)
                let speed: Double = 0.2 + 0.14 * LootGas.unit(seed * 0.618)
                let life: Double = LootGas.unit(t * speed + seed * 0.377)
                let place: Double = sin(seed * 3.1)
                let sway: Double = sin(t * 0.9 + seed) * 0.18
                let across: Double = place * (0.45 + 0.6 * life) + sway * life
                let up: Double = life * (front ? 0.5 : 1.25) * (0.5 + 0.9 * level)
                let x: Double = Double(seam.x) + across * Double(reach)
                let y: Double = Double(seam.y) - up * Double(reach)
                let radius: Double = Double(reach) * (0.2 + 0.5 * life) * (front ? 0.6 : 1.0)
                let alpha: Double = sin(life * Double.pi) * (front ? 0.2 : 0.26) * (0.2 + 0.8 * level)
                let center: CGPoint = CGPoint(x: x, y: y)
                let rect: CGRect = CGRect(x: x - radius, y: y - radius * 0.8, width: radius * 2, height: radius * 1.6)
                let fill: GraphicsContext.Shading = .radialGradient(Gradient(colors: [color.opacity(alpha), color.opacity(0)]),
                                                                    center: center, startRadius: 0, endRadius: CGFloat(radius))
                ctx.fill(Path(ellipseIn: rect), with: fill)
            }
        }
        .allowsHitTesting(false)
    }

    private static func unit(_ x: Double) -> Double { x - x.rounded(.down) }
}

struct LootMist: View {
    var color: Color
    var amount: Double
    var side: CGFloat
    @Environment(\.mbMotion) private var motion
    @State private var start: Date = Date()

    var body: some View {
        let half: CGFloat = side / 2
        Group {
            if motion.reduceMotion || motion.lowPower {
                LootGas(t: 0, amount: amount, color: color, front: false, seam: CGPoint(x: half, y: side * 0.66), reach: half * 0.9)
            } else {
                TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { (tl: TimelineViewDefaultContext) in
                    LootGas(t: tl.date.timeIntervalSince(start), amount: amount, color: color, front: false,
                            seam: CGPoint(x: half, y: side * 0.66), reach: half * 0.9)
                }
            }
        }
        .frame(width: side, height: side)
        .mask(RadialGradient(stops: [Gradient.Stop(color: .white, location: 0), Gradient.Stop(color: .white, location: 0.42), Gradient.Stop(color: .clear, location: 1)],
                             center: .center, startRadius: 0, endRadius: half))
        .opacity(0.5)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct LootFlash: View {
    var color: Color
    @State private var gone: Bool = false

    var body: some View {
        RadialGradient(colors: [Color.white.opacity(0.85), color.opacity(0.6), color.opacity(0)], center: .center, startRadius: 0, endRadius: 150)
            .frame(width: 300, height: 300)
            .scaleEffect(gone ? 1.5 : 0.7)
            .opacity(gone ? 0 : 1)
            .blendMode(.plusLighter)
            .allowsHitTesting(false)
            .onAppear { withAnimation(.easeOut(duration: 0.6)) { gone = true } }
    }
}

/// Sparks thrown from the lid seam as the box bursts open.
struct LootSparks: View {
    var t: Double
    var rise: Double
    var color: Color
    var count: Int
    var center: CGPoint
    var reach: CGFloat

    var body: some View {
        Canvas { (ctx: inout GraphicsContext, size: CGSize) in
            guard rise > 0.01 else { return }
            ctx.blendMode = .plusLighter
            for i in 0..<count {
                let seed: Double = Double(i) * 2.399
                let life: Double = (t * (0.6 + 0.5 * rise) + Double(i) / Double(count)).truncatingRemainder(dividingBy: 1)
                let angle: Double = seed + t * 0.4
                let dist: Double = Double(reach) * (0.3 + 0.8 * life) * (0.6 + 0.6 * rise)
                let x: Double = Double(center.x) + cos(angle) * dist
                let y: Double = Double(center.y) + sin(angle) * dist * 0.7 - Double(reach) * 0.35 * life
                let r: Double = (1.5 + 2.5 * (1 - life)) * (0.6 + rise)
                let rect: CGRect = CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)
                ctx.fill(Path(ellipseIn: rect), with: .color(color.opacity((1 - life) * rise)))
            }
        }
        .allowsHitTesting(false)
    }
}

struct FlipFaces<Front: View, Back: View>: View, Animatable {
    var angle: Double
    var front: Front
    var back: Back
    var onHalfTurn: (() -> Void)?

    var animatableData: Double {
        get { angle }
        set {
            if angle < 90 && newValue >= 90, let onHalfTurn { DispatchQueue.main.async { onHalfTurn() } }
            angle = newValue
        }
    }

    var body: some View {
        let up: Bool = angle >= 90
        let bump: CGFloat = 1 + 0.08 * CGFloat(sin(angle * Double.pi / 180))
        return ZStack {
            back.opacity(up ? 0 : 1)
            front.rotation3DEffect(.degrees(180), axis: (x: 0, y: 1, z: 0)).opacity(up ? 1 : 0)
        }
        .scaleEffect(bump)
        .rotation3DEffect(.degrees(angle), axis: (x: 0, y: 1, z: 0), perspective: 0.55)
    }
}

struct LootCardBack: View {
    var width: CGFloat

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: width * 0.14, style: .continuous)
        ZStack {
            shape.fill(LinearGradient(colors: [MB.cardTop, MB.cardBottom], startPoint: .top, endPoint: .bottom))
            shape.strokeBorder(MB.brassEdge, lineWidth: 1.5)
            RoundedRectangle(cornerRadius: width * 0.1, style: .continuous).strokeBorder(MB.hair, lineWidth: 1).padding(width * 0.08)
            MBIconView(.ledgerMark, size: width * 0.36, color: MB.brass)
        }
        .frame(width: width, height: width * 1.4)
    }
}

struct LootCardFront: View {
    var entry: HaulEntry
    var width: CGFloat
    var lit: Bool

    @State private var sheen: Bool = false

    private var rarity: MBRarity { MBRarity(entry.rarity) }
    private var glow: CGFloat {
        switch rarity {
        case .common: return 0
        case .rare: return 6
        case .epic: return 10
        case .legendary: return 14
        }
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: width * 0.14, style: .continuous)
        let inset: CGFloat = width * 0.05
        Group {
            if let skin = entry.cosmetic.flatMap({ (c: GoldCosmetic) -> MBSkinItem? in MBSkinCatalog.item(c.id) }) {
                SkinFace(item: skin, width: width - inset * 2)
            } else {
                RewardStage(item: entry.unlockable, size: CGSize(width: width - inset * 2, height: width * 1.4 - inset * 2), framed: false)
            }
        }
            .clipShape(RoundedRectangle(cornerRadius: width * 0.1, style: .continuous))
            .frame(width: width, height: width * 1.4)
            .background(shape.fill(MB.cardBottom))
            .overlay(shape.strokeBorder(rarity.vivid, lineWidth: 1.5).opacity(lit ? 1 : 0))
            .overlay {
                if rarity == .legendary {
                    LinearGradient(colors: [.clear, Color.white.opacity(0.4), .clear], startPoint: .leading, endPoint: .trailing)
                        .frame(width: width * 0.4)
                        .rotationEffect(.degrees(20))
                        .offset(x: sheen ? width : -width)
                        .allowsHitTesting(false)
                }
            }
            .clipShape(shape)
            .shadow(color: rarity.vivid.opacity(lit && glow > 0 ? 0.5 : 0), radius: glow * 1.5)
            .animation(.easeOut(duration: 0.25), value: lit)
            .onChange(of: lit) { _, now in
                guard now, rarity == .legendary else { return }
                withAnimation(.easeInOut(duration: 0.8)) { sheen = true }
            }
    }
}

struct LootFlipCard: View {
    var entry: HaulEntry
    var faceUp: Bool
    var width: CGFloat = 124
    var duration: Double = LootTiming.flipFull
    var onFace: (() -> Void)? = nil
    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @State private var lit: Bool = false
    @State private var fired: Bool = false

    var body: some View {
        Group {
            if reduceMotion {
                ZStack {
                    LootCardBack(width: width).opacity(faceUp ? 0 : 1)
                    LootCardFront(entry: entry, width: width, lit: faceUp).opacity(faceUp ? 1 : 0)
                }
                .animation(MBMotion.fade, value: faceUp)
                .onChange(of: faceUp) { _, up in
                    if up { onFace?() }
                }
            } else {
                FlipFaces(angle: faceUp ? 180 : 0, front: LootCardFront(entry: entry, width: width, lit: lit), back: LootCardBack(width: width), onHalfTurn: halfTurn)
                    .animation(.easeInOut(duration: duration), value: faceUp)
                    .onChange(of: faceUp) { _, up in
                        if !up {
                            lit = false
                            fired = false
                        }
                    }
            }
        }
        .frame(width: width, height: width * 1.4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(faceUp ? entry.title + ", " + entry.rarity.title : "Face-down card")
    }

    private func halfTurn() {
        guard faceUp, !fired else { return }
        fired = true
        lit = true
        onFace?()
    }
}
