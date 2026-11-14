import SwiftUI
import Simulation

/// The pace of an opening: a quiet build-up that ends in a burst, a little longer for rarer prizes, then a face-down card
/// that waits before it flips.
enum LootTiming {
    /// The whole build-up, from the box sitting still to the lid bursting open.
    static func buildUp(_ r: BoxRarity) -> Double {
        switch r {
        case .common: return 3.6
        case .rare: return 3.8
        case .epic: return 4.1
        case .legendary: return 4.5
        }
    }

    /// The last part of the build-up: the lid opens and the light turns to the rarity colour.
    static let burst: Double = 1.5

    static func hold(_ r: BoxRarity) -> Double {
        switch r {
        case .common: return 0.35
        case .rare: return 0.45
        case .epic: return 0.7
        case .legendary: return 1.1
        }
    }

    /// How far the shaking has come at `t`: the shakes come in beats that follow each other faster and faster.
    static func shakePhase(_ t: Double, lead: Double) -> Double {
        t * (0.9 + 1.1 * t / max(0.1, lead))
    }

    /// The moments the box jolts hardest during the quiet part (the first fifth stays still).
    static func beats(_ r: BoxRarity) -> [Double] {
        let lead: Double = buildUp(r) - burst
        let a: Double = 1.1 / lead
        var out: [Double] = []
        for n in 0..<12 {
            let t: Double = (-0.9 + (0.81 + 4 * a * (Double(n) + 0.5)).squareRoot()) / (2 * a)
            if t >= lead { break }
            if t >= lead * 0.2 { out.append(t) }
        }
        return out
    }
}

@MainActor
enum LootHaptics {
    /// Waits out the build-up that began at `start`, tapping on each jolt of the box and harder as the lid bursts.
    /// False when the task was cancelled or `stopped` says the player skipped ahead.
    static func buildUp(_ r: BoxRarity, from start: Date, stopped: () -> Bool) async -> Bool {
        let total: Double = LootTiming.buildUp(r)
        let lead: Double = total - LootTiming.burst
        let marks: [Double] = LootTiming.beats(r) + [lead, lead + 0.5, lead + 1.0, total]
        for at in marks {
            let wait: Double = at - Date().timeIntervalSince(start)
            if wait > 0 { try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000)) }
            if Task.isCancelled || stopped() { return false }
            if at >= total { break }
            if at >= lead * 0.6 { Haptics.countDone() } else { Haptics.tap() }
        }
        return true
    }

    /// One pulse for a plain card, more for the rare ones, a long run for ultra-rare.
    static func flip(_ r: BoxRarity) async {
        switch r {
        case .common:
            Haptics.tap()
        case .rare:
            Haptics.success()
        case .epic:
            Haptics.success()
            try? await Task.sleep(nanoseconds: 180_000_000)
            Haptics.success()
        case .legendary:
            Haptics.countDone()
            for _ in 0..<3 {
                try? await Task.sleep(nanoseconds: 140_000_000)
                Haptics.success()
            }
        }
    }
}

/// Where an opening is at one moment: how hard the box shakes, how much gas leaks, how far the colour has turned.
struct LootPulse {
    /// 0 to 1 over the quiet part.
    var build: Double
    /// 0 to 1 over the burst.
    var burst: Double
    /// Shake strength, 0 while the box sits still.
    var shake: Double
    /// The swing of the shake right now, -1 to 1.
    var wobble: Double
    /// How thick and bright the gas is.
    var gas: Double
    /// 0 is smoke grey, 1 the rarity colour; it turns in the last second so the colour is the reveal.
    var colour: Double
    /// The white-out as the lid bursts.
    var flash: Double

