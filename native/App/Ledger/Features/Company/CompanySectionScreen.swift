import SwiftUI
import GameCore
import Countries
import Finance
import Businesses
import Simulation

struct CompanySectionScreen: View {
    @Environment(GameStore.self) var store
    @Environment(\.dismiss) private var dismiss
    var companyID: Int
    var section: CompanySection

    var body: some View {
        if section == .marketing {
            MarketingPage(companyID: companyID)
        } else if let e = store.engine, let co = e.state.company(companyID) {
            MBScroll {
                content(co, e)
            }
            .mbScreen(title: title(co), subtitle: co.name)
            .modifier(CompanyColours(companyID: companyID))
            .environment(\.mbFeedbackBelow, section == .suppliers)
        } else {
            MBEmptyState(drawing: .emptyCompanyGone, title: "This company no longer exists.", actionTitle: "Back", action: { dismiss() })
                .frame(maxWidth: .infinity, minHeight: 360)
                .padding(.top, MB.Space.xxl)
                .accessibilityIdentifier("empty-companyGone")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .mbScreen(title: section.rawValue)
        }
    }

    private func title(_ co: Company) -> String { Self.title(section, tradeID: co.type) }

    static func title(_ section: CompanySection, tradeID: String) -> String {
        switch section {
        case .energy: return tradeID == "power" ? "Plant" : "Fields"
        case .salmon: return "Pens"
        case .club: return "The club"
        case .suppliers: return "Suppliers"
        default: return section.rawValue
        }
    }

    @ViewBuilder private func content(_ co: Company, _ e: GameEngine) -> some View {
        switch section {
        case .setup:
            CompanySetupScreen(engine: e, company: co)
        case .energy: CompanyEnergy(engine: e, company: co)
        case .salmon: CompanySalmon(engine: e, company: co)
        case .club: CompanyClub(engine: e, company: co)
        case .growth: EntityExpansionView(companyID: co.id)
        case .suppliers: CompanySuppliers(engine: e, company: co)
        case .software: CompanySoftwareSection(engine: e, company: co)
        default:
            MBEmptyState.nothingFound(title: "Nothing here", actionTitle: "Back") { dismiss() }
        }
    }
}

struct CompanyProjectsPage: View {
    var engine: GameEngine
    var company: Company

    var body: some View {
        CompanyProjects(engine: engine, company: company)
    }
}
