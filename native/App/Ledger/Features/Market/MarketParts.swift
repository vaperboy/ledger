import SwiftUI
import GameCore
import Countries

enum MarketMetrics {
    static let row: CGFloat = 58
    static let symbol: CGFloat = 52
    static let spark: CGSize = CGSize(width: 52, height: 24)
    static let underline: CGFloat = 2
    static let chart: CGFloat = 180
    static let body: CGFloat = 0.62
    static let grid: Int = 3
    static let tab: CGFloat = 14
}

extension MarketUI.Tab {
    var label: String { self == .invest ? "Portfolio" : rawValue }
}

struct InvestTabs: View {
    @Binding var selection: MarketUI.Tab
    @Namespace private var space
    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.mbPalette) private var palette
    @Environment(\.mbAccent) private var accent

    var body: some View {
        ViewThatFits(in: .horizontal) {
            row(spread: true)
            ScrollView(.horizontal) { row(spread: false) }
                .scrollIndicators(.hidden)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Market sections")
    }

    private func row(spread: Bool) -> some View {
        HStack(spacing: spread ? 0 : MB.Space.l) {
            ForEach(MarketUI.Tab.allCases, id: \.self) { (t: MarketUI.Tab) in
                button(t)
                if spread && t != MarketUI.Tab.allCases.last { Spacer(minLength: MB.Space.m) }
            }
        }
        .padding(.horizontal, MB.Space.page)
    }

    private func button(_ t: MarketUI.Tab) -> some View {
        let on: Bool = t == selection
        return Button {
            guard !on else { return }
            MBHaptics.play(.select)
            MBSound.play(.select)
            withAnimation(reduceMotion ? nil : MBMotion.pill) { selection = t }
        } label: {
            Text(t.label)
                .font(MBFont.custom(size: MarketMetrics.tab, weight: on ? 700 : 500, figure: false, relativeTo: .subheadline, type: type, family: palette.fonts.title))
                .foregroundStyle(MBInk(on ? MB.ink : MB.inkSoft))
                .fixedSize()
                .frame(minWidth: MB.Space.touch, minHeight: MB.Space.touch)
                .overlay(alignment: .bottom) {
                    if on {
                        Rectangle()
                            .fill(accent.color)
                            .frame(height: MarketMetrics.underline)
                            .matchedGeometryEffect(id: "market-tab-mark", in: space)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(MBScalePressStyle())
        .accessibilityLabel(t.label)
        .accessibilityIdentifier("market-tab-" + t.rawValue)
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }
}

struct InvestSection<Content: View, Trailing: View>: View {
    var title: String
    @ViewBuilder var trailing: () -> Trailing
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).mbText(.cardTitle)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: MB.Space.s)
                trailing()
            }
            MBHairline()
            content()
        }
        .padding(.top, MB.Space.s)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension InvestSection where Trailing == EmptyView {
    init(_ title: String, @ViewBuilder content: @escaping () -> Content) {
        self.init(title: title, trailing: { EmptyView() }, content: content)
    }
}

struct MarketValueRow<Figure: View>: View {
    var label: String
    var change: String?
    var trend: Double
    var detail: String?
    var detailTrend: Double
    @ViewBuilder var figure: () -> Figure

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text(label).mbText(.caption, color: MB.inkSoft)
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                    figure().fixedSize()
                    Spacer(minLength: MB.Space.s)
                    changeText.fixedSize()
                }
                VStack(alignment: .leading, spacing: MB.Space.xs) {
                    figure().lineLimit(1).minimumScaleFactor(0.5)
                    changeText
                }
            }
            if let detail {
                Text(detail).mbText(.caption, color: MB.change(detailTrend))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var changeText: some View {
        if let change {
            Text(change).mbText(.rowFigure, color: abs(trend) < 0.000001 ? MB.inkSoft : MB.change(trend))
        }
    }
}

enum MarketRange: String, CaseIterable {
    case month = "1M", quarter = "3M", year = "1Y", all = "All"

    var points: Int? {
        switch self {
        case .month: return 5
        case .quarter: return 14
        case .year: return 53
        case .all: return nil
        }
    }

    var spoken: String {
        switch self {
        case .month: return "One month"
        case .quarter: return "Three months"
        case .year: return "One year"
        case .all: return "All"
        }
    }
}

struct MarketRangeBar: View {
    @Binding var selection: MarketRange
    @Environment(\.mbPalette) private var palette

