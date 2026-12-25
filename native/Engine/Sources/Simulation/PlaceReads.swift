import Foundation
import GameCore
import Countries
import Businesses

public struct NoPlaceRead: Equatable, Sendable {
    public var atHome: Bool
    public var people: Int
    public var crowdedFrom: Int
    public var cheapestRent: Double?
    public var placeName: String

    public var roomFor: Int { max(0, crowdedFrom - 1 - people) }
}

public extension GameEngine {
    func noPlaceRead(companyID: Int, towns: [String: CityTownState] = [:]) -> NoPlaceRead? {
        guard let co = state.company(companyID), let bd = data.catalog[co.type] else { return nil }
        let kind = PremisesExtras.wantedPlaceKind(bd)
        let world = World(state: state, data: data)
        let rents: [Double] = placeDirectory(towns: towns)
            .filter { !$0.isSale && $0.cityID == co.cityID && $0.placeKind == kind }
            .compactMap { CompanySetup.premisesTerms(co, $0.listing, data: data, world: world)?.monthlyRent }
        return NoPlaceRead(atHome: PremisesExtras.isAtHome(state, co, bd), people: PremisesExtras.onSiteHeads(state, co),
                           crowdedFrom: PremisesExtras.homeCrowd, cheapestRent: rents.min(),
                           placeName: kind.flatMap { data.catalog.tables.premises[$0]?.name } ?? "Place")
    }
}
