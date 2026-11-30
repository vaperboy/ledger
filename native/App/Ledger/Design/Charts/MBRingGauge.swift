import SwiftUI

/// A ring that fills from 12 o'clock; the one gauge for progress, stock, wear and time left.
struct MBRingGauge: View {
    enum Tone { case brass, gain, caution, loss }
    enum Style { case fill, segments(Int), thinning }

    /// 0 to 1. For `.thinning` it is the share of time left.
    let value: Double
    let label: String
    var tone: Tone = .brass
    /// One of 28, 44, 64 or 96.
    var size: CGFloat = 44
    var style: Style = .fill
    var centre: String? = nil
    var showsValue: Bool = true

    @State private var shown: Double = 0

    private var clamped: Double { value.isFinite ? min(max(value, 0), 1) : 0 }
    private var percent: Int { Int((clamped * 100).rounded()) }
    private var lineWidth: CGFloat { size <= 28 ? 2.6 : MB.Stroke.gauge }

    private var fillColor: Color {
        if case .thinning = style, clamped < 0.25 { return MB.caution }
        switch tone {
        case .brass: return MB.brassHi
        case .gain: return MB.gain
        case .caution: return MB.caution
        case .loss: return MB.loss
        }
    }

    var body: some View {
        ZStack {
            rings
            if showsValue, size > 28 {
                Text(centre ?? "\(percent)")
                    .mbText(size >= 64 ? .cardFigure : .smallFigure)
                    .contentTransition(.numericText())
                    .animation(MBMotion.fade, value: centre ?? "\(percent)")
            }
        }
        .frame(width: size, height: size)
        .onAppear { withAnimation(MBMotion.gauge) { shown = clamped } }
        .onChange(of: clamped) { _, new in withAnimation(MBMotion.gauge) { shown = new } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(centre ?? "\(percent) percent")
    }

    @ViewBuilder private var rings: some View {
        let inset = lineWidth / 2
        switch style {
        case .fill, .thinning:
            ZStack {
                Circle().inset(by: inset).stroke(MB.hair, lineWidth: lineWidth)
                Circle().inset(by: inset)
                    .trim(from: 0, to: shown)
                    .stroke(fillColor, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
        case .segments(let count):
            let n = max(count, 1)
            ZStack {
                ForEach(0..<n, id: \.self) { i in
                    let arc = MBGaugeArc(index: i, count: n)
                    arc.inset(by: inset).stroke(MB.hair, style: StrokeStyle(lineWidth: lineWidth, lineCap: .butt))
                    arc.inset(by: inset)
                        .trim(from: 0, to: min(max(shown * Double(n) - Double(i), 0), 1))
                        .stroke(fillColor, style: StrokeStyle(lineWidth: lineWidth, lineCap: .butt))
                }
            }
        }
    }
}

/// One of n arcs around the ring, separated by 6 degree gaps, starting at 12 o'clock.
private struct MBGaugeArc: InsettableShape {
    let index: Int
    let count: Int
    var insetAmount: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let slice = 360.0 / Double(count)
        let gap = count > 1 ? 6.0 : 0
        let start = -90 + slice * Double(index) + gap / 2
        var p = Path()
        p.addArc(center: CGPoint(x: rect.midX, y: rect.midY), radius: min(rect.width, rect.height) / 2 - insetAmount,
                 startAngle: .degrees(start), endAngle: .degrees(start + slice - gap), clockwise: false)
        return p
    }

    func inset(by amount: CGFloat) -> MBGaugeArc {
        var copy = self
        copy.insetAmount += amount
        return copy
    }
}
