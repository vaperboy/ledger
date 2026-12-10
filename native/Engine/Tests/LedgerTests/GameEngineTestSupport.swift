import Simulation
import GameCore
import Businesses

extension GameEngine {
    static func newTestGame(countryCode: String, playerName: String, cityID: String? = nil, seed: Int? = nil, story: LifeStory = .loan, ambition: String? = nil,
                            tradeID: String? = nil, companyName: String? = nil, tutorial: Bool = false, channel: SalesChannel? = nil,
                            admins: Set<String>? = nil, worldRules: WorldRules? = nil, computerPlayers: ComputerPlayerScope = .none) throws -> GameEngine {
        try newGame(countryCode: countryCode, playerName: playerName, cityID: cityID, seed: seed, story: story, ambition: ambition, tradeID: tradeID, companyName: companyName,
                    tutorial: tutorial, channel: channel, admins: admins, worldRules: worldRules, computerPlayers: computerPlayers)
    }
}
