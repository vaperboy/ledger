import Countries
import SwiftUI

struct MBRingGauge: View {
    enum Tone { case brass, gain, caution, loss }
    enum Style { case fill, segments(Int), thinning }
    enum Size: CGFloat { case s28 = 28, s44 = 44, s64 = 64, s96 = 96 }

    let value: Double
    let label: String
    let tone: Tone
    let size: Size
    var style: Style = .fill
    var centre: String? = nil

    @State private var shown: Double = 0
    @Environment(\.mbPalette) private var palette
    @Environment(\.mbAccent) private var accent

    private var clamped: Double { value.isFinite ? min(max(value, 0), 1) : 0 }
    private var percent: String { Figures.percent(clamped, decimals: 0) }
    private var lineWidth: CGFloat { size == .s28 ? 2.6 : MB.Stroke.gauge }

    private var fillColor: Color {
        if case .thinning = style, clamped < 0.25 { return palette.ink(MB.caution, accent) }
        switch tone {
        case .brass: return palette.ink(MB.brassHi, accent)
        case .gain: return palette.ink(MB.gain, accent)
        case .caution: return palette.ink(MB.caution, accent)
        case .loss: return palette.ink(MB.loss, accent)
        }
    }

    var body: some View {
        ZStack {
            rings
            if let centre, size != .s28 {
                Text(centre)
                    .mbText(size == .s44 ? .smallFigure : .cardFigure)
                    .contentTransition(.numericText())
                    .animation(MBMotion.fade, value: centre)
            }
        }
        .frame(width: size.rawValue, height: size.rawValue)
        .onAppear { withAnimation(MBMotion.gauge) { shown = clamped } }
        .onChange(of: clamped) { _, new in withAnimation(MBMotion.gauge) { shown = new } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(centre ?? percent)
    }

    @ViewBuilder private var rings: some View {
        let inset = lineWidth / 2
        switch style {
        case .fill, .thinning:
            ZStack {
                Circle().inset(by: inset).stroke(palette.track, lineWidth: lineWidth)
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
                    arc.inset(by: inset).stroke(palette.track, style: StrokeStyle(lineWidth: lineWidth, lineCap: .butt))
                    arc.inset(by: inset)
                        .trim(from: 0, to: min(max(shown * Double(n) - Double(i), 0), 1))
                        .stroke(fillColor, style: StrokeStyle(lineWidth: lineWidth, lineCap: .butt))
                }
            }
        }
    }
}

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
