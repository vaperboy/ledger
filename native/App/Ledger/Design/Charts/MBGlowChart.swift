import Accessibility
import SwiftUI
import Countries

struct MBGlowChart: View {
    enum Range: String, CaseIterable { case week = "7D", month = "30D", year = "1Y" }

    let points: [Double]
    let range: Range
    let labels: [String]
    let valueLabels: [String]
    var emptyText: String? = "Your chart starts tomorrow"
    var negativeFill: Bool = false
    var reference: Double? = nil
    var referenceLabel: String = ""
    var accessibilityValue: String = ""
    var title: String = "Net worth chart"
    var pointTexts: [String] = []
    var selection: Binding<Int?>? = nil

    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.mbPalette) private var palette
    @Environment(\.mbAccent) private var accent
    @State private var drawn: CGFloat = 0
    @State private var size: CGSize = .zero
    @State private var cache: PathCache? = nil
    @State private var seenPoints: [Double] = []

    static let height: CGFloat = 116
    fileprivate static let leftInset: CGFloat = 18
    fileprivate static let plotTop: CGFloat = 10
    fileprivate static let baselineInset: CGFloat = 24

    static func plot(in size: CGSize, phone: Bool) -> CGRect {
        let left: CGFloat = phone ? MB.Space.snug : leftInset
        let right: CGFloat = phone ? size.width - MB.Space.snug : size.width * 0.82
        return CGRect(x: left, y: plotTop, width: max(right - left, 1), height: max(size.height - plotTop - baselineInset, 1))
    }

    static func pick(x: CGFloat, plot: CGRect, count: Int) -> Int? {
        guard count > 0, plot.width > 0, x.isFinite else { return nil }
        let share: CGFloat = (x - plot.minX) / plot.width
        return min(max(Int((share * CGFloat(count - 1)).rounded()), 0), count - 1)
    }

    fileprivate struct Frame {
        let plot: CGRect
        let lo: Double
        let hi: Double

        init(size: CGSize, points: [Double], reference: Double?, includeZero: Bool, phone: Bool = false) {
            plot = MBGlowChart.plot(in: size, phone: phone)
            var all = points.filter { $0.isFinite }
            if let reference, reference.isFinite { all.append(reference) }
            if includeZero { all.append(0) }
            let mn = all.min() ?? 0, mx = all.max() ?? 1
            let pad = max(mx - mn, abs(mx) * 0.002, 1) * 0.08
            lo = mn - pad
            hi = mx + pad
        }

        func y(_ v: Double) -> CGFloat {
            let t = (v - lo) / max(hi - lo, 0.000_001)
            return plot.maxY - CGFloat(t.isFinite ? t : 0) * plot.height
        }

        func point(_ i: Int, of n: Int, _ v: Double) -> CGPoint {
            CGPoint(x: plot.minX + plot.width * CGFloat(i) / CGFloat(max(n - 1, 1)), y: y(v))
        }
    }

    fileprivate struct PathCache {
        let points: [Double]
        let size: CGSize
        let reference: Double?
        let negativeFill: Bool
        let path: Path
    }

    private var hasLine: Bool { points.count >= 2 }

    private func linePath(_ f: Frame, _ sz: CGSize) -> Path {
        if let cache, cache.points == points, cache.size == sz, cache.reference == reference, cache.negativeFill == negativeFill {
            return cache.path
        }
        return Self.path(points: points, in: f.plot, lo: f.lo, hi: f.hi)
    }

    private func rebuild() {
        guard hasLine, size.width > 0 else {
            cache = nil
            return
        }
        let f = Frame(size: size, points: points, reference: reference, includeZero: negativeFill, phone: palette.isPhone)
        cache = PathCache(points: points, size: size, reference: reference, negativeFill: negativeFill,
                          path: Self.path(points: points, in: f.plot, lo: f.lo, hi: f.hi))
    }

    static func path(points: [Double], in rect: CGRect, lo: Double? = nil, hi: Double? = nil) -> Path {
        let finite = points.filter { $0.isFinite }
        let mn = lo ?? ((finite.min() ?? 0) - max((finite.max() ?? 1) - (finite.min() ?? 0), abs(finite.max() ?? 1) * 0.002, 1) * 0.08)
        let mx = hi ?? ((finite.max() ?? 1) + max((finite.max() ?? 1) - (finite.min() ?? 0), abs(finite.max() ?? 1) * 0.002, 1) * 0.08)
        let n = points.count
        let pts = points.enumerated().map { (i: Int, v: Double) -> CGPoint in
            let t = (v - mn) / max(mx - mn, 0.000_001)
            return CGPoint(x: rect.minX + rect.width * CGFloat(i) / CGFloat(max(n - 1, 1)),
                           y: rect.maxY - CGFloat(t.isFinite ? t : 0) * rect.height)
        }
        return monotonePath(pts)
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            canvas
                .id(range)
                .transition(.opacity)
            if hasLine, size.width > 0, !palette.isPhone {
                let f = Frame(size: size, points: points, reference: reference, includeZero: negativeFill)
                let p = f.point(points.count - 1, of: points.count, points[points.count - 1])
                MBChartEndDot()
                    .position(x: p.x, y: p.y)
                    .opacity(drawn >= 1 ? 1 : 0)
                    .animation(MBMotion.timed(.easeOut, MBMotion.quick).delay(reduceMotion ? 0 : 0.6), value: drawn >= 1)
                    .allowsHitTesting(false)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: Self.height)
        .animation(MBMotion.timed(.easeInOut, MBMotion.short), value: range)
        .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
        .modifier(MBChartScrub(active: selection != nil, onMove: scrub, onEnd: { selection?.wrappedValue = nil }))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(spoken)
        .modifier(MBChartAdjust(active: selection != nil, step: step))
        .accessibilityChartDescriptor(GlowChartAX(title: title, points: points))
        .onChange(of: points, initial: true) { old, new in
            rebuild()
            grow(from: old, to: new)
        }
        .onChange(of: size) { rebuild() }
        .onChange(of: reference) { rebuild() }
        .onChange(of: negativeFill) { rebuild() }
    }

    private var spoken: String {
        if let i = selection?.wrappedValue, pointTexts.indices.contains(i) { return pointTexts[i] }
        return accessibilityValue.isEmpty ? Self.defaultSpoken(points) : accessibilityValue
    }

    private func scrub(_ x: CGFloat) {
        guard hasLine, let selection, let i = Self.pick(x: x, plot: Self.plot(in: size, phone: palette.isPhone), count: points.count) else { return }
        guard selection.wrappedValue != i else { return }
        MBHaptics.play(.step)
        selection.wrappedValue = i
    }

    private func step(_ direction: AccessibilityAdjustmentDirection) {
        guard hasLine, let selection else { return }
        let now: Int = selection.wrappedValue ?? points.count - 1
        switch direction {
        case .increment: selection.wrappedValue = min(now + 1, points.count - 1)
        case .decrement: selection.wrappedValue = max(now - 1, 0)
        @unknown default: break
        }
    }

    private func grow(from old: [Double], to new: [Double]) {
        defer { seenPoints = new }
        guard new.count >= 2 else { return }
        if seenPoints.count < 2 {
            guard drawn == 0 else { return }
            withAnimation(MBMotion.draw) { drawn = 1 }
            return
        }
        guard new.count == old.count + 1, Array(new.dropLast()) == old else { return }
        if reduceMotion {
            drawn = 1
            return
        }
        drawn = CGFloat(new.count - 2) / CGFloat(new.count - 1)
        withAnimation(MBMotion.timed(.easeInOut, MBMotion.medium)) { drawn = 1 }
    }

    private var canvas: some View {
        Canvas { ctx, sz in
            if palette.isPhone { drawPhone(ctx, sz) } else { draw(ctx, sz) }
        }
        .mask(alignment: .leading) {
            Rectangle().scaleEffect(x: reduceMotion ? 1 : max(drawn, 0.0001), anchor: .leading)
        }
        .opacity(reduceMotion ? drawn : 1)
    }

    private func draw(_ context: GraphicsContext, _ sz: CGSize) {
        var ctx = context
        let f = Frame(size: sz, points: points, reference: reference, includeZero: negativeFill)
        let micro = MBFont.font(.micro, type)
        func label(_ s: String, _ color: Color) -> GraphicsContext.ResolvedText {
            context.resolve(Text(s).font(micro).foregroundStyle(color))
        }

        let dash = StrokeStyle(lineWidth: 1, dash: [2, 4])
        for i in 0..<4 {
            let y = f.plot.minY + f.plot.height * CGFloat(i) / 3
            var g = Path()
            g.move(to: CGPoint(x: f.plot.minX, y: y))
            g.addLine(to: CGPoint(x: f.plot.maxX, y: y))
            ctx.stroke(g, with: .color(MB.gridLine), style: dash)
            if i < valueLabels.count {
                ctx.draw(label(valueLabels[i], MB.inkFaint), at: CGPoint(x: f.plot.maxX + 8, y: y), anchor: .leading)
            }
        }

        guard hasLine else {
            let mid = f.plot.midY
            var flat = Path()
            flat.move(to: CGPoint(x: f.plot.minX, y: mid))
            flat.addLine(to: CGPoint(x: f.plot.maxX, y: mid))
            ctx.stroke(flat, with: .color(MB.inkFaint), style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [4, 4]))
            if let emptyText {
                ctx.draw(label(emptyText, MB.inkFaint), at: CGPoint(x: f.plot.midX, y: mid - 14), anchor: .center)
            }
            return
        }

        let n = points.count
        let pts = points.enumerated().map { f.point($0.offset, of: n, $0.element) }
        let line = linePath(f, sz)
        let last = pts[n - 1]

        let col = CGRect(x: last.x - 11, y: f.plot.minY, width: 22, height: f.plot.height)
        ctx.fill(Path(roundedRect: col, cornerRadius: 11), with: .color(MB.brass.opacity(0.08)))
        var stem = Path()
        stem.move(to: last)
        stem.addLine(to: CGPoint(x: last.x, y: f.plot.maxY))
        ctx.stroke(stem, with: .color(MB.brass.opacity(0.5)), style: StrokeStyle(lineWidth: 1, dash: [1.5, 3]))

        if let reference, reference.isFinite {
            let y = f.y(reference)
            var r = Path()
            r.move(to: CGPoint(x: f.plot.minX, y: y))
            r.addLine(to: CGPoint(x: f.plot.maxX, y: y))
            ctx.stroke(r, with: .color(MB.inkFaint), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
            if !referenceLabel.isEmpty {
                ctx.draw(label(referenceLabel, MB.inkFaint), at: CGPoint(x: f.plot.maxX + 8, y: y), anchor: .leading)
            }
        }

        var area = line
        area.addLine(to: CGPoint(x: last.x, y: f.plot.maxY))
        area.addLine(to: CGPoint(x: pts[0].x, y: f.plot.maxY))
        area.closeSubpath()
        ctx.drawLayer { l in
            l.fill(area, with: .linearGradient(
                Gradient(colors: [MB.brass.opacity(0.16), MB.brass.opacity(0)]),
                startPoint: CGPoint(x: 0, y: f.plot.minY), endPoint: CGPoint(x: 0, y: f.plot.maxY)))
            l.blendMode = .destinationIn
            l.fill(Path(CGRect(origin: .zero, size: sz)), with: .linearGradient(
                Gradient(colors: [Color.white.opacity(0.45), Color.white]),
                startPoint: CGPoint(x: f.plot.minX, y: 0),
                endPoint: CGPoint(x: f.plot.minX + f.plot.width * 0.6, y: 0)))
        }

        if negativeFill {
            let zy = f.y(0)
            var neg = line
            neg.addLine(to: CGPoint(x: last.x, y: zy))
            neg.addLine(to: CGPoint(x: pts[0].x, y: zy))
            neg.closeSubpath()
            ctx.drawLayer { l in
                l.clip(to: Path(CGRect(x: 0, y: zy, width: sz.width, height: max(sz.height - zy, 0))))
                l.fill(neg, with: .color(MB.loss.opacity(0.22)))
            }
        }

        ctx.stroke(line, with: .color(MB.litBrass),
                   style: StrokeStyle(lineWidth: MB.Stroke.chart, lineCap: .round, lineJoin: .round))

        if range != .year {
            let step = range == .week ? 1 : 7
            for i in stride(from: n - 1 - step, through: 0, by: -step) {
                let c = pts[i]
                let ring = Path(ellipseIn: CGRect(x: c.x - 3.1, y: c.y - 3.1, width: 6.2, height: 6.2))
                ctx.fill(ring, with: .color(MB.ground))
                ctx.stroke(ring, with: .color(MB.brass), lineWidth: 1.5)
            }
        }

        let count = labels.count
        var taken: [CGRect] = []
        if let s = labels.last {
            let t = context.resolve(Text(s).font(micro).foregroundStyle(MB.brassInk))
            let width = max(42, t.measure(in: CGSize(width: sz.width, height: 16)).width + 14)
            let pill = CGRect(x: min(max(last.x - width / 2, 0), sz.width - width), y: f.plot.maxY + 6, width: width, height: 16)
            ctx.fill(Path(roundedRect: pill, cornerRadius: 8), with: .color(MB.brass))
            ctx.draw(t, at: CGPoint(x: pill.midX, y: pill.midY), anchor: .center)
            taken.append(pill.insetBy(dx: -6, dy: 0))
        }
        for (i, s) in labels.enumerated().dropLast() {
            let x = f.plot.minX + f.plot.width * CGFloat(i) / CGFloat(max(count - 1, 1))
            let t = label(s, MB.inkFaint)
            let width = t.measure(in: CGSize(width: sz.width, height: 16)).width
            let box = CGRect(x: min(max(x - width / 2, 0), sz.width - width), y: f.plot.maxY + 6, width: width, height: 16)
            if taken.contains(where: { $0.intersects(box) }) { continue }
            taken.append(box.insetBy(dx: -6, dy: 0))
            ctx.draw(t, at: CGPoint(x: box.midX, y: box.midY), anchor: .center)
        }
    }

    private func drawPhone(_ context: GraphicsContext, _ sz: CGSize) {
        let f = Frame(size: sz, points: points, reference: reference, includeZero: negativeFill, phone: true)
        let micro = MBFont.font(.micro, min(type, .xxLarge), family: palette.fonts.figure)
        func label(_ s: String) -> GraphicsContext.ResolvedText {
            context.resolve(Text(s).font(micro).foregroundStyle(palette.look.inkSoft))
        }

        var base = Path()
        base.move(to: CGPoint(x: f.plot.minX, y: f.plot.maxY))
        base.addLine(to: CGPoint(x: f.plot.maxX, y: f.plot.maxY))
        context.stroke(base, with: .color(palette.hair), lineWidth: MB.Stroke.hair)

        guard hasLine else {
            if let emptyText {
                context.draw(label(emptyText), at: CGPoint(x: f.plot.midX, y: f.plot.midY), anchor: .center)
            }
            return
        }

        let n = points.count
        let pts = points.enumerated().map { f.point($0.offset, of: n, $0.element) }
        let line = linePath(f, sz)
        var area = line
        area.addLine(to: CGPoint(x: pts[n - 1].x, y: f.plot.maxY))
        area.addLine(to: CGPoint(x: pts[0].x, y: f.plot.maxY))
        area.closeSubpath()
        context.fill(area, with: .color(accent.color.opacity(MBPhoneGlass.chartFill)))
        context.stroke(line, with: .color(accent.color), style: StrokeStyle(lineWidth: MB.Stroke.rim, lineCap: .round, lineJoin: .round))

        let picked: Int? = selection?.wrappedValue.flatMap { pts.indices.contains($0) ? $0 : nil }
        let shown: CGPoint = pts[picked ?? n - 1]
        if picked != nil {
            var cross = Path()
            cross.move(to: CGPoint(x: shown.x, y: f.plot.minY))
            cross.addLine(to: CGPoint(x: shown.x, y: f.plot.maxY))
            context.stroke(cross, with: .color(palette.look.ink.opacity(MBPhoneGlass.cross)), lineWidth: MB.Stroke.hair)
        }
        let dot = Path(ellipseIn: CGRect(x: shown.x - 5, y: shown.y - 5, width: 10, height: 10))
        context.fill(dot, with: .color(accent.color))
        context.stroke(dot, with: .color(palette.ground), lineWidth: MB.Stroke.rim)

        var taken: [CGRect] = []
        for i in labels.indices.reversed() {
            let x = f.plot.minX + f.plot.width * CGFloat(i) / CGFloat(max(labels.count - 1, 1))
            let t = label(labels[i])
            let width = t.measure(in: CGSize(width: sz.width, height: sz.height)).width
            let box = CGRect(x: min(max(x - width / 2, 0), sz.width - width), y: f.plot.maxY + MB.Space.snug, width: width, height: MB.Space.page)
            if taken.contains(where: { $0.intersects(box) }) { continue }
            taken.append(box.insetBy(dx: -MB.Space.snug, dy: 0))
            context.draw(t, at: CGPoint(x: box.midX, y: box.midY), anchor: .center)
        }
    }

    static func monotonePath(_ pts: [CGPoint]) -> Path {
        var path = Path()
        guard let first = pts.first else { return path }
        path.move(to: first)
        let n = pts.count
        guard n >= 2 else { return path }
        if n == 2 {
            path.addLine(to: pts[1])
            return path
        }
        var d = [CGFloat](repeating: 0, count: n - 1)
        var h = [CGFloat](repeating: 0, count: n - 1)
        for i in 0..<(n - 1) {
            h[i] = pts[i + 1].x - pts[i].x
            d[i] = h[i] == 0 ? 0 : (pts[i + 1].y - pts[i].y) / h[i]
        }
        var m = [CGFloat](repeating: 0, count: n)
        m[0] = d[0]
        m[n - 1] = d[n - 2]
        for i in 1..<(n - 1) {
            m[i] = d[i - 1] * d[i] <= 0 ? 0 : (d[i - 1] + d[i]) / 2
        }
        for i in 0..<(n - 1) {
            if d[i] == 0 {
                m[i] = 0
                m[i + 1] = 0
                continue
            }
            let a = m[i] / d[i], b = m[i + 1] / d[i]
            let s = a * a + b * b
            if s > 9 {
                let t = 3 / s.squareRoot()
                m[i] = t * a * d[i]
                m[i + 1] = t * b * d[i]
            }
        }
        for i in 0..<(n - 1) {
            let dx = h[i] / 3
            path.addCurve(
                to: pts[i + 1],
                control1: CGPoint(x: pts[i].x + dx, y: pts[i].y + m[i] * dx),
                control2: CGPoint(x: pts[i + 1].x - dx, y: pts[i + 1].y - m[i + 1] * dx))
        }
        return path
    }

    private static func defaultSpoken(_ pts: [Double]) -> String {
        guard let a = pts.first, let b = pts.last, pts.count >= 2 else { return "No data yet" }
        let change = a == 0 ? 0 : (b - a) / abs(a)
        let word = abs(change) < 0.0005 ? "flat" : (change > 0 ? "up" : "down")
        let pct = Figures.percent(abs(change), decimals: 1)
        return "From \(Int(a.rounded())) to \(Int(b.rounded())) today, \(word) \(pct)"
    }
}

