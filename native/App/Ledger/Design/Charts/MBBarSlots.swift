import SwiftUI

struct MBBarSlots: View {
    let values: [Double?]
    let labels: [String]
    let currentIndex: Int
    let spoken: String

    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @State private var grown = false
    @Environment(\.mbPalette) private var palette
    @Environment(\.mbAccent) private var accent

    private static let slotWidth: CGFloat = 20
    private static let slotHeight: CGFloat = 40

    static func fillShares(_ values: [Double?]) -> [Double] {
        let scale = max(values.compactMap { $0 }.map { abs($0) }.max() ?? 0, 0.000_001)
        return values.map { (v: Double?) -> Double in min(abs(v ?? 0) / scale, 1) }
    }

    var body: some View {
        let shares = Self.fillShares(values)
        return HStack(alignment: .top, spacing: 0) {
            ForEach(Array(values.enumerated()), id: \.offset) { i, v in
                VStack(spacing: 6) {
                    slot(i, v, shares[i])
                    Text(i < labels.count ? labels[i] : "")
                        .mbText(.micro, color: i == currentIndex ? MB.brass : MB.inkFaint)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .onAppear { grown = true }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }

    private func slot(_ i: Int, _ v: Double?, _ share: Double) -> some View {
        let current = i == currentIndex
        let target = grown ? Self.slotHeight * CGFloat(share) : 0
        let negative = (v ?? 0) < 0
        let lit: Color = palette.ink(MB.litBrass, accent)
        let dim: Color = palette.isPhone ? accent.color.opacity(0.45) : MB.brassDimTop
        let fill: Color = negative ? palette.ink(MB.loss, accent).opacity(0.70) : (current ? lit : dim)
        let delay = reduceMotion ? 0 : Double(i) * MBMotion.stagger
        return RoundedRectangle(cornerRadius: MB.Radius.slot, style: .continuous)
            .fill(palette.well)
            .frame(width: Self.slotWidth, height: Self.slotHeight)
            .overlay(alignment: .bottom) {
                Rectangle().fill(fill)
                    .frame(height: target)
                    .animation(MBMotion.gauge.delay(delay), value: target)
            }
            .clipShape(RoundedRectangle(cornerRadius: MB.Radius.slot, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: MB.Radius.slot, style: .continuous)
                    .strokeBorder(current ? (palette.isPhone ? accent.color : MB.selectedEdge) : palette.ink(MB.hairFaint, accent), lineWidth: MB.Stroke.hair)
            }
    }
}

struct MBTermCapsules: View {
    let total: Int
    let done: Int
    var unit: String = "month"

    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @State private var shown = false
    @Environment(\.mbPalette) private var palette
    @Environment(\.mbAccent) private var accent

    var body: some View {
        let count = max(total, 0)
        HStack(spacing: 4) {
            ForEach(0..<count, id: \.self) { i in
                let isDone = i < done
                let delay = reduceMotion ? 0 : Double(i) * MBMotion.stagger
                Capsule()
                    .fill(isDone ? palette.ink(MB.litBrass, accent) : palette.ink(MB.brass, accent).opacity(0.10))
                    .overlay { Capsule().strokeBorder(isDone ? Color.clear : (palette.isPhone ? palette.edge : MB.brassWashEdge), lineWidth: MB.Stroke.hair) }
                    .frame(height: 8)
                    .opacity(shown ? 1 : 0)
                    .animation(MBMotion.gauge.delay(delay), value: shown)
            }
        }
        .onAppear { shown = true }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(unit == "year" ? "\(total)-year term" : "Term")
        .accessibilityValue("\(min(done, total)) of \(total) \(unit)s")
    }
}
