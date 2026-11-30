import SwiftUI

/// How a series changed between two draws, so a new day extends the line instead of redrawing it.
private enum MBSeriesStep {
    case grow
    case slide
    case tail
    case still

    static func between(_ old: [Double], _ new: [Double]) -> MBSeriesStep {
        guard old.count >= 2, new.count >= 2 else { return .still }
        if new.count == old.count + 1, Array(new.dropLast()) == old { return .grow }
        if new.count == old.count, old.count >= 3, Array(new.dropLast()) == Array(old.dropFirst()) { return .slide }
        if new.count == old.count, Array(new.dropLast()) == Array(old.dropLast()) { return .tail }
        return .still
    }
}

/// The line or area of a series, interpolated between two series while `phase` runs from `base` to `base + 1`.
private struct MBSeriesShape: Shape {
    var to: [Double]
    var from: [Double]
    var step: MBSeriesStep
    var area: Bool
    var phase: Double
    var base: Double
    var range: ([Double]) -> (Double, Double)

    var animatableData: Double {
        get { phase }
        set { phase = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let n: Int = to.count
        guard n >= 2 else { return Path() }
        let t: Double = step == .still ? 1 : min(max(phase - base, 0), 1)
        var pts: [(x: Double, v: Double)] = []
        let lo: Double, hi: Double
        if t >= 1 {
            for (j, v) in to.enumerated() { pts.append((Double(j) / Double(n - 1), v)) }
            let r = range(to)
            lo = r.0
            hi = r.1
        } else {
            let a = range(from), b = range(to)
            lo = a.0 + (b.0 - a.0) * t
            hi = a.1 + (b.1 - a.1) * t
            let last: Double = (from.last ?? 0) + ((to.last ?? 0) - (from.last ?? 0)) * t
            switch step {
            case .slide:
                pts.append((-t / Double(n - 1), from.first ?? 0))
                for j in 0..<(n - 1) { pts.append(((Double(j) + 1 - t) / Double(n - 1), to[j])) }
            case .grow:
                let d: Double = Double(n - 2) + t
                for j in 0..<(n - 1) { pts.append((Double(j) / d, to[j])) }
            case .tail, .still:
                for j in 0..<(n - 1) { pts.append((Double(j) / Double(n - 1), to[j])) }
            }
            pts.append((1, last))
        }
        let span: Double = max(hi - lo, abs(hi) * 0.002, 1)
        func fin(_ v: Double) -> CGFloat { v.isFinite ? CGFloat(v) : 0 }
        let points: [CGPoint] = pts.map { (q: (x: Double, v: Double)) -> CGPoint in
            CGPoint(x: rect.minX + rect.width * fin(q.x),
                    y: rect.minY + rect.height * (1 - fin((q.v - lo) / span)) * 0.9 + rect.height * 0.05)
        }
        guard rect.width.isFinite, rect.height.isFinite, !points.isEmpty else { return Path() }
        var p = MBGlowChart.monotonePath(points)
        if area {
            p.addLine(to: CGPoint(x: points[points.count - 1].x, y: rect.maxY))
            p.addLine(to: CGPoint(x: points[0].x, y: rect.maxY))
            p.closeSubpath()
        }
        return p
    }
}

/// A small flat trend line with a soft area and a ring on the latest value.
struct MBSparkline: View {
    enum Tone { case neutral, gain, loss }

    let points: [Double]
    var tone: Tone = .neutral
    /// Spoken trend. nil reads "rising", "falling" or "flat"; an empty string hides the sparkline from VoiceOver.
    var spoken: String? = nil

    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @State private var drawn: [Double]? = nil
    @State private var before: [Double] = []
    @State private var step: MBSeriesStep = .still
    @State private var phase: Double = 0
    @State private var base: Double = 0
    @State private var reveal: CGFloat = 0

    private static func scale(_ v: [Double]) -> (Double, Double) { (v.min() ?? 0, v.max() ?? 0) }

    private var ringColor: Color {
        switch tone {
        case .neutral: return MB.brass
        case .gain: return MB.gain
        case .loss: return MB.loss
        }
    }

    var body: some View {
        let to: [Double] = drawn ?? points
        ZStack {
            MBSeriesShape(to: to, from: before, step: step, area: true, phase: phase, base: base, range: Self.scale)
                .fill(LinearGradient(colors: [MB.brass.opacity(0.14), MB.brass.opacity(0)],
                                     startPoint: .top, endPoint: .bottom))
                .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.55)],
                                     startPoint: .leading, endPoint: .trailing))
            MBSeriesShape(to: to, from: before, step: step, area: false, phase: phase, base: base, range: Self.scale)
                .stroke(MB.brass, style: StrokeStyle(lineWidth: MB.Stroke.spark, lineCap: .round, lineJoin: .round))
            Canvas { ctx, size in
                guard to.count >= 2 else { return }
                let (lo, hi) = Self.scale(to)
                let span = max(hi - lo, abs(hi) * 0.002, 1)
                let v = to[to.count - 1]
                let y = size.height * (1 - CGFloat((v - lo) / span)) * 0.9 + size.height * 0.05
                let ring = Path(ellipseIn: CGRect(x: size.width - 2.6, y: y - 2.6, width: 5.2, height: 5.2))
                ctx.fill(ring, with: .color(MB.cardBottom))
                ctx.stroke(ring, with: .color(ringColor), lineWidth: 1.4)
            }
            .opacity(reveal)
        }
        .padding(.horizontal, 4)
        .frame(minWidth: 64, maxWidth: .infinity)
        .frame(height: 30)
        .mask(alignment: .leading) {
            Rectangle().scaleEffect(x: reduceMotion ? 1 : max(reveal, 0.0001), anchor: .leading)
        }
        .opacity(reduceMotion ? reveal : 1)
        .onAppear {
            guard reveal == 0 else { return }
            withAnimation(MBMotion.draw) { reveal = 1 }
        }
        .onChange(of: points) { old, new in
            let kind: MBSeriesStep = reduceMotion ? .still : MBSeriesStep.between(drawn ?? old, new)
            before = drawn ?? old
            step = kind
            base = phase
            drawn = new
            if kind == .still {
                phase = base + 1
            } else {
                withAnimation(.easeInOut(duration: 0.5)) { phase = base + 1 }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityHidden(spoken == "")
        .accessibilityLabel("Trend")
        .accessibilityValue(spoken ?? trendWord)
    }

    private var trendWord: String {
        guard let a = points.first, let b = points.last, points.count >= 2 else { return "flat" }
        let move = abs(b - a)
        if move <= max(abs(a), abs(b)) * 0.005 { return "flat" }
        return b > a ? "rising" : "falling"
    }
}
