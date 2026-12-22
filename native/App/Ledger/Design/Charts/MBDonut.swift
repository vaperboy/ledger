import Countries
import SwiftUI

struct MBDonut: View {
    struct Slice: Hashable, Identifiable {
        let id: String
        let label: String
        let value: Double
        let color: Color
    }

    let slices: [Slice]
    let centre: String
    let centreCaption: String

    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @State private var progress: Double = 0

    private var total: Double { slices.reduce(0) { $0 + max($1.value, 0) } }

    private var spoken: String {
        let sum = total
        guard sum > 0 else { return "" }
        return slices.map { "\($0.label) \(Figures.percent(max($0.value, 0) / sum, decimals: 0))" }.joined(separator: ", ")
    }

    var body: some View {
        ZStack {
            ring
                .id(slices)
                .transition(.opacity)
                .mask(mask)
                .opacity(reduceMotion ? progress : 1)
            VStack(spacing: 1) {
                Text(centre).mbText(.rowFigure).lineLimit(1).minimumScaleFactor(0.6)
                Text(centreCaption).mbText(.micro)
            }
            .padding(MB.Space.l)
        }
        .frame(width: 132, height: 132)
        .animation(MBMotion.timed(.easeInOut, MBMotion.short), value: slices)
        .onAppear { withAnimation(MBMotion.draw) { progress = 1 } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Costs")
        .accessibilityValue(spoken)
    }

    @ViewBuilder private var mask: some View {
        if reduceMotion {
            Color.white
        } else {
            Circle()
                .trim(from: 0, to: progress)
                .stroke(Color.white, style: StrokeStyle(lineWidth: 40))
                .rotationEffect(.degrees(-90))
                .padding(-4)
        }
    }

    private var ring: some View {
        Canvas { context, size in
            let sum = total
            guard sum > 0 else { return }
            let width: CGFloat = 18
            let radius = (min(size.width, size.height) - width) / 2
            let centrePoint = CGPoint(x: size.width / 2, y: size.height / 2)
            var start = -90.0
            for slice in slices where slice.value > 0 {
                let sweep = slice.value / sum * 360
                let gap = sweep > 3 ? 1.5 : 0
                var path = Path()
                path.addArc(center: centrePoint, radius: radius,
                            startAngle: .degrees(start + gap / 2), endAngle: .degrees(start + sweep - gap / 2), clockwise: false)
                context.stroke(path, with: .color(slice.color), style: StrokeStyle(lineWidth: width, lineCap: .butt))
                start += sweep
            }
        }
    }
}
