import SwiftUI
import GameCore

struct CompanySettingsScreen: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(GameStore.self) var store
    var companyID: Int

    var body: some View {
        if let e = store.engine, let co = e.state.company(companyID) {
            MBScroll { CompanySettings(engine: e, company: co) }
                .mbScreen(title: "Company settings", subtitle: co.name)
        } else {
            MBEmptyState(drawing: .emptyCompanyGone, title: "This company no longer exists.", actionTitle: "Back", action: { dismiss() })
                .frame(maxWidth: .infinity, minHeight: 360)
                .padding(.top, MB.Space.xxl)
                .accessibilityIdentifier("empty-companyGone")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .mbScreen(title: "Company settings")
        }
    }
}