private struct MBChartScrub: ViewModifier {
    let active: Bool
    let onMove: (CGFloat) -> Void
    let onEnd: () -> Void

    @ViewBuilder func body(content: Content) -> some View {
        if active {
            content.contentShape(Rectangle()).mbHorizontalDrag(onMove: onMove, onEnd: onEnd)
        } else {
            content
        }
    }
}

private struct MBChartAdjust: ViewModifier {
    let active: Bool
    let step: (AccessibilityAdjustmentDirection) -> Void

    @ViewBuilder func body(content: Content) -> some View {
        if active {
            content.accessibilityAdjustableAction { (direction: AccessibilityAdjustmentDirection) in step(direction) }
        } else {
            content
        }
    }
}

private struct MBChartEndDot: View {
    var body: some View {
        ZStack {
            Circle().fill(MB.brassHi.opacity(0.30)).frame(width: 24, height: 24)
                .mbAmbientPulse()
            Circle().fill(MB.ground).frame(width: 13, height: 13)
                .shadow(color: MB.glowHot, radius: 8)
            Circle().fill(MB.brassHi).frame(width: 9, height: 9)
        }
    }
}

private struct GlowChartAX: AXChartDescriptorRepresentable {
    let title: String
    let points: [Double]

    func makeChartDescriptor() -> AXChartDescriptor {
        let finite = points.filter { $0.isFinite }
        let lo = finite.min() ?? 0
        let hi = max(finite.max() ?? 1, lo + 1)
        let x = AXNumericDataAxisDescriptor(title: "Day", range: 0...Double(max(points.count - 1, 1)),
                                            gridlinePositions: []) { "\(Int($0) + 1)" }
        let y = AXNumericDataAxisDescriptor(title: title, range: lo...hi, gridlinePositions: []) {
            String(Int($0.rounded()))
        }
        let series = AXDataSeriesDescriptor(
            name: title, isContinuous: true,
            dataPoints: points.enumerated().map { AXDataPoint(x: Double($0.offset), y: $0.element) })
        return AXChartDescriptor(title: title, summary: nil, xAxis: x, yAxis: y, additionalAxes: [],
                                 series: [series])
    }

    func updateChartDescriptor(_ descriptor: AXChartDescriptor) {}
}