    var body: some View {
        HStack(spacing: MB.Space.xs) {
            ForEach(MarketRange.allCases, id: \.self) { (r: MarketRange) in button(r) }
        }
    }

    private func button(_ r: MarketRange) -> some View {
        let on: Bool = r == selection
        return Button {
            MBHaptics.play(.tick)
            selection = r
        } label: {
            Text(r.rawValue)
                .mbText(.smallFigure, color: on ? MB.ink : MB.inkSoft)
                .mbOneLine(shrinkTo: 0.6)
                .frame(maxWidth: .infinity, minHeight: MB.Space.touch)
                .background {
                    if on { RoundedRectangle(cornerRadius: MB.Radius.slot, style: .continuous).fill(palette.well) }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(MBScalePressStyle())
        .accessibilityLabel(r.spoken)
        .accessibilityIdentifier("market-range-\(r.rawValue)")
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }
}

private struct MarketScrub: ViewModifier {
    var active: Bool
    var onMove: (CGFloat) -> Void
    var onEnd: () -> Void

    @ViewBuilder func body(content: Content) -> some View {
        if active {
            content.contentShape(Rectangle()).mbHorizontalDrag(onMove: onMove, onEnd: onEnd)
        } else {
            content
        }
    }
}

struct MarketCandles: View {
    var points: [Double]
    var labels: [String] = []
    var pointTexts: [String] = []
    var reference: Double? = nil
    var referenceLabel: String = ""
    var title: String
    var selection: Binding<Int?>? = nil
    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @Environment(\.mbPalette) private var palette
    @Environment(\.mbAccent) private var accent
    @State private var printed: Bool = false
    @State private var width: CGFloat = 0

    private var spoken: String {
        if let i = selection?.wrappedValue, pointTexts.indices.contains(i) { return pointTexts[i] }
        guard let first = points.first, let last = points.last else { return "" }
        if abs(last - first) < 0.5 { return "Unchanged" }
        return last > first ? "Up over the period" : "Down over the period"
    }

    var body: some View {
        VStack(spacing: MB.Space.xs) {
            canvas
                .frame(height: MarketMetrics.chart)
                .mask(alignment: .leading) {
                    Rectangle().scaleEffect(x: printed || reduceMotion ? 1 : 0.001, anchor: .leading)
                }
                .onGeometryChange(for: CGFloat.self) { (g: GeometryProxy) -> CGFloat in g.size.width } action: { (w: CGFloat) in width = w }
                .modifier(MarketScrub(active: selection != nil, onMove: scrub, onEnd: { selection?.wrappedValue = nil }))
                .onAppear {
                    guard !printed else { return }
                    withAnimation(reduceMotion ? nil : MBMotion.draw) { printed = true }
                }
            if !labels.isEmpty {
                HStack {
                    ForEach(Array(labels.enumerated()), id: \.offset) { (i: Int, l: String) in
                        if i > 0 { Spacer(minLength: MB.Space.xs) }
                        Text(l).mbText(.micro, color: MB.inkSoft)
                    }
                }
            }
            if reference != nil, !referenceLabel.isEmpty {
                Text("Dashed grey: " + referenceLabel.lowercased()).mbText(.micro, color: MB.inkSoft)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(spoken)
        .accessibilityAdjustableAction { (direction: AccessibilityAdjustmentDirection) in step(direction) }
    }

    private var canvas: some View {
        let up: Color = palette.ink(MB.gain, accent)
        let down: Color = palette.ink(MB.loss, accent)
        let soft: Color = palette.ink(MB.inkSoft, accent)
        let hair: Color = palette.hair
        let picked: Int? = selection?.wrappedValue
        return Canvas { (ctx: inout GraphicsContext, size: CGSize) in
            for k in 0...MarketMetrics.grid {
                let y: CGFloat = size.height * CGFloat(k) / CGFloat(MarketMetrics.grid)
                ctx.stroke(Self.level(min(max(y, 0.5), size.height - 0.5), size.width), with: .color(hair), lineWidth: 1)
            }
            guard points.count >= 2 else { return }
            var all: [Double] = points
            if let reference { all.append(reference) }
            let lo: Double = all.min() ?? 0
            let hi: Double = all.max() ?? 1
            let span: Double = max(hi - lo, abs(hi) * 0.002, 1)
            let y: (Double) -> CGFloat = { (v: Double) -> CGFloat in size.height * (0.94 - 0.88 * CGFloat((v - lo) / span)) }
            let slot: CGFloat = size.width / CGFloat(points.count - 1)
            let body: CGFloat = max(1.5, slot * MarketMetrics.body)
            for i in 1..<points.count {
                let open: Double = points[i - 1]
                let close: Double = points[i]
                let middle: CGFloat = slot * (CGFloat(i) - 0.5)
                let top: CGFloat = y(max(open, close))
                let rect = CGRect(x: middle - body / 2, y: top, width: body, height: max(y(min(open, close)) - top, 1.5))
                ctx.fill(Path(rect), with: .color(close >= open ? up : down))
            }
            let dash = StrokeStyle(lineWidth: 1, dash: [4, 4])
            if let reference { ctx.stroke(Self.level(y(reference), size.width), with: .color(soft), style: dash) }
            if let last = points.last {
                ctx.stroke(Self.level(y(last), size.width), with: .color(last >= points[points.count - 2] ? up : down), style: dash)
            }
            if let picked, points.indices.contains(picked) {
                let x: CGFloat = min(max(slot * (CGFloat(picked) - 0.5), 0.5), size.width - 0.5)
                var line = Path()
                line.move(to: CGPoint(x: x, y: 0))
                line.addLine(to: CGPoint(x: x, y: size.height))
                ctx.stroke(line, with: .color(soft), lineWidth: 1)
            }
        }
    }

    private static func level(_ y: CGFloat, _ width: CGFloat) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 0, y: y))
        p.addLine(to: CGPoint(x: width, y: y))
        return p
    }

    private func scrub(_ x: CGFloat) {
        guard let selection, points.count >= 2, width > 0 else { return }
        let i: Int = min(max(Int((x / width * CGFloat(points.count - 1)).rounded(.up)), 0), points.count - 1)
        guard selection.wrappedValue != i else { return }
        MBHaptics.play(.tick)
        selection.wrappedValue = i
    }

    private func step(_ direction: AccessibilityAdjustmentDirection) {
        guard let selection, !points.isEmpty else { return }
        let now: Int = selection.wrappedValue ?? points.count - 1
        switch direction {
        case .increment: selection.wrappedValue = min(now + 1, points.count - 1)
        case .decrement: selection.wrappedValue = max(now - 1, 0)
        @unknown default: break
        }
    }
}

struct MarketHoldingRow: View {
    var position: MarketUI.Position
    var detail: String
    var currency: Currency
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.mbPalette) private var palette

