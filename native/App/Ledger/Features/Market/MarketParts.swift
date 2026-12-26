import SwiftUI
import GameCore
import Countries
import Simulation

enum MarketCode {
    static func of(_ name: String) -> String {
        let words: [String] = name.uppercased().split(separator: " ").map { $0.filter { $0.isLetter || $0.isNumber } }.filter { !$0.isEmpty }
        if words.count > 1, let last = words.last {
            let initials = String(words.dropLast().compactMap(\.first).prefix(2))
            return String((initials + short(last)).prefix(4))
        }
        return short(words.first ?? "")
    }

    private static func short(_ word: String) -> String {
        let letters: [Character] = Array(word)
        guard let first = letters.first else { return "" }
        let consonants: [Character] = letters.dropFirst().filter { !"AEIOUY".contains($0) }
        let vowels: [Character] = letters.dropFirst().filter { "AEIOUY".contains($0) }
        return String(([first] + consonants + vowels).prefix(4))
    }
}

struct MarketCodeText: View {
    var code: String
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.mbPalette) private var palette

    var body: some View {
        Text(code)
            .font(MBFont.custom(size: MarketMetrics.tab, weight: 700, figure: true, relativeTo: .subheadline, type: type, family: palette.fonts.figure))
            .foregroundStyle(MBInk(MB.ink))
            .mbOneLine(shrinkTo: 0.6)
            .frame(width: MarketMetrics.symbol, alignment: .leading)
            .accessibilityHidden(true)
    }
}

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

enum MarketGroup: CaseIterable, Hashable {
    case portfolio, exchange, orders

    var tabs: [MarketUI.Tab] {
        switch self {
        case .portfolio: return [.invest, .overview]
        case .exchange: return [.exchange, .prices, .players]
        case .orders: return [.orders]
        }
    }

    var first: MarketUI.Tab { tabs[0] }
    var label: String { first.label }
}

extension MarketUI.Tab {
    var label: String { self == .invest ? "Portfolio" : rawValue }
    var partLabel: String { self == .invest ? "Holdings" : self == .exchange ? "Shares" : rawValue }
    var group: MarketGroup { MarketGroup.allCases.first { $0.tabs.contains(self) } ?? .portfolio }
}

