import SwiftUI
import GameCore
import Finance
import Countries
import Businesses
import Simulation

struct OpenPostSummary: ScreenSummary {
    var route: VacancyRoute?
    var hirerLine: String
}

struct OpenPostRow: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var vacancy: TeamOverview.Vacancy
    var first: Bool
    @State private var candidates: [Int] = []
    @State private var pending: PendingAction?

    var body: some View {
        let cur: Currency = engine.homeCurrency
        let v: TeamOverview.Vacancy = vacancy
        let s: OpenPostSummary? = store.summary("vacancy.\(vacancy.id)") { (e: GameEngine) -> OpenPostSummary in
            OpenPostSummary(route: e.vacancyRoute(v), hirerLine: e.vacancyHirerLine(v))
        }
        VStack(alignment: .leading, spacing: MB.Space.s) {
            header
            if let line = s?.hirerLine, !line.isEmpty {
                Text(line.tidyText).mbText(.caption).fixedSize(horizontal: false, vertical: true)
            }
            if let route = s?.route {
                actions(route, cur)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(MB.Space.l)
        .background(alignment: .topLeading) {
            if vacancy.needed {
                RadialGradient(colors: [MB.loss.opacity(0.085), .clear], center: .topLeading, startRadius: 0, endRadius: 130)
                    .frame(width: 220, height: 130)
                    .allowsHitTesting(false)
            }
        }
        .mbCard(lift: .flat)
        .mbConfirm($pending)
    }

    private var header: some View {
        HStack(alignment: .center, spacing: MB.Space.s) {
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(vacancy.title.tidyText).mbText(.name).lineLimit(1)
                Text(vacancy.detail.tidyText).mbText(.caption).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: MB.Space.s)
            MBStatusPill(text: vacancy.needed ? "Needed now" : "Open", state: vacancy.needed ? .bad : .closed)
        }
    }

    @ViewBuilder private func actions(_ route: VacancyRoute, _ cur: Currency) -> some View {
        let fee: String = cur.tidyShort(route.searchFee)
        let people: [Person] = candidates.compactMap { (id: Int) -> Person? in engine.state.people[id] }.filter { (p: Person) -> Bool in p.employerID == 0 }
        if candidates.isEmpty {
            Button((vacancy.hirerName == nil ? "Find candidates" : "Search yourself") + " \u{00B7} \(fee)") { askToSearch(route, cur) }
                .buttonStyle(MBSecondaryButtonStyle(size: .small))
        } else {
            CandidateHireList(people: people, emptyText: "Everyone on the list has taken another job. Search again.") { (p: Person) in
                let request = HireRequest(post: route.post, companyID: route.companyID, chainID: route.chainID, city: route.city, personID: p.id, roleTitle: route.roleTitle,
                                          joinsInPlace: false, onHired: { candidates = [] })
                CandidateHireRow(person: p, currency: cur, subtitle: CandidateClaims.line(engine, p),
                                 market: engine.goingRate(for: route.post, companyID: route.companyID), request: request)
            }
        }
    }

    private func askToSearch(_ route: VacancyRoute, _ cur: Currency) {
        let fee: String = cur.tidyShort(route.searchFee)
        let v: TeamOverview.Vacancy = vacancy
        pending = PendingAction(title: "Start the search?", message: "Candidates for the post of \(route.roleTitle.lowercased()). The list stays until someone is hired.",
                                button: "Pay \(fee) and search", amount: route.searchFee, currency: cur, risk: "None may suit, and the fee is not refunded.", tone: .info, icon: "magnifyingglass") {
            if let list = store.act({ $0.searchVacancy(v) }) ?? nil, !list.isEmpty {
                candidates = list.map { (p: Person) -> Int in p.id }
                store.show("\(list.count) \(list.count == 1 ? "candidate" : "candidates") found. Search paid: \(fee).", tone: "good")
            } else {
                MBHaptics.play(.refuse)
                store.show("The search found no one, or the cash is not there for \(fee).", tone: "warn")
            }
        }
    }
}
