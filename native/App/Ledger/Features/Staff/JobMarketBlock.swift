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
                if let market, market.percent > 0 {
                    Text("Up " + Figures.percentPoints(Double(market.percent), decimals: 0) + ": more places want this role than there are people for it.")
                        .mbText(.body, color: MB.caution)
                }
                if let count = market?.count {
                    Text("Why it is up").mbText(.cardTitle).accessibilityAddTraits(.isHeader)
                    HStack(alignment: .top, spacing: MB.Space.l) {
                        figure("\(count.wanted)", "wanted in the city")
                        figure("\(count.supply)", "people for the job")
                        figure("+" + Figures.percentPoints(Double(market?.percent ?? 0), decimals: 0), "on the wage")
                    }
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("hire-going-wage")
        }
    }

    private func figure(_ value: String, _ words: String) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(value).mbText(.cardFigure)
            Text(words).mbText(.caption, color: MB.inkSoft)
        }
    }
}
