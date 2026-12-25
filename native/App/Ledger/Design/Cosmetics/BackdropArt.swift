import SwiftUI
import Simulation

struct BackdropFill: View {
    var reward: SeasonReward
    var scrim: Double = 0.4
    var tall: Bool = false

    var body: some View {
        GeometryReader { (g: GeometryProxy) in
            ZStack {
                BackdropPicture(reward: reward, tall: tall, moving: true)
                LinearGradient(colors: [MB.shadowInk.opacity(scrim), MB.shadowInk.opacity(scrim * 0.6)], startPoint: .top, endPoint: .bottom)
            }
            .frame(width: g.size.width, height: g.size.height)
            .clipped()
        }
    }
}

struct BackdropStill: View {
    var reward: SeasonReward
    var scrim: Double = 0.12

    var body: some View {
        ZStack {
            Color.clear.overlay { BackdropPicture(reward: reward, tall: false, moving: false) }.clipped()
            LinearGradient(colors: [MB.shadowInk.opacity(scrim), MB.shadowInk.opacity(scrim * 0.6)], startPoint: .top, endPoint: .bottom)
        }
    }
}

struct BackdropPicture: View {
    var reward: SeasonReward
    var tall: Bool = false
    var moving: Bool = true
    var crop: Alignment = .center

    @Environment(\.mbAmbient) private var ambient

    private var drifts: Bool { moving && reward.animated && ambient.isRunning }

    var body: some View {
        GeometryReader { (g: GeometryProxy) in
            ZStack {
                BackdropFallback(reward: reward)
                picture(g.size)
                if reward.animated { BackdropGleam(colors: reward.colors, running: drifts) }
            }
            .frame(width: g.size.width, height: g.size.height)
            .clipped()
        }
    }

    @ViewBuilder private func picture(_ size: CGSize) -> some View {
        #if canImport(UIKit)
        ArtLoaded(source: source, size: shownDecodeSize(size)) { phase in
            switch phase {
            case .image(let img):
                BackdropDrift(running: drifts) {
                    img.resizable().interpolation(.high).scaledToFill().frame(width: size.width, height: size.height, alignment: anchor).accessibilityHidden(true)
                }
                .frame(width: size.width, height: size.height)
                .clipped()
                .allowsHitTesting(false)
                .transition(.opacity)
            case .loading, .missing: Color.clear.allowsHitTesting(false).accessibilityHidden(true)
            }
        }
        #endif
    }

    #if canImport(UIKit)
    static let tallest: CGFloat = 2.17
    static var screenSide: CGFloat { UIScreen.main.bounds.height }

    static func decodeSize(_ shown: CGSize, screen: CGFloat = BackdropPicture.screenSide) -> CGSize {
        let needed: CGFloat = max(shown.height, shown.width * tallest)
        let side: CGFloat = needed <= 0 || needed >= screen * 0.6 ? screen : needed
        return CGSize(width: side, height: side)
    }

    @MainActor static func prepare(_ reward: SeasonReward, slot: String, scale: CGFloat) async {
        guard let source = CosmeticArt.tallSource(reward) ?? CosmeticArt.source(reward) else { return }
        let pixels: Int = ArtLoader.bucket(points: decodeSize(.zero), scale: scale)
        guard let image = await ArtLoader.shared.image(source, pixels: pixels, scale: scale) else { return }
        ArtLoader.shared.pin(image, source: source, pixels: pixels, slot: slot)
    }

    private var source: ArtSource? {
        if tall || isScreen, let t = CosmeticArt.tallSource(reward) { return t }
        return CosmeticArt.source(reward) ?? CosmeticArt.tallSource(reward)
    }

    private var isScreen: Bool { reward.kind == .screenBackground }

    private var anchor: Alignment { isScreen ? .top : crop }

    private func shownDecodeSize(_ shown: CGSize) -> CGSize {
        isScreen ? PictureFill.tallDecodeSize(shown) : Self.decodeSize(shown)
    }
    #endif
}

private struct BackdropDrift<Content: View>: View {
    var running: Bool
    @ViewBuilder var content: () -> Content

    var body: some View {
        if running {
            TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { (ctx: TimelineViewDefaultContext) in
                let t: Double = ctx.date.timeIntervalSinceReferenceDate
                let k: Double = (sin(t * 2 * .pi / 24) + 1) / 2
                content()
                    .scaleEffect(1.06 + 0.04 * k)
                    .offset(x: CGFloat(cos(t * 2 * .pi / 30) * 10), y: CGFloat(sin(t * 2 * .pi / 26) * 5))
            }
        } else {
            content()
        }
    }
}

private struct BackdropGleam: View {
    var colors: [UInt32]
    var running: Bool

