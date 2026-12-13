import Foundation
import GameCore
import Countries
import Finance
import Businesses
import ComputerPlayers
import Ventures

enum VentureBackerPayoutWeek {
    static func label(venture: String) -> String { "Profit share to backers of \(venture)" }

    static func settle(_ state: inout GameState, companyIndex i: Int, data: GameData) {
        guard state.rest[StateKey.ventureWorld] != nil, state.companies.indices.contains(i), state.companies[i].status.isLive else { return }
        let profit = state.companies[i].activity.estimatedProfit(.week)
        settle(&state, companyID: state.companies[i].id, profit: profit)
    }

    static func settle(_ state: inout GameState, companyID: Int, profit: Double) {
        var world = state.ventureWorld
        guard let venture = world.ventures.first(where: { $0.company?.companyID == companyID }), let stake = venture.company, venture.status == .active, stake.runner == state.playerOwner else { return }
        var paid: [VenturePayoutLine] = []
        var left = VentureCents.cents(state.cash)
        for line in VentureBackerPayouts.lines(venture: venture, runner: stake.runner, profit: profit) where VentureCents.cents(line.amount) <= left {
            left -= VentureCents.cents(line.amount)
            paid.append(line)
        }
        let total = VentureCents.amount(paid.reduce(0) { $0 + VentureCents.cents($1.amount) })
        if total > 0 {
            var market = state.marketWorld
            for line in paid {
                if case .player(let id) = line.owner { market.computerCash[id, default: 0] += line.amount }
            }
            state.marketWorld = market
            Ledger.move(&state, -total, why: label(venture: venture.name), companyID: companyID)
        }
        world.replace(VentureBackerPayouts.record(venture: venture, week: state.week, profit: profit, lines: paid))
        state.ventureWorld = world
    }
}
