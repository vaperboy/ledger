import SwiftUI
import GameCore
import Businesses
import Countries
import Simulation

struct RegularsPage: View {
    var companyID: Int
    @Environment(GameStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        if let co = store.engine?.state.company(companyID) {
            MBScroll {
                VStack(alignment: .leading, spacing: MB.Space.gutter) {
                    CustomersRegulars(company: co, jump: { (s: CompanySection) in store.openCompany(companyID, section: s) })
                    CustomersNearby(company: co)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .mbScreen(title: "Regulars", subtitle: co.name)
        } else {
            MBEmptyState(drawing: .emptyCompanyGone, title: "This company no longer exists.", actionTitle: "Back", action: { dismiss() })
                .mbScreen(title: "Regulars")
        }
    }
}

struct WhoBuysPage: View {
    var companyID: Int
    @Environment(GameStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        if let e = store.engine, let co = e.state.company(companyID) {
            let s: CustomersSummary = store.summary("customers.\(co.id)") { CustomersSummary.make($0, company: co) }
                ?? CustomersSummary.make(e, company: co)
            MBScroll {
                VStack(alignment: .leading, spacing: MB.Space.gutter) {
                    Text(s.headline).mbText(.pageTitle)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("customers-headline")
                    if let mix = s.mix { WhoBuysCard(mix: mix, salesADay: s.salesADay) }
                    CompanyPerformance(figures: s.performance)
                    if let mix = s.mix { CustomerSalesCard(mix: mix, currency: e.currency(for: co)) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .mbScreen(title: "Who buys", subtitle: co.name)
        } else {
            MBEmptyState(drawing: .emptyCompanyGone, title: "This company no longer exists.", actionTitle: "Back", action: { dismiss() })
                .mbScreen(title: "Who buys")
        }
    }
}
