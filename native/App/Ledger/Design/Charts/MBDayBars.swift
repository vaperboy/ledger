import SwiftUI
import Countries

struct MBDayBars: View {
    struct Bar: Equatable {
        var label: String
        var value: Double
    }

    let bars: [Bar]
    let currency: Currency
    var caption: String = ""
    var gain: Color = MB.gain
    var loss: Color = MB.loss
    var soft: Color = MB.inkSoft
    var ink: Color = MB.ink
    var line: Color = MB.inkFaint
    @Environment(\.dynamicTypeSize) private var type

    static let height: CGFloat = 112
    static let stub: CGFloat = 3

    static func scale(_ values: [Double], height: CGFloat) -> (above: CGFloat, below: CGFloat, unit: CGFloat) {
        let top: Double = max(0, values.max() ?? 0)
        let bottom: Double = max(0, -(values.min() ?? 0))
        let span: Double = max(1, top + bottom)
        let unit: CGFloat = height / CGFloat(span)
        return (CGFloat(top) * unit, CGFloat(bottom) * unit, unit)
    }

    static func abbreviated(_ label: String) -> String { String(label.prefix(3)) }

    private func figure(_ value: Double) -> String { NumberStyle.home.number(value / max(currency.rate, 0.000001), signed: true) }

    private func colour(_ value: Double) -> Color { abs(value) < 0.5 ? soft : (value > 0 ? gain : loss) }

    var body: some View {
        let parts = Self.scale(bars.map(\.value), height: Self.height)
        return VStack(alignment: .leading, spacing: MB.Space.xs) {
            HStack {
                Text(caption).mbText(.caption, color: soft)
                Spacer(minLength: MB.Space.s)
                Text(currency.amount(0)).mbText(.caption, color: soft)
            }
            HStack(alignment: .top, spacing: MB.Space.xs) {
                ForEach(Array(bars.enumerated()), id: \.offset) { (i: Int, bar: Bar) in
                    column(bar, last: i == bars.count - 1, parts: parts)
                }
            }
            .overlay(alignment: .top) {
                Rectangle().fill(line).frame(height: 1).offset(y: parts.above)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(caption)
        .accessibilityValue(bars.map { $0.label + " " + currency.change($0.value) }.joined(separator: ", "))
    }

    private func column(_ bar: Bar, last: Bool, parts: (above: CGFloat, below: CGFloat, unit: CGFloat)) -> some View {
        let tall: CGFloat = max(Self.stub, CGFloat(abs(bar.value)) * parts.unit)
        let shape = RoundedRectangle(cornerRadius: MB.Radius.tick, style: .continuous)
        return VStack(spacing: MB.Space.xxs) {
            VStack(spacing: 0) {
                VStack {
                    Spacer(minLength: 0)
                    if bar.value > 0 { shape.fill(colour(bar.value)).frame(height: tall) }
                }
                .frame(height: parts.above)
                VStack {
                    if bar.value <= 0 { shape.fill(colour(bar.value)).frame(height: tall) }
                    Spacer(minLength: 0)
                }
                .frame(height: max(parts.below, bar.value <= 0 ? Self.stub : 0))
            }
            .opacity(last ? 1 : 0.5)
            .padding(.horizontal, MB.Space.xxs)
            if !type.isAccessibilitySize {
                Text(figure(bar.value)).mbText(.micro, color: last ? ink : soft).lineLimit(1).minimumScaleFactor(0.5)
            }
            Text(Self.abbreviated(bar.label)).mbText(.caption, color: last ? ink : soft).lineLimit(1).minimumScaleFactor(0.5)
        }
        .frame(maxWidth: .infinity)
    }
}