    private var symbol: String? {
        position.symbol.isEmpty || position.symbol.count > 5 ? nil : position.symbol
    }

    var body: some View {
        VStack(spacing: 0) {
            Group {
                if type.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: MB.Space.xs) {
                        words
                        figures(.leading)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    HStack(spacing: MB.Space.s) {
                        lead.frame(width: MarketMetrics.symbol, alignment: .leading)
                        words
                        Spacer(minLength: MB.Space.xs)
                        if position.history.count >= 2 {
                            MBSparkline(points: Array(position.history.suffix(30)), tone: position.pnl < 0 ? .loss : .gain)
                                .frame(width: MarketMetrics.spark.width, height: MarketMetrics.spark.height)
                        }
                        figures(.trailing)
                    }
                }
            }
            .padding(.vertical, MB.Space.s)
            .frame(maxWidth: .infinity, minHeight: MarketMetrics.row, alignment: .leading)
            MBHairline()
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var lead: some View {
        if let symbol {
            Text(symbol)
                .font(MBFont.custom(size: MarketMetrics.tab, weight: 700, figure: true, relativeTo: .subheadline, type: type, family: palette.fonts.figure))
                .foregroundStyle(MBInk(MB.ink))
                .mbOneLine(shrinkTo: 0.6)
        } else {
            MBIconView(position.assetClass.mbIcon, size: MB.Icon.m, color: MB.inkSoft)
        }
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(position.name).mbText(.name, color: MB.ink)
                .fixedSize(horizontal: false, vertical: true)
            Text(detail).mbText(.caption, color: MB.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func figures(_ edge: HorizontalAlignment) -> some View {
        VStack(alignment: edge, spacing: MB.Space.xxs) {
            MBRollingFigure(value: position.value, currency: currency, role: .rowFigure)
            if let s = position.pnlShare {
                Text(MarketFormat.percent(s)).mbText(.smallFigure, color: position.pnl == 0 ? MB.inkSoft : MB.change(position.pnl))
            }
        }
    }
}
