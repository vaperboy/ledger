import SwiftUI

extension Unlockable {
    static func missionPrize(xp: Int, gold: Int) -> Unlockable { gold > 0 ? .gold(gold) : .xp(xp) }
}

struct RewardFace: View {
    let item: Unlockable
    var skin: MBSkinItem? = nil
    let size: CGFloat

    var body: some View {
        if let skin { SkinFace(item: skin, width: size * 0.86).accessibilityHidden(true) }
        else { RewardPicture(item: item, size: size) }
    }
}

struct GoalRing<Centre: View>: View {
    let fraction: Double
    var done: Bool = false
    var size: CGFloat = 76
    @ViewBuilder var centre: () -> Centre
    @Environment(\.mbPalette) private var palette
    @Environment(\.mbAccent) private var accent
    @State private var shown: Double = 0

    private var line: CGFloat { size / 13 }
    private var target: Double { done ? 1 : (fraction.isFinite ? min(1, max(0, fraction)) : 0) }

    var body: some View {
        ZStack {
            Circle().inset(by: line / 2).stroke(palette.track, lineWidth: line)
            Circle().inset(by: line / 2)
                .trim(from: 0, to: shown)
                .stroke(palette.ink(done ? MB.gain : MB.brassHi, accent), style: StrokeStyle(lineWidth: line, lineCap: .round))
                .rotationEffect(.degrees(-90))
            centre()
        }
        .frame(width: size, height: size)
        .onAppear { withAnimation(MBMotion.gauge) { shown = target } }
        .onChange(of: target) { _, new in withAnimation(MBMotion.gauge) { shown = new } }
        .accessibilityHidden(true)
    }
}

struct PrizeStage: View {
    let item: Unlockable
    var skin: MBSkinItem? = nil
    var size: CGFloat = 140
    @Environment(\.mbPalette) private var palette
    @Environment(\.mbAccent) private var accent
    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @State private var landed = false

    var body: some View {
        let glow: Color = palette.ink(MB.brassHi, accent)
        let still: Bool = landed || reduceMotion
        ZStack {
            Circle()
                .fill(RadialGradient(colors: [glow.opacity(0.5), glow.opacity(0.14), .clear], center: .center, startRadius: size * 0.05, endRadius: size * 0.7))
                .frame(width: size * 1.4, height: size * 1.4)
                .scaleEffect(still ? 1 : 0.5)
            RewardFace(item: item, skin: skin, size: size)
                .scaleEffect(still ? 1 : 0.6)
                .rotationEffect(.degrees(still ? 0 : -8))
        }
        .onAppear { withAnimation(MBMotion.reward) { landed = true } }
    }
}
