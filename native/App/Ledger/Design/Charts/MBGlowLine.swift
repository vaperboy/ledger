import SwiftUI

struct MBGlowLine: View {
    let points: [Double]
    var label: String
    var spoken: String
    var height: CGFloat = 128

    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @Environment(\.mbPalette) private var palette
    @State private var drawn: CGFloat = 0

    private static let marker: CGFloat = 7

    private var hasLine: Bool { points.count >= 2 }
    private var lineColour: Color { palette.player?.chart.first ?? MB.chartLine }
    private var glowColour: Color { palette.player == nil ? MB.chartGlow : lineColour.opacity(0.55) }
    private var fillColours: [Color] { palette.player == nil ? [MB.chartFillTop, MB.chartFillBottom] : [lineColour.opacity(0.2), lineColour.opacity(0)] }
    private var lossColour: Color { palette.player.map { (p: PlayerLook) -> Color in p.loss.opacity(0.55) } ?? MB.chartLossLine }
    private var dotColour: Color { palette.player?.solid ?? MB.ground }

    var body: some View {
        Canvas { context, size in draw(context, size) }
            .mask(alignment: .leading) {
                Rectangle().scaleEffect(x: reduceMotion ? 1 : max(drawn, 0.0001), anchor: .leading)
            }
            .opacity(reduceMotion ? max(drawn, 0.0001) : 1)
            .frame(maxWidth: .infinity)
            .frame(height: height)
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
        guard hasLine else { return }
        let pts = positions(rect)
        let line = MBGlowChart.monotonePath(pts)
        let last = pts[pts.count - 1]

        if let zero = zeroY(rect) {
            var base = Path()
            base.move(to: CGPoint(x: rect.minX, y: zero))
            base.addLine(to: CGPoint(x: rect.maxX, y: zero))
            ctx.stroke(base, with: .color(lossColour), style: StrokeStyle(lineWidth: 1, dash: [3, 4]))
        }

        var area = line
        area.addLine(to: CGPoint(x: last.x, y: size.height))
        area.addLine(to: CGPoint(x: pts[0].x, y: size.height))
        area.closeSubpath()
        ctx.fill(area, with: .linearGradient(Gradient(colors: fillColours),
                                             startPoint: CGPoint(x: 0, y: rect.minY), endPoint: CGPoint(x: 0, y: size.height)))

        ctx.drawLayer { layer in
            layer.addFilter(.blur(radius: 6))
            layer.stroke(line, with: .color(glowColour), style: StrokeStyle(lineWidth: 6, lineCap: .round, lineJoin: .round))
        }
        ctx.stroke(line, with: .color(lineColour), style: StrokeStyle(lineWidth: MB.Stroke.chart, lineCap: .round, lineJoin: .round))

        let r = Self.marker
        let halo = Path(ellipseIn: CGRect(x: last.x - r * 1.9, y: last.y - r * 1.9, width: r * 3.8, height: r * 3.8))
        ctx.fill(halo, with: .radialGradient(Gradient(colors: [glowColour, .clear]), center: last, startRadius: 0, endRadius: r * 1.9))
        let ring = Path(ellipseIn: CGRect(x: last.x - r, y: last.y - r, width: r * 2, height: r * 2))
        ctx.fill(ring, with: .color(dotColour))
        ctx.stroke(ring, with: .color(lineColour), lineWidth: 2.4)
    }
}
