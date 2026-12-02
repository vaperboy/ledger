import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

struct CompetitionApp: View {
    @Environment(GameStore.self) var store

    var body: some View {
        Group {
            if store.engine != nil { CompetitionReviews() } else { Color.clear }
        }
        .mbScreen(title: "Rankings", subtitle: "What customers say about your companies", accent: PhoneApp.rankings.mbAccent, showsBack: true,
                  pinned: { PhoneTabBar() }, trailing: { EmptyView() })
        .accessibilityIdentifier("competition-app")
    }

    static func reviewCompanies(_ e: GameEngine) -> [Company] {
        e.state.companies.filter { (co: Company) -> Bool in
            guard co.status == .open, let family = e.tradeInfo(companyID: co.id)?.family else { return false }
            return !["fin", "energy", "club"].contains(family)
        }
    }

    static func excludedCount(_ e: GameEngine) -> Int {
        e.state.companies.filter { (co: Company) -> Bool in
            guard co.status == .open, let family = e.tradeInfo(companyID: co.id)?.family else { return false }
            return ["fin", "energy", "club"].contains(family)
        }.count
    }

    static func lineKey(_ e: GameEngine, _ co: Company, _ l: ReviewLine) -> String {
        "v\(co.id).\(e.state.week - l.weeksAgo).\(l.stars).\(l.who)"
    }
}
