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
                .modifier(CompanyColours(companyID: companyID))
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

struct CompanyColours: ViewModifier {
    @Environment(GameStore.self) private var store
    let companyID: Int

    static func look(_ e: GameEngine, _ companyID: Int) -> MBAppLook? {
        guard let co = e.state.company(companyID) else { return nil }
        return CompanyPalette.of(hue: e.companyStyle(companyID: companyID).theme, tradeID: co.type).appLook
    }

    func body(content: Content) -> some View {
        content.mbPhoneStyle(store.engine.flatMap { (e: GameEngine) -> MBAppLook? in Self.look(e, companyID) })
    }
}
