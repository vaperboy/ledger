import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

struct OpsPageDestination: View {
    @Environment(GameStore.self) var store
    @Environment(\.dismiss) private var dismiss
    var part: OpsPart
    var companyID: Int

    var body: some View {
        if let e = store.engine, let co = e.state.company(companyID) {
            page(e, co)
                .onAppear { if part == .equipment { store.tutorialSaw(.equipment) } }
        } else {
            MBEmptyState(drawing: .emptyCompanyGone, title: "This company no longer exists.", actionTitle: "Back", action: { dismiss() })
                .frame(maxWidth: .infinity, minHeight: 360)
                .padding(.top, MB.Space.xxl)
                .accessibilityIdentifier("empty-companyGone")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .mbScreen(title: "Company")
        }
    }

    @ViewBuilder private func page(_ e: GameEngine, _ co: Company) -> some View {
        switch part {
        case .premises: premisesPage(e, co)
        case .equipment: CompanyEquipmentScreen(companyID: co.id)
        case .insurance: CompanyCoverageScreen(companyID: co.id)
        case .supply: MBScroll(lazy: false) { CompanySupply(engine: e, company: co) }.mbScreen(title: "Suppliers", subtitle: co.name)
        case .licences: MBScroll(lazy: false) { CompanyLicences(engine: e, company: co) }.mbScreen(title: "Licences", subtitle: co.name)
        }
    }

    @ViewBuilder private func premisesPage(_ e: GameEngine, _ co: Company) -> some View {
        if e.tradeInfo(companyID: co.id)?.family == "rent" {
            CompanyProperties(engine: e, company: co).mbScreen(title: "Properties", subtitle: co.name)
        } else {
            MBEmptyState.nothingYet(title: "Premises are in AirStay", actionTitle: "Find a place in AirStay", action: { store.openAirStay(companyID: co.id) })
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .mbScreen(title: "Premises", subtitle: co.name)
        }
    }
}
