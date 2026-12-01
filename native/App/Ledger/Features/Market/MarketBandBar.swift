import SwiftUI
import Countries

struct MarketBandBar: View, Equatable {
    enum Style { case row, hero }

    var low: Double
    var high: Double
    var dayLow: Double
    var dayHigh: Double
    var close: Double
    var style: Style
    var currency: Currency? = nil

    @State private var width: CGFloat = 0
    @State private var trail: Double? = nil
    @State private var trailOpacity: Double = 0

    static func == (a: MarketBandBar, b: MarketBandBar) -> Bool {
        a.low == b.low && a.high == b.high && a.dayLow == b.dayLow && a.dayHigh == b.dayHigh && a.close == b.close && a.style == b.style
    }

    private var hero: Bool { style == .hero }
    private var track: CGFloat { hero ? 8 : 4 }
    private var dot: CGFloat { hero ? 16 : 9 }

    private func place(_ v: Double) -> CGFloat {
        guard high > low else { return 0.5 }
        return CGFloat(min(1, max(0, (v - low) / (high - low))))
    }

    private func x(_ v: Double) -> CGFloat { min(max(0, place(v) * width - dot / 2), max(0, width - dot)) }

    private func text(_ v: Double) -> String {
        guard let currency else { return String(format: "%.2f", v) }
        return MBMoneyFormat.price(v, currency)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            bar
            if hero {
                HStack {
                    Text(text(low)).mbText(.micro, color: MB.inkSoft)
                    Spacer(minLength: MB.Space.s)
                    Text(text(high)).mbText(.micro, color: MB.inkSoft)
                }
                Text("Next close can land " + text(dayLow) + " to " + text(dayHigh)).mbText(.caption, color: MB.inkSoft)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Price band " + text(low) + " to " + text(high) + ", close " + text(close))
    }

    private var bar: some View {
        let a: CGFloat = place(dayLow)
        let b: CGFloat = max(a + 0.02, place(dayHigh))
        return ZStack(alignment: .leading) {
            Capsule().fill(MB.well).frame(height: track)
            Capsule().fill(MB.brassHi.opacity(0.30)).frame(width: max(track, (b - a) * width), height: track).offset(x: a * width)
            if let trail {
                Circle().fill(MB.brassHi).frame(width: dot, height: dot).offset(x: x(trail)).opacity(trailOpacity)
            }
            Circle().fill(MB.brassHi).frame(width: dot, height: dot).shadow(color: MB.glowHot, radius: 4).offset(x: x(close))
                .animation(MBMotion.gauge, value: close)
        }
        .frame(height: hero ? 24 : 12)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .onChange(of: close) { old, _ in
            trail = old
            trailOpacity = 0.5
            withAnimation(MBMotion.flashOut) { trailOpacity = 0 }
        }
    }
}
