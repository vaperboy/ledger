import SwiftUI

struct MBGlowLine: View {
    let points: [Double]
    var emptyText: String
    var label: String
    var spoken: String

    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var type
    @State private var drawn: CGFloat = 0

    static let height: CGFloat = 128
    private static let marker: CGFloat = 7

    private var hasLine: Bool { points.count >= 2 }

    var body: some View {
        Canvas { context, size in draw(context, size) }
            .mask(alignment: .leading) {
                Rectangle().scaleEffect(x: reduceMotion ? 1 : max(drawn, 0.0001), anchor: .leading)
            }
            .opacity(reduceMotion ? max(drawn, 0.0001) : 1)
            .frame(maxWidth: .infinity)
            .frame(height: Self.height)
            .onChange(of: points, initial: true) { _, _ in grow() }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(label)
            .accessibilityValue(spoken)
    }

    private func grow() {
        if reduceMotion {
            drawn = 1
            return
        }
        drawn = 0
        withAnimation(MBMotion.draw) { drawn = 1 }
    }

    private func plot(_ size: CGSize) -> CGRect {
        let m = Self.marker + 3
        return CGRect(x: 2, y: m, width: max(size.width - 2 - m, 1), height: max(size.height - m * 2, 1))
    }

    private func positions(_ rect: CGRect) -> [CGPoint] {
        let finite = points.map { $0.isFinite ? $0 : 0 }
        var lo = finite.min() ?? 0
        var hi = finite.max() ?? 1
        if hi - lo < 0.000_001 {
            lo -= 1
            hi += 1
        }
        let n = finite.count
        return finite.enumerated().map { (i: Int, v: Double) -> CGPoint in
            CGPoint(x: rect.minX + rect.width * CGFloat(i) / CGFloat(max(n - 1, 1)),
                    y: rect.maxY - CGFloat((v - lo) / (hi - lo)) * rect.height)
        }
    }

    private func zeroY(_ rect: CGRect) -> CGFloat? {
        let finite = points.filter { $0.isFinite }
        guard let lo = finite.min(), let hi = finite.max(), lo < 0, hi > 0 else { return nil }
        return rect.maxY - CGFloat((0 - lo) / (hi - lo)) * rect.height
    }

    private func draw(_ context: GraphicsContext, _ size: CGSize) {
        var ctx = context
        let rect = plot(size)
        guard hasLine else {
            var flat = Path()
            flat.move(to: CGPoint(x: rect.minX, y: rect.midY))
            flat.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
            ctx.stroke(flat, with: .color(MB.inkFaint), style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [4, 4]))
            let role: MBTextRole = .caption
            let face: Font = MBFont.font(role, type)
            let text = context.resolve(Text(emptyText).font(face).foregroundStyle(MB.inkSoft))
            ctx.draw(text, at: CGPoint(x: rect.midX, y: rect.midY - 16), anchor: .center)
            return
        }
        let pts = positions(rect)
        let line = MBGlowChart.monotonePath(pts)
        let last = pts[pts.count - 1]

        if let zero = zeroY(rect) {
            var base = Path()
            base.move(to: CGPoint(x: rect.minX, y: zero))
            base.addLine(to: CGPoint(x: rect.maxX, y: zero))
            ctx.stroke(base, with: .color(MB.chartLossLine), style: StrokeStyle(lineWidth: 1, dash: [3, 4]))
        }

        var area = line
        area.addLine(to: CGPoint(x: last.x, y: size.height))
        area.addLine(to: CGPoint(x: pts[0].x, y: size.height))
        area.closeSubpath()
        ctx.fill(area, with: .linearGradient(Gradient(colors: [MB.chartFillTop, MB.chartFillBottom]),
                                             startPoint: CGPoint(x: 0, y: rect.minY), endPoint: CGPoint(x: 0, y: size.height)))

        ctx.drawLayer { layer in
            layer.addFilter(.blur(radius: 6))
            layer.stroke(line, with: .color(MB.chartGlow), style: StrokeStyle(lineWidth: 6, lineCap: .round, lineJoin: .round))
        }
        ctx.stroke(line, with: .color(MB.chartLine), style: StrokeStyle(lineWidth: MB.Stroke.chart, lineCap: .round, lineJoin: .round))

        let r = Self.marker
        let halo = Path(ellipseIn: CGRect(x: last.x - r * 1.9, y: last.y - r * 1.9, width: r * 3.8, height: r * 3.8))
        ctx.fill(halo, with: .radialGradient(Gradient(colors: [MB.chartGlow, .clear]), center: last, startRadius: 0, endRadius: r * 1.9))
        let ring = Path(ellipseIn: CGRect(x: last.x - r, y: last.y - r, width: r * 2, height: r * 2))
        ctx.fill(ring, with: .color(MB.ground))
        ctx.stroke(ring, with: .color(MB.chartLine), lineWidth: 2.4)
    }
}
