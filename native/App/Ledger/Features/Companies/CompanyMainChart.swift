import SwiftUI

struct CompanyChartSeries: Equatable {
    var cash: [Double] = []
    var revenue: [Double] = []
    var profit: [Double] = []
    var labels: [String] = []

    var hasHistory: Bool { [cash, revenue, profit].contains { (points: [Double]) -> Bool in points.count >= 2 } }
}

struct CompanyMainChart: View {
    enum Metric: Hashable {
        case cash, revenue, profit
        var title: String {
            switch self {
            case .cash: return "Cash"
            case .revenue: return "Revenue"
            case .profit: return "Profit"
            }
        }
    }

    enum Span: Hashable {
        case half, year, all
        var months: Int { self == .half ? 6 : (self == .year ? 12 : 24) }
        var title: String { self == .half ? "6M" : (self == .year ? "1Y" : "2Y") }
    }

    var series: CompanyChartSeries
    var format: (Double) -> String
    @State private var metric: Metric = .cash
    @State private var span: Span = .year

    private var points: [Double] {
        let all: [Double]
        switch metric {
        case .cash: all = series.cash
        case .revenue: all = series.revenue
        case .profit: all = series.profit
        }
        return Array(all.suffix(span.months))
    }

    private var labels: [String] { Array(series.labels.suffix(points.count)) }

    var body: some View {
        let v: [Double] = points
        VStack(alignment: .leading, spacing: MB.Space.m) {
            HStack(alignment: .firstTextBaseline) {
                Text(metric.title).mbText(.cardTitle, color: MB.ink)
                Spacer(minLength: MB.Space.s)
                MBSegmented(selection: $metric, items: [.cash, .revenue, .profit], title: { (m: Metric) -> String in m.title }, style: .range, label: "Chart")
            }
            if v.count >= 2 { caption(v) }
            MBGlowChart(points: v, range: .year, labels: labelMarks(v.count), valueLabels: [],
                        emptyText: "The chart starts when the first month closes", negativeFill: true)
                .animation(MBMotion.fade, value: v)
            if v.count >= 2 {
                MBSegmented(selection: $span, items: [.half, .year, .all], title: { (s: Span) -> String in s.title }, style: .range, label: "Span")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }

    private func labelMarks(_ n: Int) -> [String] {
        let l: [String] = labels
        guard n >= 2, l.count == n else { return ["", "", "", ""] }
        return [l[0], l[n / 3], l[(2 * n) / 3], l[n - 1]]
    }

    private func caption(_ v: [Double]) -> some View {
        let change: Double = v[v.count - 1] - v[0]
        let up: Bool = change >= 0
        return HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
            Text(format(v[v.count - 1])).mbText(.cardFigure, color: MB.inkBright).monospacedDigit()
            Text((up ? "up " : "down ") + format(abs(change)) + " over \(v.count) months")
                .mbText(.caption, color: up ? MB.gain : MB.loss)
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }
}