    init(t: Double, rarity: BoxRarity) {
        let total: Double = LootTiming.buildUp(rarity)
        let lead: Double = total - LootTiming.burst
        let now: Double = min(total, max(0, t))
        let quiet: Double = min(1, now / lead)
        let open: Double = min(1, max(0, (now - lead) / LootTiming.burst))
        let phase: Double = LootTiming.shakePhase(min(now, lead), lead: lead)
        let jolt: Double = 0.5 - 0.5 * cos(2 * Double.pi * phase)
        let envelope: Double = open > 0 ? max(jolt * jolt, min(1, open * 4)) : jolt * jolt
        build = quiet
        burst = open
        shake = LootPulse.smooth((quiet - 0.2) / 0.8)
        wobble = sin(now * 42) * envelope
        gas = 0.14 + 0.36 * quiet * quiet + 0.5 * LootPulse.smooth(open * 1.4)
        colour = LootPulse.smooth((now - (total - 1.3)) / 0.85)
        flash = LootPulse.smooth((now - (total - 0.24)) / 0.24)
    }

    static func smooth(_ x: Double) -> Double {
        let c: Double = min(1, max(0, x))
        return c * c * (3 - 2 * c)
    }
}

/// The box opening. The box sits still with faint grey wisps, shakes harder and harder while the gas thickens, then the lid
/// bursts and the gas turns to the colour of the best rarity inside. The clip is the box's own or a shared one, drawn straight
/// on the popup with no frame around it. With Reduce Motion or Low Power Mode it is the still box under a glow that fades in.
struct BoxShake: View {
    var kind: BoxKind
    var rarity: BoxRarity
    var start: Date
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var lowPower: Bool = ProcessInfo.processInfo.isLowPowerModeEnabled

