import SwiftUI
import GameCore
import Countries
import Events
import Simulation

struct SaleSummary: ScreenSummary {
    var companyID: Int
    var name: String
    var ownership: Double
    var yourPartWorth: Double
    var isListedPublic: Bool
    var isListedInMarketplace: Bool

    static func make(_ e: GameEngine, companyID: Int) -> SaleSummary? {
        guard CompanySale.canSell(e.state, companyID: companyID), let co = e.state.company(companyID) else { return nil }
        let value: Double = CompanySale.estimatedValue(e.state, companyID: companyID, data: e.data)
        return SaleSummary(companyID: companyID, name: co.name, ownership: co.ownership, yourPartWorth: value * co.ownership / 100,
                           isListedPublic: e.isListed(companyID: companyID), isListedInMarketplace: e.isListedInMarketplace(companyID: companyID))
    }
}

struct CompanySaleSection: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var company: Company
    @State private var marketplaceOpen = false
    @State private var publicOpen = false

    private var summary: SaleSummary? {
        let id: Int = company.id
        return (store.summary("sale.\(id)") { (e: GameEngine) -> SaleSummary? in SaleSummary.make(e, companyID: id) }) ?? nil
    }

    @ViewBuilder private var sellButtons: some View {
        Button("Sell company") { MBHaptics.play(.tick); marketplaceOpen = true }
            .buttonStyle(MBPrimaryButtonStyle(size: .regular))
            .accessibilityIdentifier("sell-open")
        Button("Go public") { MBHaptics.play(.tick); publicOpen = true }
            .buttonStyle(MBQuietButtonStyle())
            .accessibilityIdentifier("sell-open-public")
    }

    var body: some View {
        if let s = summary {
            let cur: Currency = engine.currency(for: company)
            VStack(alignment: .leading, spacing: MB.Space.l) {
                MBHeroFigure(label: "Your part is worth about", amount: s.yourPartWorth, currency: cur,
                             deltaCaption: "\(Figures.percentPoints(s.ownership, decimals: 0)) of \(s.name)")
                if s.isListedPublic {
                    PublicCompanyCard(engine: engine, company: company)
                } else if s.isListedInMarketplace {
                    Text("\(s.name) is for sale in Marketplace. Buyers bid there.").mbText(.caption, color: MB.inkSoft)
                    Button("Open Marketplace") { MBHaptics.play(.tick); store.openApp(.marketplace) }
                        .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                        .accessibilityIdentifier("sell-open-marketplace")
                } else {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: MB.Space.s) { sellButtons }
                        VStack(alignment: .leading, spacing: MB.Space.s) { sellButtons }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
            .mbSheet(isPresented: $marketplaceOpen, title: "Sell company", detent: .full) { TradeListingEditor(target: .business(company.id), listed: {}).environment(store) }
            .mbSheet(isPresented: $publicOpen, detent: .fit) { CompanySellSheet(companyID: company.id).environment(store) }
        }
    }
}
