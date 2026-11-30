import SwiftUI

/// Two to twelve slots that fill from the bottom, one per day; nil is a day still to come.
struct MBBarSlots: View {
    let values: [Double?]
    let labels: [String]
    var currentIndex: Int = 0
    /// Spoken reading of the whole row, for example "This week: Monday 1,200 pounds, 5 days to come".
    var spoken: String = ""

    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @State private var grown = false

    private static let slotWidth: CGFloat = 20
    private static let slotHeight: CGFloat = 40

    private var scale: Double { max(values.compactMap { $0 }.map { abs($0) }.max() ?? 0, 0.000_001) }

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(Array(values.enumerated()), id: \.offset) { i, v in
                VStack(spacing: 6) {
                    slot(i, v)
                    Text(i < labels.count ? labels[i] : "")
                        .mbText(.micro, color: i == currentIndex ? MB.brass : MB.inkFaint)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .onAppear { grown = true }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken.isEmpty ? "This week" : spoken)
    }

    private func slot(_ i: Int, _ v: Double?) -> some View {
        let current = i == currentIndex
        let target = grown ? Self.slotHeight * CGFloat(min(abs(v ?? 0) / scale, 1)) : 0
        let negative = (v ?? 0) < 0
        let fill: Color = negative ? MB.loss.opacity(0.70) : (current ? MB.litBrass : MB.brassDimTop)
        let delay = reduceMotion ? 0 : Double(i) * MBMotion.stagger
        return RoundedRectangle(cornerRadius: MB.Radius.slot, style: .continuous)
            .fill(MB.well)
            .frame(width: Self.slotWidth, height: Self.slotHeight)
            .overlay(alignment: .bottom) {
                Rectangle().fill(fill)
                    .frame(height: target)
                    .animation(MBMotion.gauge.delay(delay), value: target)
            }
            .clipShape(RoundedRectangle(cornerRadius: MB.Radius.slot, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: MB.Radius.slot, style: .continuous)
                    .strokeBorder(current ? MB.selectedEdge : MB.hairFaint, lineWidth: MB.Stroke.hair)
            }
    }
}

/// A row of capsules for a contract term; each filled one is a month (or year) done.
struct MBTermCapsules: View {
    let total: Int
    let done: Int
    /// "month" for a term of up to 12 months; "year" when a capsule stands for a year.
    var unit: String = "month"

    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @State private var shown = false

    var body: some View {
        let count = max(total, 0)
        HStack(spacing: 4) {
            ForEach(0..<count, id: \.self) { i in
                let isDone = i < done
                let delay = reduceMotion ? 0 : Double(i) * MBMotion.stagger
                Capsule()
                    .fill(isDone ? MB.litBrass : MB.brass.opacity(0.10))
                    .overlay { Capsule().strokeBorder(isDone ? Color.clear : MB.brassWashEdge, lineWidth: MB.Stroke.hair) }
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
