import Countries
import SwiftUI
import GameCore
import Simulation

struct PerformanceSummary: Equatable, Sendable {
    var capacityUse: Double?
    var stopped: Bool
    var crowded: Bool
    var limitText: String
    var weeks: [OperationsFigures.Week]

    static let none = PerformanceSummary(capacityUse: nil, stopped: false, crowded: false, limitText: "Shows after the first trading week", weeks: [])

    static func make(_ f: OperationsFigures?) -> PerformanceSummary {
        guard let f else { return PerformanceSummary.none }
        return PerformanceSummary(capacityUse: f.capacityUse, stopped: f.limit.kind == .stopped, crowded: f.limit.kind == .capacity || f.limit.kind == .held,
                                  limitText: f.limit.text, weeks: Array(f.weeks.suffix(12)))
    }
}

struct CompanyPerformance: View {
    var figures: PerformanceSummary

    private static let slotHeight: CGFloat = 40
    private static let slotWidth: CGFloat = 20

    private var tone: MBRingGauge.Tone { figures.stopped ? .loss : figures.crowded ? .caution : .brass }

    private var centre: String {
        figures.capacityUse.map { (u: Double) -> String in "\(Figures.percent(u, decimals: 0))" } ?? "\u{2013}"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            HStack(alignment: .center, spacing: MB.Space.l) {
                MBRingGauge(value: figures.capacityUse ?? 0, label: "How busy", tone: tone, size: .s96, centre: centre)
                Text(figures.limitText)
                    .mbText(.body, color: MB.inkSoft)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            if !figures.weeks.isEmpty {
                slots
                legend
            }
        }
        .padding(MB.Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .accessibilityIdentifier("manage-busy")
    }

    private var slots: some View {
        let weeks: [OperationsFigures.Week] = figures.weeks
        let top: Double = max(weeks.map { $0.demand }.max() ?? 0, 0.000_001)
        return MBBarSlots(values: weeks.map { (w: OperationsFigures.Week) -> Double? in w.demand },
                          labels: weeks.map { (w: OperationsFigures.Week) -> String in "W\(w.week % 100)" },
                          currentIndex: weeks.count - 1,
                          spoken: "Customers wanting against what it can serve over the last \(Figures.counted(weeks.count, "week", "weeks"))")
            .overlay(alignment: .top) {
                Canvas { context, size in
                    let column: CGFloat = size.width / CGFloat(weeks.count)
                    for (i, w) in weeks.enumerated() {
                        let x: CGFloat = column * (CGFloat(i) + 0.5)
                        if w.demand > w.capacity {
                            let h: CGFloat = CGFloat(min(w.demand / top, 1)) * Self.slotHeight
                            let rect = CGRect(x: x - Self.slotWidth / 2, y: Self.slotHeight - h, width: Self.slotWidth, height: h)
                            context.fill(Path(roundedRect: rect, cornerRadius: MB.Radius.tick), with: .color(MB.caution))
                        }
                        let y: CGFloat = Self.slotHeight - CGFloat(min(max(w.capacity / top, 0), 1)) * Self.slotHeight
                        var line = Path()
                        line.move(to: CGPoint(x: x - Self.slotWidth / 2, y: y))
                        line.addLine(to: CGPoint(x: x + Self.slotWidth / 2, y: y))
                        context.stroke(line, with: .color(MB.inkFaint), style: StrokeStyle(lineWidth: 2, dash: [3, 2]))
                    }
                }
                .frame(height: Self.slotHeight)
                .allowsHitTesting(false)
            }
    }

    private var legend: some View {
        HStack(spacing: MB.Space.l) {
            HStack(spacing: MB.Space.xs) {
                Circle().fill(MB.brass).frame(width: 6, height: 6)
                Text("Customers wanting").mbText(.micro, color: MB.inkFaint)
            }
            HStack(spacing: MB.Space.xs) {
                Path { p in
                    p.move(to: CGPoint(x: 0, y: 1))
                    p.addLine(to: CGPoint(x: 14, y: 1))
                }
                .stroke(MB.inkFaint, style: StrokeStyle(lineWidth: 2, dash: [3, 2]))
                .frame(width: 14, height: 2)
                Text("What it can serve").mbText(.micro, color: MB.inkFaint)
            }
        }
    }
}