    var body: some View {
        let calm: Bool = reduceMotion || lowPower
        let clip: OpeningClip? = calm ? nil : ArtLibrary.openingClip(kind)
        return GeometryReader { (g: GeometryProxy) in
            TimelineView(.animation(minimumInterval: calm ? 1.0 / 20.0 : 1.0 / 60.0)) { (tl: TimelineViewDefaultContext) in
                scene(LootPulse(t: tl.date.timeIntervalSince(start), rarity: rarity), t: tl.date.timeIntervalSince(start), size: g.size, clip: clip, calm: calm)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name.NSProcessInfoPowerStateDidChange)) { (_: Notification) in
            lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func scene(_ pulse: LootPulse, t: Double, size: CGSize, clip: OpeningClip?, calm: Bool) -> some View {
        let glow: LootGlow = LootGlow(rarity)
        let side: CGFloat = max(80, min(size.width, size.height, 300))
        let shade: Color = glow.shade(pulse.colour)
        let seam: CGPoint = CGPoint(x: size.width / 2, y: size.height / 2 - side * 0.06)
        let thick: Double = pulse.gas * glow.power
        return ZStack {
            RadialGradient(colors: [shade.opacity(0.4 * thick), shade.opacity(0)], center: .center, startRadius: 0, endRadius: side * 0.8)
            if calm {
                BoxPicture(kind: kind, size: side * 0.6)
            } else {
                LootGas(t: t, amount: thick, color: shade, front: false, seam: seam, reach: side * 0.5)
                chest(pulse, side: side, clip: clip, glow: glow)
                LootGas(t: t, amount: thick, color: shade, front: true, seam: seam, reach: side * 0.5)
                LootSparks(t: t, rise: pulse.burst * glow.power, color: shade, count: glow.flashy ? 26 : 14, center: seam, reach: side * 0.5)
                RadialGradient(colors: [Color.white.opacity(0.9 * pulse.flash), shade.opacity(0.7 * pulse.flash), shade.opacity(0)],
                               center: .center, startRadius: 0, endRadius: side * (0.3 + 0.6 * CGFloat(pulse.flash)))
                    .blendMode(.plusLighter)
            }
        }
        .frame(width: size.width, height: size.height)
    }

    private func chest(_ pulse: LootPulse, side: CGFloat, clip: OpeningClip?, glow: LootGlow) -> some View {
        // the shaking settles as the lid opens
        let force: Double = pulse.shake * glow.power * (1 - 0.75 * pulse.burst)
        return art(side: side, clip: clip, glow: glow)
            .scaleEffect(1 + 0.04 * force + 0.06 * pulse.burst)
            .rotationEffect(.degrees(pulse.wobble * (0.15 + 4.5 * force)))
            .offset(x: CGFloat(pulse.wobble * (0.2 + 3.5 * force)))
    }

    @ViewBuilder private func art(side: CGFloat, clip: OpeningClip?, glow: LootGlow) -> some View {
        if let clip {
            let lead: Double = LootTiming.buildUp(rarity) - LootTiming.burst
            OneShotClip(clip: clip, lead: lead, burst: LootTiming.burst, look: look(clip, glow: glow))
                .frame(width: side, height: side)
                // feathered edge, then screened onto the popup: no rectangle, circle or backdrop of the clip is left
                .mask(RadialGradient(stops: [Gradient.Stop(color: .white, location: 0), Gradient.Stop(color: .white, location: 0.74), Gradient.Stop(color: .clear, location: 1)],
                                     center: .center, startRadius: 0, endRadius: side * 0.5))
                .blendMode(.screen)
        } else {
            BoxPicture(kind: kind, size: side * 0.6)
        }
    }

    /// The clip's own light follows the same colour turn as the gas, timed in the clip's seconds.
    private func look(_ clip: OpeningClip, glow: LootGlow) -> ClipLook {
        let fast: Double = (clip.peak - clip.lead) / LootTiming.burst
        return ClipLook(red: glow.red, green: glow.green, blue: glow.blue,
                        from: clip.lead + (LootTiming.burst - 1.3) * fast, to: clip.lead + (LootTiming.burst - 0.45) * fast,
                        keepsOwnLight: rarity == .legendary && clip.goldGlow)
    }
}

/// The opening colour of a rarity: grey, blue, purple or gold; rarer ones shake harder, leak more gas and throw more sparks.
struct LootGlow {
    var color: Color
    var red: Double
    var green: Double
    var blue: Double
    var strength: Double
    var power: Double
    var flashy: Bool

    init(_ r: BoxRarity) {
        let hex: UInt32
        switch r {
        case .common: hex = 0xA7ABB3; strength = 0.55; power = 0.7; flashy = false
        case .rare: hex = 0x4C8DFF; strength = 0.75; power = 0.8; flashy = false
        case .epic: hex = 0xA65CFF; strength = 1.0; power = 0.9; flashy = true
        case .legendary: hex = 0xFFC93C; strength = 1.0; power = 1.0; flashy = true
        }
        color = Color(hex: hex)
        red = Double((hex >> 16) & 0xFF) / 255
        green = Double((hex >> 8) & 0xFF) / 255
        blue = Double(hex & 0xFF) / 255
    }

    /// Smoke grey at 0, the rarity colour at 1.
    func shade(_ k: Double) -> Color {
        let x: Double = min(1, max(0, k))
        return Color(red: ClipGrade.smokeRed + (red - ClipGrade.smokeRed) * x,
                     green: ClipGrade.smokeGreen + (green - ClipGrade.smokeGreen) * x,
                     blue: ClipGrade.smokeBlue + (blue - ClipGrade.smokeBlue) * x)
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

/// Gas that keeps drifting up behind a revealed prize in its rarity colour. Still with Reduce Motion or Low Power Mode.
struct LootMist: View {
    var color: Color
    var amount: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start: Date = Date()
    @State private var lowPower: Bool = ProcessInfo.processInfo.isLowPowerModeEnabled

    var body: some View {
        Group {
            if !reduceMotion && !lowPower {
                GeometryReader { (g: GeometryProxy) in
                    TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { (tl: TimelineViewDefaultContext) in
                        LootGas(t: tl.date.timeIntervalSince(start), amount: amount, color: color, front: false,
                                seam: CGPoint(x: g.size.width / 2, y: g.size.height * 0.72), reach: min(g.size.width, g.size.height) * 0.62)
                    }
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name.NSProcessInfoPowerStateDidChange)) { (_: Notification) in
            lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The burst of light a prize arrives in: it swells and fades once, then is gone.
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
private struct LootSparks: View {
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

/// A view that turns around the vertical axis. The face switches at the half turn, so it works while the angle animates.
struct FlipFaces<Front: View, Back: View>: View, Animatable {
    var angle: Double
    var front: Front
    var back: Back

    var animatableData: Double {
        get { angle }
        set { angle = newValue }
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

/// The picture for a reward: the item, a coin or a banknote.
struct LootArt: View {
    var entry: HaulEntry
    var size: CGFloat

    var body: some View {
        switch entry.kind {
        case .cosmetic:
            if let c = entry.cosmetic { ItemArt(reward: c.item, rarity: c.rarity, size: size, wide: true) } else { Image(systemName: "paintpalette.fill").font(.system(size: size * 0.7)).foregroundStyle(Theme.ink) }
        case .artifact:
            if let d = entry.artifact { ItemArt(artifact: d, size: size) } else { LedgerGlyph(glyph: Glyph.luxury, size: size * 0.8, tint: Theme.ink) }
        case .gold: RewardTile(kind: .gold, size: size)
        case .cash: RewardTile(kind: .money, size: size)
        }
    }
}

private struct LootCardBack: View {
    var tint: Color
    var width: CGFloat

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: width * 0.14, style: .continuous)
        ZStack {
            shape.fill(LinearGradient(colors: [Color(hex: 0x2A2C31), Color(hex: 0x15161A)], startPoint: .topLeading, endPoint: .bottomTrailing))
            shape.strokeBorder(tint.opacity(0.7), lineWidth: 1.5)
            RoundedRectangle(cornerRadius: width * 0.1, style: .continuous).strokeBorder(tint.opacity(0.22), lineWidth: 1).padding(width * 0.08)
            Image(systemName: "questionmark").font(.system(size: width * 0.36, weight: .semibold)).foregroundStyle(tint.opacity(0.85))
        }
        .frame(width: width, height: width * 1.4)
    }
}

private struct LootCardFront: View {
    var entry: HaulEntry
    var width: CGFloat

    var body: some View {
        let tint: Color = entry.rarity.tint
        let shape = RoundedRectangle(cornerRadius: width * 0.14, style: .continuous)
        VStack(spacing: width * 0.05) {
            Spacer(minLength: 0)
            LootArt(entry: entry, size: width * 0.5)
            Spacer(minLength: 0)
            Text(entry.kind == .gold ? "+" + entry.goldTotal.formatted() + " gold" : entry.title)
                .textStyle(.caption, tint: Theme.ink, weight: .semibold).lineLimit(2).multilineTextAlignment(.center).minimumScaleFactor(0.5)
            Text(entry.rarity.title).textStyle(.label, tint: tint).lineLimit(1).minimumScaleFactor(0.6)
        }
        .padding(width * 0.08)
        .frame(width: width, height: width * 1.4)
        .background(shape.fill(LinearGradient(colors: [tint.opacity(0.55), tint.opacity(0.14)], startPoint: .topLeading, endPoint: .bottomTrailing)))
        .overlay(shape.strokeBorder(tint, lineWidth: 1.5))
        .clipShape(shape)
        .shadow(color: tint.opacity(entry.rarity >= .epic ? 0.7 : 0.35), radius: entry.rarity >= .epic ? width * 0.18 : width * 0.1)
    }
}

/// A reward as a card: face down at first, then it turns to show the item, its rarity colour and its name.
/// With Reduce Motion it cross-fades instead of turning.
struct LootFlipCard: View {
    var entry: HaulEntry
    var faceUp: Bool
    var width: CGFloat = 124
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let tint: Color = entry.rarity.tint
        Group {
            if reduceMotion {
                ZStack {
                    LootCardBack(tint: tint, width: width).opacity(faceUp ? 0 : 1)
                    LootCardFront(entry: entry, width: width).opacity(faceUp ? 1 : 0)
                }
                .animation(.easeInOut(duration: 0.4), value: faceUp)
            } else {
                FlipFaces(angle: faceUp ? 180 : 0, front: LootCardFront(entry: entry, width: width), back: LootCardBack(tint: tint, width: width))
                    .animation(.easeInOut(duration: 0.75), value: faceUp)
            }
        }
        .frame(width: width, height: width * 1.4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(faceUp ? entry.title + ", " + entry.rarity.title : "Face-down card")
    }
}
