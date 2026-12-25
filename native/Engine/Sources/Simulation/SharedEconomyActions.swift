import Foundation
import GameCore
import Businesses

extension GameEngine {
    public mutating func useSharedEconomy(_ board: WorldEconomyBoard?) {
        update { s, data, _ in SharedEconomy.apply(&s, board: board, countries: data.countries) }
    }

    public func countryEconomy(_ code: String) -> CountryEconomy? { SharedEconomy.country(state, code) }
}
