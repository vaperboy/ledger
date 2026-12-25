import SwiftUI
import Businesses

struct BreakRiskLine: View {
    struct Line: Identifiable, Equatable {
        var id: String
        var weekly: Double
    }

    static let weeks = 26

    var lines: [Line]
    var chosen: String
    var week: Int

    static func points(_ weekly: Double) -> [Double] {
        (0...weeks).map { (n: Int) -> Double in EquipmentMarket.breakChance(weekly, over: n) }
    }

    @Environment(\.mbPalette) private var palette
    @Environment(\.mbAccent) private var accent

    private var strong: Color { palette.ink(MB.brass, accent) }

    var body: some View {
        let top: Double = max(lines.map { (l: Line) -> Double in Self.points(l.weekly).last ?? 0 }.max() ?? 0, 0.05)
        let bold: Color = strong
        return Canvas { (ctx: inout GraphicsContext, size: CGSize) in
            let inset: CGFloat = 7
            let width: CGFloat = size.width - inset * 2
            let height: CGFloat = size.height - inset * 2
            let spot: (Int, Double) -> CGPoint = { (n: Int, v: Double) -> CGPoint in
                CGPoint(x: inset + width * CGFloat(n) / CGFloat(Self.weeks), y: inset + height * (1 - CGFloat(min(max(v / top, 0), 1))))
            }
            var floor = Path()
            floor.move(to: CGPoint(x: inset, y: size.height - inset))
            floor.addLine(to: CGPoint(x: size.width - inset, y: size.height - inset))
            ctx.stroke(floor, with: .color(MB.hair), lineWidth: 1)
            for line in lines.sorted(by: { (a: Line, b: Line) -> Bool in a.id != chosen && b.id == chosen }) {
                let on: Bool = line.id == chosen
                let values: [Double] = Self.points(line.weekly)
                var path = Path()
                for (n, v) in values.enumerated() {
                    if n == 0 { path.move(to: spot(n, v)) } else { path.addLine(to: spot(n, v)) }
                }
                ctx.stroke(path, with: .color(on ? bold : MB.inkFaint), style: StrokeStyle(lineWidth: on ? 3 : 1.5, lineCap: .round, lineJoin: .round))
                if on {
                    let n: Int = min(max(week, 0), Self.weeks)
                    let p: CGPoint = spot(n, values[n])
                    ctx.fill(Path(ellipseIn: CGRect(x: p.x - 6, y: p.y - 6, width: 12, height: 12)), with: .color(bold))
                }
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 120)
        .accessibilityHidden(true)
    }
}
