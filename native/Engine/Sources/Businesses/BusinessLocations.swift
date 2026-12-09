import Foundation
import GameCore
import Countries

public enum BusinessLocations {
    public struct Line: Equatable, Identifiable, Sendable {
        public var id: Int
        public var building: AssetRef
        public var title: String
        public var cityID: String
        public var cityName: String
        public var squareMetres: Double
        public var owned: Bool
        public var monthlyRent: Double
        public var staffCount: Int
        public var isFlagship: Bool
    }

    public static func lines(_ s: GameState, businessID: Int, data: GameData) -> [Line] {
        guard let co = s.company(businessID) else { return [] }
        return s.locationRecords(ofBusiness: businessID).enumerated().map { index, record in
            let p = s.premises(of: record)
            let cityID = s.cityID(ofBuilding: record, fallback: co.cityID)
            let country = s.countryCode(ofBuilding: record, fallback: co.countryCode)
            return Line(id: record.ref.id, building: record.ref, title: p.title, cityID: cityID,
                        cityName: data.countries.city(cityID, preferring: country)?.city.name ?? "",
                        squareMetres: p.squareMetres, owned: p.owned, monthlyRent: p.owned ? 0 : p.monthlyRent,
                        staffCount: s.staff(ofBusiness: businessID, atBuilding: record.ref).count, isFlagship: index == 0)
        }
    }

    public static func listings(_ s: GameState, businessID: Int, cityID: String, data: GameData) -> [CompanySetup.Listing] {
        guard let co = s.company(businessID), let bd = data.catalog[co.type] else { return [] }
        return CompanySetup.locationListings(for: co, cityID: cityID, bd, World(state: s, data: data))
    }

    public static func terms(_ s: GameState, businessID: Int, cityID: String, listing: CompanySetup.Listing, data: GameData) -> CompanySetup.PremisesTerms? {
        guard var co = s.company(businessID) else { return nil }
        co.cityID = cityID
        return CompanySetup.premisesTerms(co, listing, data: data, world: World(state: s, data: data))
    }

    @discardableResult
    public static func open(_ s: inout GameState, businessID: Int, cityID: String, listing: CompanySetup.Listing, buy: Bool = false, data: GameData) -> CompanySetup.PremisesResult {
        guard let co = s.company(businessID), co.status == .open || co.status == .setup else { return .bad }
        return CompanySetup.setPremises(&s, companyID: businessID, listing: listing, buy: buy, data: data, additionalLocationIn: cityID)
    }

    public static func assignStaff(_ s: inout GameState, businessID: Int, personID: Int, to building: AssetRef?) {
        guard s.contractBusiness(ofPerson: personID) == businessID else { return }
        s.assignStaff(personID: personID, toBuilding: building)
    }
}
