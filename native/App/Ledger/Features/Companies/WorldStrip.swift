import SwiftUI
import Businesses

struct WorldStrip: View {
    enum Style { case compact, full }

    let scene: WorldScene
    let style: Style
    @Environment(\.mbAmbient) private var ambient
    @Environment(\.ledgerReduceMotion) private var reduceMotion

    private var hour: Int { ambient.phase.clockHour }
    private var dark: Bool { scene.isDark(at: hour) }
    private var peak: Int { max(1, scene.arrivals.max() ?? 1) }
    private var barHeight: CGFloat { style == .compact ? 16 : 44 }

    var body: some View {
        switch style {
        case .compact: compact
        case .full: full
        }
    }

    private var compact: some View {
        HStack(alignment: .bottom, spacing: MB.Space.snug) {
            MBIconView(WeatherText.icon(scene.weather), size: MB.Icon.s, color: MB.ink)
            bars
            if scene.deliveryHour != nil { truck }
        }
        .padding(.horizontal, MB.Space.s)
        .padding(.vertical, MB.Space.xs)
        .background(LinearGradient(colors: [.clear, MB.scrimNight.opacity(dark ? 0.9 : 0.6)], startPoint: .top, endPoint: .bottom))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }

    private var full: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(spacing: MB.Space.s) {
                MBIconView(WeatherText.icon(scene.weather), size: MB.Icon.m, color: MB.ink)
                Text(WeatherText.word(scene.weather) + ", " + WeatherText.deg(scene.temperature)).mbText(.name, color: MB.ink)
                Spacer(minLength: 0)
                Text(scene.closed ? "Closed today" : hourText(hour)).mbText(.caption, color: MB.inkSoft)
            }
            bars
            axis
            HStack(spacing: MB.Space.m) {
                Text(arrivedText).mbText(.caption, color: MB.inkSoft)
                Spacer(minLength: 0)
                if scene.deliveryHour != nil {
                    HStack(spacing: MB.Space.xs) {
                        truck
                        Text(deliveryText).mbText(.caption, color: MB.inkSoft)
                    }
                }
                if scene.staffTotal > 0 {
                    HStack(spacing: MB.Space.xs) {
                        MBIconView(.team, size: MB.Icon.s, color: MB.inkSoft)
                        Text("\(scene.staffByHour[hour]) of \(scene.staffTotal) on shift").mbText(.caption, color: MB.inkSoft)
                    }
                }
            }
        }
        .padding(MB.Space.m)
        .background(sky)
        .mbCard()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        .accessibilityIdentifier("company-world")
    }

    private var sky: some View {
        LinearGradient(colors: [ambient.phase.topGlow, .clear], startPoint: .top, endPoint: .bottom)
            .allowsHitTesting(false)
            .animation(reduceMotion ? nil : MBMotion.timed(.easeInOut, 2).speed(MBMotion.speed), value: ambient.phase)
    }

    private var bars: some View {
        HStack(alignment: .bottom, spacing: MB.Space.xxs) {
            ForEach(0..<24, id: \.self) { (h: Int) in
                bar(h)
            }
        }
        .frame(height: barHeight)
        .frame(maxWidth: .infinity)
        .animation(reduceMotion ? nil : MBMotion.gauge, value: hour)
    }

    @ViewBuilder private func bar(_ h: Int) -> some View {
        let open = h >= scene.openFrom && h < scene.openTo && !scene.closed
        let passed = h <= hour
        let fraction = CGFloat(scene.arrivals[h]) / CGFloat(peak)
        let filled = Capsule()
            .fill(passed ? MB.brass : MB.inkFaint.opacity(0.5))
            .frame(height: open ? max(2, barHeight * fraction) : 2)
            .opacity(open ? 1 : 0.35)
        if h == hour {
            filled.mbBreathe(opacity: 0.7...1, enabled: open)
        } else {
            filled
        }
    }

    private var axis: some View {
        HStack {
            ForEach([0, 6, 12, 18], id: \.self) { (h: Int) in
                Text(String(format: "%02d", h)).mbText(.micro, color: MB.inkFaint)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .accessibilityHidden(true)
    }

    private var truck: some View {
        let arrived = (scene.deliveryHour ?? 24) <= hour
        return MBIconView(.truck, size: MB.Icon.s, color: arrived ? MB.gain : MB.inkFaint)
    }

    private var arrivedText: String {
        if scene.closed { return "Closed today" }
        let n = scene.arrived(by: hour)
        return n == 1 ? "1 customer so far" : "\(n) customers so far"
    }

    private var deliveryText: String {
        guard let d = scene.deliveryHour else { return "" }
        return d <= hour ? "Delivered \(hourText(d))" : "Delivery \(hourText(d))"
    }

    private var spoken: String {
        var parts: [String] = [WeatherText.word(scene.weather) + ", " + WeatherText.deg(scene.temperature), arrivedText]
        if scene.deliveryHour != nil { parts.append(deliveryText) }
        if scene.staffTotal > 0 { parts.append("\(scene.staffByHour[hour]) of \(scene.staffTotal) on shift") }
        return parts.joined(separator: ", ")
    }

    private func hourText(_ h: Int) -> String { String(format: "%02d:00", h) }
}
