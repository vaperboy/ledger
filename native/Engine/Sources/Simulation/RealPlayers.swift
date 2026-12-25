import Foundation
import GameCore
import Businesses

extension GameEngine {
    public mutating func setPlayerCompanies(_ list: [RealCompany]) {
        update { s, _, _ in RealPlayers.set(&s, list) }
    }

    public mutating func setSharedRivals(_ list: [RealCompany]) {
        update { s, _, _ in RealPlayers.set(&s, list, shared: true) }
    }
}
