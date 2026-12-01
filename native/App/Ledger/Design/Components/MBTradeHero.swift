import SwiftUI
import GameCore
import Simulation

struct MBTradeHeroSummary: Equatable {
    var routeKey: String
    var name: String
    var kindLine: String
    var crest: MBArtKey
    var worth: Double
    var currencyCode: String
    var statusText: String
    var status: MBStatusPill.State

    @MainActor static func make(_ e: GameEngine, companyID: Int) -> MBTradeHeroSummary? {
        guard let co = e.state.company(companyID) else { return nil }
        let open: Bool = co.status == .open
        return MBTradeHeroSummary(routeKey: NavRoute.company(companyID).key, name: co.name, kindLine: e.tradeName(co) + " \u{00B7} " + e.cityName(co),
                                  crest: EmpireArt.company(companyID, in: e), worth: Valuation.companyValue(co, state: e.state, trades: e.data.catalog),
                                  currencyCode: e.currency(for: co).country.currencyCode, statusText: open ? "Open" : "Closed", status: open ? .ok : .closed)
    }
}

struct MBTradeHero: View, Equatable {
    var summary: MBTradeHeroSummary
    var currency: Currency

    var body: some View {
        HStack(spacing: MB.Space.m) {
            MBCrestWell(art: summary.crest, size: .s78, label: summary.name)
            VStack(alignment: .leading, spacing: 2) {
                Text(summary.name).mbText(.screenTitle, color: MB.inkBright).lineLimit(1)
                Text(summary.kindLine).mbText(.caption, color: MB.inkSoft).lineLimit(1)
                MBMoney(amount: summary.worth, currency: currency, role: .heroFigure)
                Text("What you could sell it for").mbText(.caption, color: MB.inkSoft)
            }
            Spacer(minLength: MB.Space.s)
            MBStatusPill(text: summary.statusText, state: summary.status)
        }
        .padding(MB.Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .accessibilityElement(children: .combine)
    }
}
