import SwiftUI

struct MarketBandBar: View, Equatable {
    enum Style { case row, hero }

    var low: Double
    var high: Double
    var dayLow: Double
    var dayHigh: Double
    var close: Double
    var style: Style
    var lowText: String = ""
    var highText: String = ""
    var rangeText: String = ""
    var spoken: String = ""

    static func == (a: MarketBandBar, b: MarketBandBar) -> Bool {
        a.low == b.low && a.high == b.high && a.dayLow == b.dayLow && a.dayHigh == b.dayHigh && a.close == b.close && a.style == b.style
            && a.lowText == b.lowText && a.highText == b.highText && a.rangeText == b.rangeText && a.spoken == b.spoken
    }

    @State private var width: CGFloat = 0
    @State private var trail: Double? = nil
    @State private var trailOpacity: Double = 0

    private var hero: Bool { style == .hero }
    private var barHeight: CGFloat { hero ? 24 : 12 }
    private var track: CGFloat { hero ? 8 : 4 }
    private var dot: CGFloat { hero ? 16 : 9 }

    private func place(_ v: Double) -> CGFloat {
        let span: Double = max(high - low, 0.000001)
        return CGFloat(min(max((v - low) / span, 0), 1)) * max(width - dot, 0) + dot / 2
    }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            ZStack(alignment: .leading) {
                Capsule().fill(MB.well).frame(height: track)
                Capsule().fill(MB.brassHi.opacity(0.30))
                    .frame(width: max(place(dayHigh) - place(dayLow), track), height: track)
                    .offset(x: place(dayLow))
                if let trail {
                    Circle().fill(MB.brassHi).frame(width: dot, height: dot)
                        .opacity(trailOpacity)
                        .position(x: place(trail), y: barHeight / 2)
                }
                Circle().fill(MB.brassHi).frame(width: dot, height: dot)
                    .mbGlow(MB.glowHot, radius: hero ? 8 : 4)
                    .position(x: place(close), y: barHeight / 2)
                    .animation(MBMotion.resolved(.gauge), value: close)
            }
            .frame(height: barHeight)
            .onGeometryChange(for: CGFloat.self) { (g: GeometryProxy) -> CGFloat in g.size.width } action: { (w: CGFloat) in width = w }
            .onChange(of: close) { (old: Double, _: Double) in
                trail = old
                trailOpacity = 0.5
                withAnimation(MBMotion.resolved(.flashOut)) { trailOpacity = 0 }
            }
            if hero {
                HStack {
                    Text(lowText).mbText(.micro)
                    Spacer(minLength: MB.Space.s)
                    Text(highText).mbText(.micro)
                }
                if !rangeText.isEmpty {
                    Text("Next close can land " + rangeText).mbText(.caption)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }
}
