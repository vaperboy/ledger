import Foundation
import GameCore
import Finance
import Businesses

public extension GameEngine {
    func locationLines(companyID: Int) -> [BusinessLocations.Line] {
        BusinessLocations.lines(state, businessID: companyID, data: data)
    }

    func locationListings(companyID: Int, cityID: String) -> [CompanySetup.Listing] {
        BusinessLocations.listings(state, businessID: companyID, cityID: cityID, data: data)
    }

    func locationTerms(companyID: Int, cityID: String, listing: CompanySetup.Listing) -> CompanySetup.PremisesTerms? {
        BusinessLocations.terms(state, businessID: companyID, cityID: cityID, listing: listing, data: data)
    }

    var canOpenLocations: Bool { levelOpen(.chain) }

    @discardableResult
    mutating func openLocation(companyID: Int, cityID: String, listing: CompanySetup.Listing, buy: Bool = false) -> CompanySetup.PremisesResult {
        guard canOpenLocations else { return .bad }
        var r = CompanySetup.PremisesResult.bad
        update { s, d, _ in r = BusinessLocations.open(&s, businessID: companyID, cityID: cityID, listing: listing, buy: buy, data: d) }
        return r
    }

    func locationClosurePlan(companyID: Int, building: AssetRef) -> Result<BusinessLocations.ClosurePlan, BusinessLocations.CloseRefusal> {
        BusinessLocations.closurePlan(state, businessID: companyID, building: building)
    }

    @discardableResult
    mutating func closeLocation(companyID: Int, building: AssetRef) -> Result<BusinessLocations.ClosurePlan, BusinessLocations.CloseRefusal> {
        var r: Result<BusinessLocations.ClosurePlan, BusinessLocations.CloseRefusal> = .failure(.notALocation)
        update { s, _, _ in r = BusinessLocations.close(&s, businessID: companyID, building: building) }
        return r
    }

    mutating func assignStaff(companyID: Int, personID: Int, to building: AssetRef?) {
        update { s, _, _ in BusinessLocations.assignStaff(&s, businessID: companyID, personID: personID, to: building) }
    }
}
