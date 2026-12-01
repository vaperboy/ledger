import SwiftUI
import GameCore
import Countries
import Businesses

struct PriceCurve: Equatable, Sendable {
    var prices: [Double]
    var units: [Double]
    var unitCost: Double
    var market: Double
    var lo: Double
    var hi: Double

    func units(at price: Double) -> Double {
        guard prices.count > 1, let first = prices.first, let last = prices.last else { return units.first ?? 0 }
        if price <= first { return units[0] }
        if price >= last { return units[units.count - 1] }
        let span: Double = (last - first) / Double(prices.count - 1)
        let f: Double = (price - first) / max(span, 1e-12)
        let i: Int = min(Int(f), prices.count - 2)
        let t: Double = f - Double(i)
        return units[i] + (units[i + 1] - units[i]) * t
    }
}

/// Forecast units against price with cost and market ticks and a cursor at the current price.
struct PriceDemandCurve: View {
    var curve: PriceCurve
    var price: Double

    var body: some View {
        Canvas { (ctx: inout GraphicsContext, size: CGSize) in
            let span: Double = max(curve.hi - curve.lo, 1e-9)
            let top: Double = max(curve.units.max() ?? 1, 1e-9)
            let pad: CGFloat = 14
            let h: CGFloat = size.height - pad
            let x: (Double) -> CGFloat = { (v: Double) -> CGFloat in CGFloat(min(max((v - curve.lo) / span, 0), 1)) * size.width }
            let y: (Double) -> CGFloat = { (u: Double) -> CGFloat in pad + h * (1 - CGFloat(min(max(u / top, 0), 1))) }
            var line = Path()
            for (i, p) in curve.prices.enumerated() {
                let pt = CGPoint(x: x(p), y: y(curve.units[i]))
                if i == 0 { line.move(to: pt) } else { line.addLine(to: pt) }
            }
            var area = line
            area.addLine(to: CGPoint(x: x(curve.prices.last ?? curve.hi), y: size.height))
            area.addLine(to: CGPoint(x: x(curve.prices.first ?? curve.lo), y: size.height))
            area.closeSubpath()
            ctx.fill(area, with: .linearGradient(Gradient(colors: [MB.brassHi.opacity(0.2), .clear]),
                                                 startPoint: CGPoint(x: 0, y: pad), endPoint: CGPoint(x: 0, y: size.height)))
            let stroke = StrokeStyle(lineWidth: MB.Stroke.spark, lineCap: .round, lineJoin: .round)
            ctx.stroke(line, with: .color(MB.brassLine), style: stroke)
            let costX: CGFloat = x(curve.unitCost)
            if costX > 0 {
                var below = ctx
                below.clip(to: Path(CGRect(x: 0, y: 0, width: costX, height: size.height)))
                below.stroke(line, with: .color(MB.loss.opacity(0.7)), style: stroke)
            }
            for (v, name) in [(curve.unitCost, "Cost"), (curve.market, "Market")] {
                let tx: CGFloat = x(v)
                var tick = Path()
                tick.move(to: CGPoint(x: tx, y: pad))
                tick.addLine(to: CGPoint(x: tx, y: size.height))
                ctx.stroke(tick, with: .color(MB.inkFaint), lineWidth: MB.Stroke.hair)
                let label = ctx.resolve(Text(name).font(.system(size: MBTextRole.micro.size)).foregroundColor(MB.inkFaint))
                ctx.draw(label, at: CGPoint(x: min(max(tx, 22), size.width - 22), y: 6), anchor: .center)
            }
            let cx: CGFloat = x(price)
            var cursor = Path()
            cursor.move(to: CGPoint(x: cx, y: pad))
            cursor.addLine(to: CGPoint(x: cx, y: size.height))
            ctx.stroke(cursor, with: .color(MB.brassHi.opacity(0.5)), lineWidth: 1.5)
            let ring = CGRect(x: cx - 4.5, y: y(curve.units(at: price)) - 4.5, width: 9, height: 9)
            ctx.stroke(Path(ellipseIn: ring), with: .color(MB.brassSpark), lineWidth: MB.Stroke.spark)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 96)
        .accessibilityHidden(true)
    }
}

enum ItemPriceWords {
    /// Units a week as the player reads them: whole numbers when many, one decimal when few, never a bare 0 for a small sale.
    static func units(_ u: Double) -> String {
        if u <= 0 { return "0" }
        if u < 0.1 { return "< 0.1" }
        if u >= 10 { return String(format: "%.0f", u) }
        let t: String = String(format: "%.1f", u)
        return t.hasSuffix(".0") ? String(t.dropLast(2)) : t
    }

    /// A step for the plus and minus buttons: about two percent of the market price, rounded to 1, 2 or 5 of a round unit.
    static func step(market: Double, cur: Currency) -> Double {
        let cent: Double = 0.01 * cur.rate
        let shown: Double = max(market * 0.02, cent) / cur.rate
        let mag: Double = pow(10, floor(log10(shown)))
        let lead: Double = shown / mag
        let nice: Double = lead < 1.5 ? 1 : (lead < 3.5 ? 2 : (lead < 7.5 ? 5 : 10))
        return max(cent, nice * mag * cur.rate)
    }
}