struct InvestTabs: View {
    @Binding var selection: MarketUI.Tab
    @Namespace private var space
    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.mbPalette) private var palette
    @Environment(\.mbAccent) private var accent

    var body: some View {
        VStack(spacing: MB.Space.xs) {
            ViewThatFits(in: .horizontal) {
                row(spread: true)
                ScrollView(.horizontal) { row(spread: false) }
                    .scrollIndicators(.hidden)
            }
            if selection.group.tabs.count > 1 { parts }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Market sections")
    }

    private func row(spread: Bool) -> some View {
        HStack(spacing: spread ? 0 : MB.Space.l) {
            ForEach(MarketGroup.allCases, id: \.self) { (g: MarketGroup) in
                button(g)
                if spread && g != MarketGroup.allCases.last { Spacer(minLength: MB.Space.m) }
            }
        }
        .padding(.horizontal, MB.Space.page)
    }

    private var parts: some View {
        ScrollView(.horizontal) {
            HStack(spacing: MB.Space.l) {
                ForEach(selection.group.tabs, id: \.self) { (t: MarketUI.Tab) in part(t) }
            }
            .padding(.horizontal, MB.Space.page)
        }
        .scrollIndicators(.hidden)
    }

    private func pick(_ t: MarketUI.Tab) {
        MBHaptics.play(.select)
        MBSound.play(.select)
        withAnimation(reduceMotion ? nil : MBMotion.pill) { selection = t }
    }

    private func words(_ text: String, on: Bool) -> some View {
        Text(text)
            .font(MBFont.custom(size: MarketMetrics.tab, weight: on ? 700 : 500, figure: false, relativeTo: .subheadline, type: type, family: palette.fonts.title))
            .foregroundStyle(MBInk(on ? MB.ink : MB.inkSoft))
            .fixedSize()
            .frame(minWidth: MB.Space.touch, minHeight: MB.Space.touch)
    }

    private func button(_ g: MarketGroup) -> some View {
        let on: Bool = g == selection.group
        return Button {
            guard !on else { return }
            pick(g.first)
        } label: {
            words(g.label, on: on)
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
        .accessibilityLabel(g.label)
        .accessibilityIdentifier("market-tab-" + g.first.rawValue)
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }

    private func part(_ t: MarketUI.Tab) -> some View {
        let on: Bool = t == selection
        return Button {
            guard !on else { return }
            pick(t)
        } label: {
            words(t.partLabel, on: on)
                .contentShape(Rectangle())
        }
        .buttonStyle(MBScalePressStyle())
        .accessibilityLabel(t.partLabel)
        .accessibilityIdentifier((t == t.group.first ? "market-part-" : "market-tab-") + t.rawValue)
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
                    figure().mbFixedUnlessLarge()
                    Spacer(minLength: MB.Space.s)
                    changeText.mbFixedUnlessLarge()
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
    case week = "1W", month = "1M", quarter = "3M", year = "1Y", all = "All"

    var count: Int {
        switch self {
        case .week: return 7
        case .month: return 28
        case .quarter: return 13
        case .year: return 52
        case .all: return Int.max
        }
    }

    var daily: Bool { self == .week || self == .month }

    func bars(_ series: PriceSeries) -> [PriceBar] { Array((daily ? series.daily : series.weekly).suffix(count)) }

    var spoken: String {
        switch self {
        case .week: return "One week"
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
    var bars: [PriceBar]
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
        guard let first = bars.first, let last = bars.last else { return "" }
        if last.close == first.open { return "Unchanged" }
        return last.close > first.open ? "Up over the period" : "Down over the period"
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
            guard !bars.isEmpty else { return }
            var lo: Double = bars.map { (b: PriceBar) -> Double in b.low }.min() ?? 0
            var hi: Double = bars.map { (b: PriceBar) -> Double in b.high }.max() ?? 1
            if let reference { lo = min(lo, reference); hi = max(hi, reference) }
            let span: Double = max(hi - lo, abs(hi) * 0.002, 0.0001)
            let y: (Double) -> CGFloat = { (v: Double) -> CGFloat in size.height * (0.94 - 0.88 * CGFloat((v - lo) / span)) }
            let slot: CGFloat = size.width / CGFloat(max(bars.count, 7))
            let body: CGFloat = max(1.5, slot * MarketMetrics.body)
            for (i, bar) in bars.enumerated() {
                let colour: Color = bar.close >= bar.open ? up : down
                let middle: CGFloat = slot * (CGFloat(i) + 0.5)
                var wick = Path()
                wick.move(to: CGPoint(x: middle, y: y(bar.high)))
                wick.addLine(to: CGPoint(x: middle, y: y(bar.low)))
                ctx.stroke(wick, with: .color(colour), lineWidth: 1)
                let top: CGFloat = y(max(bar.open, bar.close))
                let rect = CGRect(x: middle - body / 2, y: top, width: body, height: max(y(min(bar.open, bar.close)) - top, 1.5))
                ctx.fill(Path(rect), with: .color(colour))
            }
            let dash = StrokeStyle(lineWidth: 1, dash: [4, 4])
            if let reference { ctx.stroke(Self.level(y(reference), size.width), with: .color(soft), style: dash) }
            if let last = bars.last {
                ctx.stroke(Self.level(y(last.close), size.width), with: .color(last.close >= last.open ? up : down), style: dash)
            }
            if let picked, bars.indices.contains(picked) {
                let x: CGFloat = min(max(slot * (CGFloat(picked) + 0.5), 0.5), size.width - 0.5)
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
        guard let selection, !bars.isEmpty, width > 0 else { return }
        let i: Int = min(max(Int(x / width * CGFloat(max(bars.count, 7))), 0), bars.count - 1)
        guard selection.wrappedValue != i else { return }
        MBHaptics.play(.tick)
        selection.wrappedValue = i
    }

    private func step(_ direction: AccessibilityAdjustmentDirection) {
        guard let selection, !bars.isEmpty else { return }
        let now: Int = selection.wrappedValue ?? bars.count - 1
        switch direction {
        case .increment: selection.wrappedValue = min(now + 1, bars.count - 1)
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
                        MarketCodeText(code: symbol ?? MarketCode.of(position.name))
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
