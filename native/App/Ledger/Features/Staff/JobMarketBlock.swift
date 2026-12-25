import SwiftUI
import GameCore
import Countries
import Simulation

struct JobMarketBlock: View {
    var companyID: Int
    var role: String
    var roleName: String
    var wage: Double
    var currency: Currency
    @Environment(GameStore.self) private var store

    var body: some View {
        if let e = store.engine, let company = e.state.company(companyID), wage > 0 {
            let market: CityJobRole? = e.cityJobRole(companyID: companyID, role: role)
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                Text("Going wage for \(roleName.lowercased()) in \(e.cityName(company)), a month").mbText(.body, color: MB.inkSoft)
                Text(currency.amount(wage)).mbFace(42, 300, MB.ink, .figure).lineLimit(1).minimumScaleFactor(0.6)
                history(e.cityWageHistory(companyID: companyID, role: role, wage: wage))
                if let market, market.percent > 0 {
                    Text("Up " + Figures.percentPoints(Double(market.percent), decimals: 0) + ": more places want this role than there are people for it.")
                        .mbText(.body, color: MB.caution)
                }
                if let count = market?.count {
                    Text("Why it is up").mbText(.cardTitle).accessibilityAddTraits(.isHeader)
                    HStack(alignment: .top, spacing: MB.Space.l) {
                        figure("\(count.wanted)", "wanted in the city")
                        figure("\(count.supply)", "people for the job")
                        figure(Self.signedPercent(market?.pricesPercent ?? 0), "prices and demand")
                    }
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("hire-going-wage")
        }
    }

    static func signedPercent(_ points: Int) -> String {
        (points < 0 ? "-" : "+") + Figures.percentPoints(Double(abs(points)), decimals: 0)
    }

    @ViewBuilder private func history(_ points: [CityWagePoint]) -> some View {
        if points.count > 1, let first = points.first, let last = points.last, abs(last.wage - first.wage) >= 1 {
            let weeks: Int = max(1, last.week - first.week)
            Text("\(last.wage > first.wage ? "Up" : "Down") \(currency.amount(abs(last.wage - first.wage))) in \(weeks) \(weeks == 1 ? "week" : "weeks").")
                .mbText(.bodyStrong, color: MB.caution)
            GeometryReader { (g: GeometryProxy) in
                let low: Double = points.map(\.wage).min() ?? 0
                let high: Double = points.map(\.wage).max() ?? 1
                let span: Int = max(1, last.week - first.week)
                let spots: [CGPoint] = points.map { (p: CityWagePoint) -> CGPoint in
                    CGPoint(x: g.size.width * CGFloat(p.week - first.week) / CGFloat(span),
                            y: (g.size.height - 8) * CGFloat(1 - (p.wage - low) / max(high - low, 1)) + 4)
                }
                ZStack(alignment: .topLeading) {
                    Path { (path: inout Path) in
                        path.move(to: CGPoint(x: 0, y: g.size.height))
                        for spot in spots { path.addLine(to: spot) }
                        path.addLine(to: CGPoint(x: g.size.width, y: g.size.height))
                        path.closeSubpath()
                    }
                    .fill(MBInk(MB.caution)).opacity(0.18)
                    Path { (path: inout Path) in
                        path.addLines(spots)
                    }
                    .stroke(MBInk(MB.caution), lineWidth: 2)
                    if let end = spots.last { Circle().fill(MBInk(MB.caution)).frame(width: 8, height: 8).position(end) }
                }
            }
            .frame(height: 56)
            .accessibilityHidden(true)
        }
    }

    private func figure(_ value: String, _ words: String) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(value).mbText(.cardFigure)
            Text(words).mbText(.caption, color: MB.inkSoft)
        }
    }
}
