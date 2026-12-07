import SwiftUI
import Simulation

enum LootTiming {
    static let flipFull: Double = 0.75
    static let fanDeal: Double = 0.04
    static let fanFlip: Double = 0.45
    static let climbShort: Double = 0.16
}

struct LootFlash: View {
    var color: Color
    @State private var gone: Bool = false

    var body: some View {
        RadialGradient(colors: [MB.glint.opacity(0.85), color.opacity(0.6), color.opacity(0)], center: .center, startRadius: 0, endRadius: 150)
            .frame(width: 300, height: 300)
            .scaleEffect(gone ? 1.5 : 0.7)
            .opacity(gone ? 0 : 1)
            .blendMode(.plusLighter)
            .allowsHitTesting(false)
            .onAppear { withAnimation(MBMotion.timed(.easeOut, 0.6)) { gone = true } }
    }
}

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
                    LinearGradient(colors: [.clear, MB.glint.opacity(0.4), .clear], startPoint: .leading, endPoint: .trailing)
                        .frame(width: width * 0.4)
                        .rotationEffect(.degrees(20))
                        .offset(x: sheen ? width : -width)
                        .allowsHitTesting(false)
                }
            }
            .clipShape(shape)
            .mbGlow(rarity.vivid.opacity(lit ? rarity.glowOpacity * 1.5 : 0), radius: rarity.glowRadius)
            .animation(MBMotion.timed(.easeOut, 0.25), value: lit)
            .onChange(of: lit) { _, now in
                guard now, rarity == .legendary else { return }
                withAnimation(MBMotion.timed(.easeInOut, 0.8)) { sheen = true }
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
                    .animation(MBMotion.timed(.easeInOut, duration), value: faceUp)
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
