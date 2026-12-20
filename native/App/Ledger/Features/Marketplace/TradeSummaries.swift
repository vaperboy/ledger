import GameCore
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
