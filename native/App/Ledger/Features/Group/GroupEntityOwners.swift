import SwiftUI
import GameCore
import Countries
import Businesses
import Events
import Simulation

enum OwnerPage: Hashable {
    case pay(Int)
    case sell(Int)
    case close(Int)
    case pause(Int)
    case exchange(Int)
    case history(Int)
    case more(Int)
    case offer(Int)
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
                CompanyOwnershipSection(engine: engine, company: c, titled: live.count > 1) { (p: OwnerPage) in page = p }
            }
        }
        .navigationDestination(item: $page) { (p: OwnerPage) in OwnerPageView(page: p).environment(store) }
    }
}

struct OwnerPageView: View {
    var page: OwnerPage

    var body: some View {
        switch page {
        case .pay(let id): DividendPage(companyID: id)
        case .sell(let id): SellCompanyPage(companyID: id)
        case .close(let id): CompanyCloseForGoodPage(companyID: id)
        case .pause(let id): CompanyClosingPage(companyID: id)
        case .exchange(let id): PublicCompanyPage(companyID: id)
        case .history(let id): ShareHistoryPage(companyID: id)
        case .more(let id): OwnershipMorePage(companyID: id)
        case .offer(let id): OwnerOfferPage(messageID: id)
        }
    }
}
