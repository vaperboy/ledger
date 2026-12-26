import SwiftUI
import GameCore
import Finance
import Countries
import Businesses
import Simulation

struct OpenPostSummary: ScreenSummary {
    var route: VacancyRoute?
}

struct OpenPostRow: View {
    @Environment(GameStore.self) var store
    @Environment(\.mbPalette) private var palette
    var engine: GameEngine
    var vacancy: TeamOverview.Vacancy
    var first: Bool
    var body: some View {
        let v: TeamOverview.Vacancy = vacancy
        let s: OpenPostSummary? = store.summary("vacancy.\(vacancy.id)") { (e: GameEngine) -> OpenPostSummary in
            OpenPostSummary(route: e.vacancyRoute(v))
        }
        VStack(alignment: .leading, spacing: MB.Space.s) {
            header
            if let company = s?.route?.companyID {
                NavigationLink { ManagerPage(companyID: company).environment(store) } label: { Text("Hire a manager") }
                    .buttonStyle(MBSecondaryButtonStyle(size: .small))
                    .accessibilityIdentifier("open-post-hire")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(MB.Space.l)
        .background(alignment: .topLeading) {
            if vacancy.needed {
                RadialGradient(colors: [palette.onPage(MB.loss).opacity(0.085), .clear], center: .topLeading, startRadius: 0, endRadius: 130)
                    .frame(width: 220, height: 130)
                    .allowsHitTesting(false)
            }
        }
        .mbCard(lift: .flat)
    }

    private var header: some View {
        HStack(alignment: .center, spacing: MB.Space.s) {
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(vacancy.title).mbText(.name)
                Text(vacancy.detail).mbText(.caption).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: MB.Space.s)
            MBStatusPill(text: vacancy.needed ? "Needed now" : "Open", state: vacancy.needed ? .bad : .closed)
        }
    }
}
