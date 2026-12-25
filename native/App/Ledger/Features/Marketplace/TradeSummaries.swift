import GameCore
import Finance
import PlayerMarket
import Simulation

struct TradeSellSummary: ScreenSummary {
    var goods: [MarketSellableGood] = []
    var machines: [MarketOwnedMachine] = []
    var properties: [MarketSellableProperty] = []
    var places: [PlaceLettable] = []
    var businesses: [MarketSellableBusiness] = []

    static func make(_ e: GameEngine) -> TradeSellSummary {
        TradeSellSummary(goods: [], machines: e.marketOwnedMachines(), properties: e.marketSellableProperties(), places: e.placeLettables(), businesses: e.marketSellableBusinesses())
    }
}

struct TradeLeasedMachine: Equatable, Identifiable, Sendable {
    var ref: AssetRef
    var name: String
    var monthly: Double
    var weeksLeft: Int
    var buyout: Double
    var returnFee: Double
    var id: Int { ref.id }
}

struct TradeLeasedMachinesSummary: ScreenSummary {
    var machines: [TradeLeasedMachine] = []

    static func make(_ e: GameEngine) -> TradeLeasedMachinesSummary {
        TradeLeasedMachinesSummary(machines: MachineLeases.leased(e.state).map { (r: HoldingRecord) -> TradeLeasedMachine in
            TradeLeasedMachine(ref: r.ref, name: r.leaseName, monthly: r.leaseMonthly, weeksLeft: max(0, r.leaseEndWeek - e.state.week),
                               buyout: MachineLeases.buyoutPrice(of: r), returnFee: MachineLeases.earlyReturnFee(of: r))
        })
    }
}
