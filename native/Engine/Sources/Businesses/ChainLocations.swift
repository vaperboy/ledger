import Foundation
import GameCore
import Countries
import Employees
import Finance

public enum ChainLocations {

    static func cityName(_ co: Company, data: GameData) -> String { data.countries.city(co.cityID, preferring: co.countryCode)?.city.name ?? "" }

    static func brand(_ s: GameState, _ co: Company, data: GameData) -> String {
        if let ch = Chains.chain(s, of: co) { return ch["name"].string }
        var n = co.name
        let city = cityName(co, data: data)
        if !city.isEmpty && n.hasSuffix(" " + city) { n.removeLast(city.count + 1) }
        return n
    }

    static func branchName(_ s: GameState, of co: Company, newCompany c: Company, data: GameData) -> String {
        LocationNames.locationName(s, brand: brand(s, co, data: data), countryCode: c.countryCode, cityID: c.cityID, cityName: cityName(c, data: data), excluding: c.id, data: data)
    }

    public struct Quote: Equatable, Sendable {
        public var chainID: Int
        public var cityID: String
        public var cityName: String
        public var name: String
        public var fitOut: Double
        public var monthlyRent: Double
        public var deposit: Double
        public var licences: Double
        public var other: Double
        public var total: Double
        public var canAfford: Bool
    }

    public static func quote(_ s: GameState, chainID: Int, cityID: String, size: Double = 1, data: GameData) -> Quote? {
        guard let ch = Chains.chain(s, id: chainID), let first = Chains.stores(s, ch).first,
              let total = Chains.newStoreCost(s, chainID: chainID, cityID: cityID, size: size, data: data),
              let est = CompanySetup.estimate(tradeID: ch["type"].string, cityID: cityID, size: size, countryCode: first.countryCode, state: s, data: data),
              let found = data.countries.city(cityID, preferring: first.countryCode) else { return nil }
        let fitOut = est.premisesFitOut + est.equipment + est.vehicles
        let deposit = max(0, est.premises - est.premisesFitOut)
        let licences = est.documents + est.registration
        let name = LocationNames.locationName(s, brand: ch["name"].string, countryCode: first.countryCode, cityID: cityID, cityName: found.city.name, data: data)
        return Quote(chainID: chainID, cityID: cityID, cityName: found.city.name, name: name, fitOut: fitOut, monthlyRent: est.monthlyRent, deposit: deposit, licences: licences,
                     other: max(0, total - fitOut - deposit - licences), total: total, canAfford: Payments.liquid(s) >= total)
    }

    public static func open(_ s: inout GameState, chainID: Int, cityID: String, size: Double = 1, data: GameData, context fc: FinanceContext) -> Result<Int, CompanySetup.StartError> {
        Chains.openStore(&s, chainID: chainID, cityID: cityID, size: size, data: data, context: fc)
    }

    public static func openByVote(_ s: inout GameState, chainID: Int, cityID: String, size: Double = 1, data: GameData, context fc: FinanceContext) -> Result<Int, CompanySetup.StartError> {
        guard let ch = Chains.chain(s, id: chainID), let first = Chains.stores(s, ch).first else { return .failure(.notAllowedHere) }
        if ManagerModel.boardGate(s, kind: "open", companyID: first.id) != nil { return .failure(.notAllowedHere) }
        return open(&s, chainID: chainID, cityID: cityID, size: size, data: data, context: fc)
    }
}