    var body: some View {
        GeometryReader { (g: GeometryProxy) in
            TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !running)) { (ctx: TimelineViewDefaultContext) in
                let t: Double = running ? ctx.date.timeIntervalSinceReferenceDate : 0
                let phase: Double = (t.truncatingRemainder(dividingBy: 7)) / 7
                let tint: Color = Color(hex: colors.first ?? 0xFFE7B0)
                LinearGradient(colors: [.clear, tint.opacity(0.28), Color(hex: 0xFFFFFF).opacity(0.22), tint.opacity(0.28), .clear], startPoint: .leading, endPoint: .trailing)
                    .frame(width: g.size.width * 0.5)
                    .rotationEffect(.degrees(18))
                    .offset(x: -g.size.width * 0.6 + g.size.width * 1.9 * phase)
                    .blendMode(.screen)
                    .opacity(running ? 1 : 0)
            }
            .frame(width: g.size.width, height: g.size.height)
            .clipped()
        }
        .allowsHitTesting(false)
    }
}

struct BackdropFallback: View {
    var reward: SeasonReward

    private var tone: LookTone? { reward.kind == .screenBackground ? LookTone.of(reward.id) : nil }
    var tint: UInt32 { reward.colors.first ?? tone.map { (t: LookTone) -> UInt32 in Self.hex(t.accent) } ?? 0xD6B889 }
    var deep: UInt32 {
        if reward.colors.count > 1 { return reward.colors[1] }
        return tone.map { (t: LookTone) -> UInt32 in Self.hex(t.panelBase) } ?? EmblemCatalog.mix(tint, 0x000000, 0.7)
    }

    private static func hex(_ c: LookRGB) -> UInt32 {
        func byte(_ v: Double) -> UInt32 { UInt32((min(max(v, 0), 1) * 255).rounded()) }
        return byte(c.r) << 16 | byte(c.g) << 8 | byte(c.b)
    }

    private var starry: Bool { MBRarity(reward.rarity ?? .common) >= .epic }

    var body: some View {
        Canvas { (ctx: inout GraphicsContext, size: CGSize) in
            let w: CGFloat = size.width
            let h: CGFloat = size.height
            let sky = Gradient(colors: [Color(hex: EmblemCatalog.mix(deep, 0x000000, 0.25)), Color(hex: EmblemCatalog.mix(deep, tint, 0.35)), Color(hex: EmblemCatalog.mix(tint, 0xFFFFFF, 0.15))])
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(sky, startPoint: .zero, endPoint: CGPoint(x: 0, y: h)))
            let sun = CGRect(x: w * 0.66, y: h * 0.18, width: h * 0.28, height: h * 0.28)
            ctx.fill(Path(ellipseIn: sun.insetBy(dx: -h * 0.12, dy: -h * 0.12)), with: .radialGradient(Gradient(colors: [Color(hex: tint).opacity(0.55), .clear]),
                                                                                                    center: CGPoint(x: sun.midX, y: sun.midY), startRadius: 0, endRadius: h * 0.28))
            ctx.fill(Path(ellipseIn: sun), with: .color(Color(hex: EmblemCatalog.mix(tint, 0xFFFFFF, 0.55)).opacity(0.9)))
            if starry {
                var rng = SeededRandom(seed: UInt64(truncatingIfNeeded: EmblemCatalog.hash(reward.id)))
                for _ in 0..<36 {
                    let x: CGFloat = CGFloat.random(in: 0...w, using: &rng)
                    let y: CGFloat = CGFloat.random(in: 0...(h * 0.55), using: &rng)
                    let r: CGFloat = CGFloat.random(in: 0.5...1.4, using: &rng)
                    ctx.fill(Path(ellipseIn: CGRect(x: x, y: y, width: r * 2, height: r * 2)), with: .color(Color(hex: 0xFFF4DC).opacity(Double.random(in: 0.3...0.8, using: &rng))))
                }
            }
            for layer in 0..<3 {
                let k: CGFloat = CGFloat(layer)
                let base: CGFloat = h * (0.62 + 0.12 * k)
                var p = Path()
                p.move(to: CGPoint(x: 0, y: h))
                p.addLine(to: CGPoint(x: 0, y: base))
                let steps: Int = 6
                for i in 0...steps {
                    let x: CGFloat = w * CGFloat(i) / CGFloat(steps)
                    let wave: CGFloat = sin(CGFloat(i) * 1.3 + k * 2.1 + CGFloat(EmblemCatalog.hash(reward.id) % 7)) * h * (0.08 - 0.02 * k)
                    p.addQuadCurve(to: CGPoint(x: x, y: base + wave), control: CGPoint(x: x - w / CGFloat(steps * 2), y: base - wave))
                }
                p.addLine(to: CGPoint(x: w, y: h))
                p.closeSubpath()
                let shade: UInt32 = EmblemCatalog.mix(deep, 0x000000, 0.15 + 0.2 * Double(layer))
                ctx.fill(p, with: .color(Color(hex: shade).opacity(0.75 + 0.08 * Double(layer))))
            }
        }
        .accessibilityHidden(true)
    }
}
