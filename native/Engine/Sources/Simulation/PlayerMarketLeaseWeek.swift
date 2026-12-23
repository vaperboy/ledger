import Foundation
import GameCore
import PlayerMarket

extension GameState {
    mutating func settleMarketLeases(world: inout MarketWorld) {
        let today = marketToday
        var market = world.market
        market.leases = leases
        for lease in leases.sorted(by: { $0.id < $1.id }) where lease.tenant != playerOwner && today >= lease.nextRentDueDay {
            let funds = marketCash(of: lease.tenant, world: world)
            guard case .success(let outcome) = LeaseActions.collectRent(state: market, leaseID: lease.id, today: today, tenantFunds: funds) else { continue }
            market = outcome.state
            leases = market.leases
            for effect in outcome.effects {
                if case .money(let move) = effect {
                    applyMarketMove(move, world: &world)
                    bookMarketMove(move)
                }
                if case .notice(let notice) = effect { world.addNotices([notice]) }
            }
        }
        let ended = LeaseActions.settleEnded(state: market, today: today)
        for case .leaseEnded(let lease, _) in ended.effects where lease.tenant != playerOwner {
            leases.removeAll { $0.id == lease.id }
        }
    }
}
