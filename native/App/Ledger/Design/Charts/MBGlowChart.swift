import Accessibility
import SwiftUI

/// The hero line chart: a flat brass line over a soft area, one glowing end dot, and axis words.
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

    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var type
    @State private var drawn: CGFloat = 0
    @State private var size: CGSize = .zero
    @State private var cache: PathCache? = nil
    @State private var seenPoints: [Double] = []

    static let height: CGFloat = 116
    fileprivate static let leftInset: CGFloat = 18
    fileprivate static let plotTop: CGFloat = 10
    fileprivate static let baselineInset: CGFloat = 24

    /// Plot rectangle and the y-range of one drawing; shared by the canvas and the end dot.
    fileprivate struct Frame {
        let plot: CGRect
        let lo: Double
        let hi: Double

        init(size: CGSize, points: [Double], reference: Double?, includeZero: Bool) {
            plot = CGRect(
                x: MBGlowChart.leftInset, y: MBGlowChart.plotTop,
                width: max(size.width * 0.82 - MBGlowChart.leftInset, 1),
                height: max(size.height - MBGlowChart.plotTop - MBGlowChart.baselineInset, 1))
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
        let f = Frame(size: size, points: points, reference: reference, includeZero: negativeFill)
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
            if hasLine, size.width > 0 {
                let f = Frame(size: size, points: points, reference: reference, includeZero: negativeFill)
                let p = f.point(points.count - 1, of: points.count, points[points.count - 1])
                MBChartEndDot()
                    .position(x: p.x, y: p.y)
                    .opacity(drawn >= 1 ? 1 : 0)
                    .animation(.easeOut(duration: 0.15).delay(reduceMotion ? 0 : 0.6), value: drawn >= 1)
                    .allowsHitTesting(false)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: Self.height)
        .animation(.easeInOut(duration: 0.25), value: range)
        .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Net worth chart")
        .accessibilityValue(accessibilityValue.isEmpty ? Self.defaultSpoken(points) : accessibilityValue)
        .accessibilityChartDescriptor(GlowChartAX(points: points))
        .onChange(of: points, initial: true) { old, new in
            rebuild()
            grow(from: old, to: new)
        }
        .onChange(of: size) { rebuild() }
        .onChange(of: reference) { rebuild() }
        .onChange(of: negativeFill) { rebuild() }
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
        withAnimation(.easeInOut(duration: 0.5)) { drawn = 1 }
    }

    private var canvas: some View {
        Canvas { ctx, sz in
            draw(ctx, sz)
        }
        .mask(alignment: .leading) {
            Rectangle().scaleEffect(x: reduceMotion ? 1 : max(drawn, 0.0001), anchor: .leading)
        }
        .opacity(reduceMotion ? drawn : 1)
    }

    // MARK: Drawing

    private func draw(_ context: GraphicsContext, _ sz: CGSize) {
        var ctx = context
        let f = Frame(size: sz, points: points, reference: reference, includeZero: negativeFill)
        let micro = MBFont.font(.micro, type)
        func label(_ s: String, _ color: Color) -> GraphicsContext.ResolvedText {
            context.resolve(Text(s).font(micro).foregroundStyle(color))
        }

        // Grid: four dashed lines, the last is the baseline.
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

        // Today column and its dashed stem.
        let col = CGRect(x: last.x - 11, y: f.plot.minY, width: 22, height: f.plot.height)
        ctx.fill(Path(roundedRect: col, cornerRadius: 11), with: .color(MB.brass.opacity(0.08)))
        var stem = Path()
        stem.move(to: last)
        stem.addLine(to: CGPoint(x: last.x, y: f.plot.maxY))
        ctx.stroke(stem, with: .color(MB.brass.opacity(0.5)), style: StrokeStyle(lineWidth: 1, dash: [1.5, 3]))

        // Reference line.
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

        // Area: a vertical fade, masked left to right.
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

        // The part of the area under zero.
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

        // Rings on the weekly points.
        if range != .year {
            let step = range == .week ? 1 : 7
            for i in stride(from: n - 1 - step, through: 0, by: -step) {
                let c = pts[i]
                let ring = Path(ellipseIn: CGRect(x: c.x - 3.1, y: c.y - 3.1, width: 6.2, height: 6.2))
                ctx.fill(ring, with: .color(MB.ground))
                ctx.stroke(ring, with: .color(MB.brass), lineWidth: 1.5)
            }
        }

        // X axis words; the last one is the Today pill.
        let count = labels.count
        for (i, s) in labels.enumerated() {
            let x = f.plot.minX + f.plot.width * CGFloat(i) / CGFloat(max(count - 1, 1))
            if i == count - 1 {
                let pill = CGRect(x: last.x - 21, y: f.plot.maxY + 6, width: 42, height: 16)
                ctx.fill(Path(roundedRect: pill, cornerRadius: 8), with: .color(MB.brass))
                let t = context.resolve(Text(s).font(micro).foregroundStyle(MB.brassInk))
                ctx.draw(t, at: CGPoint(x: pill.midX, y: pill.midY), anchor: .center)
            } else {
                ctx.draw(label(s, MB.inkFaint), at: CGPoint(x: x, y: f.plot.maxY + 14), anchor: .center)
            }
        }
    }

    // MARK: Curve

    /// Smooth curve through the points that never overshoots them (Fritsch-Carlson tangents).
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
        let change = a == 0 ? 0 : (b - a) / abs(a) * 100
        let word = abs(change) < 0.05 ? "flat" : (change > 0 ? "up" : "down")
        let pct = String(format: "%.1f", abs(change))
        return "From \(Int(a.rounded())) to \(Int(b.rounded())) today, \(word) \(pct) percent"
    }
}

/// The glowing end dot; kept apart from the canvas so its glow never redraws the chart.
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

/// Reads the chart as one series named "Net worth".
private struct GlowChartAX: AXChartDescriptorRepresentable {
    let points: [Double]

    func makeChartDescriptor() -> AXChartDescriptor {
        let finite = points.filter { $0.isFinite }
        let lo = finite.min() ?? 0
        let hi = max(finite.max() ?? 1, lo + 1)
        let x = AXNumericDataAxisDescriptor(title: "Day", range: 0...Double(max(points.count - 1, 1)),
                                            gridlinePositions: []) { "\(Int($0) + 1)" }
        let y = AXNumericDataAxisDescriptor(title: "Net worth", range: lo...hi, gridlinePositions: []) {
            String(Int($0.rounded()))
        }
        let series = AXDataSeriesDescriptor(
            name: "Net worth", isContinuous: true,
            dataPoints: points.enumerated().map { AXDataPoint(x: Double($0.offset), y: $0.element) })
        return AXChartDescriptor(title: "Net worth chart", summary: nil, xAxis: x, yAxis: y, additionalAxes: [],
                                 series: [series])
    }

    func updateChartDescriptor(_ descriptor: AXChartDescriptor) {}
}
