import SwiftUI
import GameCore

struct CompanySettingsScreen: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(GameStore.self) var store
    var companyID: Int
    @State private var page: CompanySettingsPage?
    @State private var candidates: [Int] = []

    var body: some View {
        if let e = store.engine, let co = e.state.company(companyID) {
            MBScroll { CompanySettings(engine: e, company: co, open: { (p: CompanySettingsPage) in page = p }) }
                .mbScreen(title: "Settings", subtitle: co.name)
                .modifier(CompanyColours(companyID: companyID))
                .navigationDestination(item: $page) { (p: CompanySettingsPage) in destination(p).environment(store) }
        } else {
            MBEmptyState(drawing: .emptyCompanyGone, title: "This company no longer exists.", actionTitle: "Back", action: { dismiss() })
                .frame(maxWidth: .infinity, minHeight: 360)
                .padding(.top, MB.Space.xxl)
                .accessibilityIdentifier("empty-companyGone")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .mbScreen(title: "Settings")
        }
    }

    @ViewBuilder private func destination(_ p: CompanySettingsPage) -> some View {
        switch p {
        case .documents: CompanyDocumentsPage(companyID: companyID)
        case .owners: CompanyOwnersPage(companyID: companyID)
        case .manager: ManagerPage(companyID: companyID, candidates: $candidates)
        case .closing: CompanyClosingPage(companyID: companyID)
        case .sale: CompanySalePage(companyID: companyID)
        case .closeForGood: CompanyCloseForGoodPage(companyID: companyID)
        }
    }
}
