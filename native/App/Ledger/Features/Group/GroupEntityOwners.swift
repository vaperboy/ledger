import SwiftUI
import GameCore
import Countries
import Businesses
import Events
import Simulation

enum OwnerPage: Hashable {
    case pay(Int)
    case sell(Int)
    case exchange(Int)
    case history(Int)
}

struct GroupEntityOwners: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var entity: GroupEntity
    @State private var page: OwnerPage?

    private var live: [Company] {
        entity.members.compactMap { (id: Int) -> Company? in engine.state.company(id) }.filter { (c: Company) -> Bool in c.status.isLive }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.gutter) {
            ForEach(live) { (c: Company) in
                CompanyOwnershipSection(engine: engine, company: c) { (p: OwnerPage) in page = p }
            }
        }
        .navigationDestination(item: $page) { (p: OwnerPage) in destination(p) }
    }

    @ViewBuilder private func destination(_ p: OwnerPage) -> some View {
        switch p {
        case .pay(let id): DividendPage(companyID: id).environment(store)
        case .sell(let id): SellPartPage(companyID: id).environment(store)
        case .exchange(let id): PublicCompanyPage(companyID: id).environment(store)
        case .history(let id): ShareHistoryPage(companyID: id)
        }
    }
}
