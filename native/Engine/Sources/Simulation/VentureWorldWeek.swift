import Foundation
import GameCore
import Countries
import Finance
import Businesses
import Ventures

enum VentureWorldWeek {
    static let computerVentures = 3
    static let seedShareOfCash = 0.25
    static let seedRounding = 1_000.0
    static let dividendEveryWeeks = 13
    static let dividendShareOfCash = 0.3

    static func run(_ state: inout GameState, data: GameData, currency: Currency, context: FinanceContext) {
        let before = state.ventureWorld
        var world = before
        var market = state.marketWorld
        seed(&state, world: &world, market: &market, data: data, currency: currency)
        proposeComputerDividends(&state, world: &world, market: &market)
        if world != before {
            state.ventureWorld = world
            state.marketWorld = market
        }
        PitchWeek.run(&state, data: data, context: context)
    }

    private static func computerOwners(_ market: MarketWorld) -> [String] {
        market.computerCash.keys.filter { $0.hasPrefix("cp-") && $0 != MarketFiller.owner.computerID }.sorted()
    }

    private static func seed(_ state: inout GameState, world: inout VentureWorld, market: inout MarketWorld, data: GameData, currency: Currency) {
        guard !world.seeded else { return }
        let owners = computerOwners(market)
        guard !owners.isEmpty else { return }
        world.seeded = true
        for id in owners.prefix(computerVentures) {
            let cash = ((market.computerCash[id] ?? 0) * seedShareOfCash / seedRounding).rounded(.down) * seedRounding
            guard cash >= GameState.ventureLeastCash else { continue }
            let owner = OwnerRef.player(id)
            let family = ComputerLandlords.displayName(owner, countries: data.countries).split(separator: " ").last.map(String.init) ?? id
            let ventureID = world.takeID()
            let contribution = VentureContribution(owner: owner, cash: cash)
            guard case .success(let outcome) = VentureFounding.found(id: ventureID, name: "\(family) Ventures", homeCountry: ownerCountry(id, fallback: state.homeCountryCode), week: state.week, contributions: [contribution], totalShares: max(1, Int(saturating: (cash / currency.rate).rounded()))) else {
                world.nextID -= 1
                continue
            }
            world.ventures.append(outcome.venture)
            state.applyVentureOutcome(outcome, world: &world, market: &market)
        }
    }

    private static func ownerCountry(_ id: String, fallback: String) -> String {
        let parts = id.split(separator: "-")
        return parts.count > 1 ? String(parts[1]) : fallback
    }

    private static func proposeComputerDividends(_ state: inout GameState, world: inout VentureWorld, market: inout MarketWorld) {
        for venture in world.ventures where venture.status == .active {
            guard let board = venture.board, VentureComputerVotes.isComputer(board) else { continue }
            guard (state.week + venture.id.rawValue) % dividendEveryWeeks == 0, venture.cash >= GameState.ventureLeastCash else { continue }
            guard !venture.proposals.contains(where: { !$0.executed && $0.state(in: venture.capTable) == .open }) else { continue }
            let amount = (venture.cash * dividendShareOfCash).rounded(.down)
            guard case .success(let outcome) = VentureDividends.propose(venture: venture, by: board, amount: amount) else { continue }
            state.applyVentureOutcome(outcome, world: &world, market: &market)
            state.settleVenture(venture.id, world: &world, market: &market)
        }
    }
}
