import SwiftUI
import GameCore
import Countries
import Businesses
import Events
import Simulation

struct PublicCompanyCard: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var company: Company
    @State private var policyOpen = false

    var body: some View {
        let cur: Currency = engine.currency(for: company)
        let row: ExchangeRow? = engine.exchangeMarket.first { (r: ExchangeRow) -> Bool in r.id == PublicExchange.id(of: company.id) }
        let chosen: String = engine.dividendPolicy(companyID: company.id)
        let outside: Double = Shareholders.outside(company)
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            Text("On the stock exchange \u{00B7} \(company.name)").mbText(.caption, color: MB.inkFaint)
            if let row {
                MBFigureGrid(items: [
                    MBFigureItem(label: "Share price", value: cur.amount(row.close), note: change(row.change), tint: MB.change(row.change)),
                    MBFigureItem(label: "You own", value: "\(Figures.percentPoints(company.ownership, decimals: 0))", note: company.ownership > PublicRules.controlAbove ? "you keep control" : "control is shared"),
                    MBFigureItem(label: "Public owns", value: "\(Figures.percentPoints(outside, decimals: 0))", note: "anyone can buy"),
                ])
                Text(row.note).mbText(.caption, color: MB.inkSoft)
            }
            Text("Every quarter the company publishes its results. A good quarter lifts the price, a bad one pushes it down.").mbText(.caption, color: MB.inkFaint)
                .fixedSize(horizontal: false, vertical: true)
            Button { policyOpen = true } label: {
                MBRow(title: "Dividend", chevron: true) {
                    Text(Shareholders.policyNames[chosen] ?? chosen).mbText(.rowFigure, color: MB.ink)
                }
                .padding(.horizontal, MB.Space.m)
                .mbCard()
            }
            .buttonStyle(MBPressStyle())
            .accessibilityHint("Opens a small sheet to change it")
            MBInfoLine("Dividends are decided once a quarter, after the results.", title: "Dividends",
                     full: "The board decides on the dividend once a quarter, right after the results, and pays every shareholder by the share they own. You cannot take money out at other times.")
            MBInfoLine("While public, big moves need a vote of all shareholders.", title: "Public company limits",
                     full: "While the shares are public, closing the company, selling its equipment or property, and taking a very large loan need a vote of all shareholders, so they are not possible.")
        }
        .mbSheet(isPresented: $policyOpen, detent: .fit) { DividendPolicySheet(companyID: company.id).environment(store) }
    }

    private func change(_ c: Double) -> String {
        let pct: Double = (c * 1000).rounded() / 10
        return (pct >= 0 ? "+" : "\u{2212}") + NumberStyle.home.number(abs(pct), decimals: 1) + "% today"
    }
}
