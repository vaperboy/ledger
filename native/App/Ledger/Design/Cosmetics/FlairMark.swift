import SwiftUI
import Simulation

struct FlairMark: View {
    var reward: SeasonReward
    var size: CGFloat
    var glows: Bool = true

    @Environment(\.mbAmbient) private var ambient

    private var rarity: MBRarity { MBRarity(reward.rarity ?? .rare) }
    private var pulses: Bool { reward.animated && ambient.isRunning }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !pulses)) { (ctx: TimelineViewDefaultContext) in
            let k: Double = pulses ? (sin(ctx.date.timeIntervalSinceReferenceDate * 2 * .pi / 2.6) + 1) / 2 : 0.5
            ZStack {
                if glows {
                    Circle()
                        .fill(RadialGradient(colors: [rarity.vivid.opacity(0.35 + 0.25 * k), .clear], center: .center, startRadius: 0, endRadius: size * 0.75))
                        .frame(width: size * 1.6, height: size * 1.6)
                }
                face.scaleEffect(1 + 0.05 * k)
            }
            .frame(width: size, height: size)
        }
        .accessibilityLabel(reward.title)
    }

    @ViewBuilder private var face: some View {
        #if canImport(UIKit)
        ArtLoaded(source: CosmeticArt.source(reward), size: CGSize(width: size, height: size)) { phase in
            switch phase {
            case .image(let img): img.resizable().interpolation(.high).scaledToFit().frame(width: size, height: size)
            case .loading: ArtPlaceholder(shape: .round).frame(width: size, height: size)
            case .missing: FlairFallback(reward: reward, size: size)
            }
        }
        #else
        FlairFallback(reward: reward, size: size)
        #endif
    }
}

struct FlairFallback: View {
    var reward: SeasonReward
    var size: CGFloat

    private var tint: UInt32 { reward.colors.first ?? 0xD6B889 }
    private var deep: UInt32 { reward.colors.count > 1 ? reward.colors[1] : EmblemCatalog.mix(tint, 0x000000, 0.6) }
    private var rarity: MBRarity { MBRarity(reward.rarity ?? .rare) }

    var body: some View {
        ZStack {
            Circle().fill(LinearGradient(colors: [Color(hex: EmblemCatalog.mix(tint, 0xFFFFFF, 0.2)), Color(hex: deep)], startPoint: .topLeading, endPoint: .bottomTrailing))
            Circle().strokeBorder(AngularGradient(colors: [rarity.vivid, Color(hex: EmblemCatalog.mix(tint, 0xFFFFFF, 0.6)), rarity.vivid], center: .center), lineWidth: max(1.5, size * 0.06))
            Canvas { (ctx: inout GraphicsContext, s: CGSize) in
                let c = CGPoint(x: s.width / 2, y: s.height / 2)
                let points: Int = 8
                var p = Path()
                for i in 0..<(points * 2) {
                    let r: CGFloat = (i % 2 == 0 ? 0.34 : 0.15) * s.width
                    let a: CGFloat = CGFloat(i) * .pi / CGFloat(points) - .pi / 2
                    let pt = CGPoint(x: c.x + cos(a) * r, y: c.y + sin(a) * r)
                    if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
                }
                p.closeSubpath()
                ctx.fill(p, with: .color(Color(hex: EmblemCatalog.mix(tint, 0xFFFFFF, 0.7))))
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}
