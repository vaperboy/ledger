import SwiftUI

struct CityServicesPage: View {
    var companyID: Int?
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online: OnlineSession?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        MBScroll(lazy: false) {
            MBEmptyState.nothingYet(title: CityServicesModel.shared.unavailable ? "Not available yet" : "Nothing here yet", actionTitle: "Back") { dismiss() }
                .frame(maxWidth: .infinity, minHeight: 360)
                .accessibilityIdentifier("services-empty")
        }
        .mbScreen(title: "Services")
        .task { if let online { await CityServicesModel.shared.refresh(online, store: store) } }
    }
}
