import Foundation
import GameCore
import Simulation

struct CityJobMarketRead: Decodable, Equatable, Sendable {
    struct Role: Decodable, Equatable, Sendable {
        var factor: Double
        var wanted: Int
        var supply: Int
    }

    var roles: [String: Role]
    var shopTax: Int?

    var factors: [String: Double] { roles.mapValues(\.factor) }
}

struct CityAdditionsRead: Decodable, Equatable, Sendable {
    var additions: [CityAddition]
}

struct CitySurveysRead: Decodable, Equatable, Sendable {
    var places: [String]
}

struct AdminCityState: Decodable, Equatable, Sendable {
    struct Area: Decodable, Equatable, Sendable {
        var area: Int
        var name: String
        var blocks: Int
        var border: Int
        var taxPercent: Int
    }

    struct Added: Decodable, Equatable, Sendable, Identifiable {
        var id: Int
        var placeID: String
        var kind: String
        var address: String
        var opensAt: Double?
    }

    struct Town: Decodable, Equatable, Sendable, Identifiable {
        var city: String
        var name: String
        var total: Int
        var used: Int
        var ready: Int
        var plots: Int
        var players: Int
        var playerCompanies: Int
        var gameCompanies: Int
        var streetsPercent: Int
        var usedPercent: Int
        var weeksToFull: Int?
        var atBorder: Bool
        var shopPermille: Int
        var shopNext: Int?
        var shops: Int
        var shopPays: Int? = nil
        var shopBudget: Int? = nil
        var areas: [Area]
        var additions: [Added]
        var id: String { city }
    }

    struct Candidate: Decodable, Equatable, Sendable {
        var city: String
        var name: String
        var population: Int
        var places: Int
    }

    struct Next: Decodable, Equatable, Sendable {
        var name: String
        var opensAt: Double
    }

    var cities: [Town]
    var candidate: Candidate?
    var newest: String?
    var noticeDays: Int
    var busyPercent: Int
    var next: Next?
}

protocol CityWorkService: Sendable {
    func cityJobMarket(country: String, city: String) async throws -> CityJobMarketRead
    func cityStaffReport(_ heads: [CityStaffHeads]) async throws
    func cityAdditions(country: String, city: String) async throws -> CityAdditionsRead
    func adminCityState(country: String) async throws -> AdminCityState
    func reportShopTax(country: String, city: String, companyKey: String, amount: Int) async throws
    func citySurvey(place: String) async throws
    func citySurveys(country: String, city: String) async throws -> CitySurveysRead
    func adminCityNextTown(country: String, early: Bool) async throws
    func adminCityShopTax(country: String, city: String, permille: Int) async throws
    func adminCityStreet(country: String, city: String, area: Int) async throws
    func adminCityAdd(place: String, kind: String) async throws
    func adminCityRemove(id: Int) async throws
    func adminCityTax(country: String, city: String, area: Int, percent: Int) async throws
}

extension CityWorkService {
    func cityJobMarket(country: String, city: String) async throws -> CityJobMarketRead { throw OnlineError.offline }
    func cityStaffReport(_ heads: [CityStaffHeads]) async throws { throw OnlineError.offline }
    func cityAdditions(country: String, city: String) async throws -> CityAdditionsRead { throw OnlineError.offline }
    func adminCityState(country: String) async throws -> AdminCityState { throw OnlineError.offline }
    func reportShopTax(country: String, city: String, companyKey: String, amount: Int) async throws {}
    func citySurvey(place: String) async throws { throw OnlineError.offline }
    func citySurveys(country: String, city: String) async throws -> CitySurveysRead { throw OnlineError.offline }
    func adminCityNextTown(country: String, early: Bool) async throws { throw OnlineError.offline }
    func adminCityShopTax(country: String, city: String, permille: Int) async throws { throw OnlineError.offline }
    func adminCityStreet(country: String, city: String, area: Int) async throws { throw OnlineError.offline }
    func adminCityAdd(place: String, kind: String) async throws { throw OnlineError.offline }
    func adminCityRemove(id: Int) async throws { throw OnlineError.offline }
    func adminCityTax(country: String, city: String, area: Int, percent: Int) async throws { throw OnlineError.offline }
}

extension SupabaseOnlineService {
    func cityJobMarket(country: String, city: String) async throws -> CityJobMarketRead {
        try decode(CityJobMarketRead.self, try await rpcData("city_job_market", ["p_country": country, "p_city": city], read: true))
    }

    func cityStaffReport(_ heads: [CityStaffHeads]) async throws {
        let rows: [[String: Any]] = heads.map { (h: CityStaffHeads) -> [String: Any] in ["company": h.companyKey, "role": h.role, "heads": h.heads] }
        _ = try await rpcData("city_staff_report", ["p_rows": rows])
    }

    func cityAdditions(country: String, city: String) async throws -> CityAdditionsRead {
        try decode(CityAdditionsRead.self, try await rpcData("city_additions", ["p_country": country, "p_city": city], read: true))
    }

    func reportShopTax(country: String, city: String, companyKey: String, amount: Int) async throws {
        _ = try await rpcData("report_city_shop_tax", ["p_country": country, "p_city": city, "p_company": companyKey, "p_amount": amount])
    }

    func citySurvey(place: String) async throws {
        _ = try await rpcData("city_survey", ["p_place": place])
    }

    func citySurveys(country: String, city: String) async throws -> CitySurveysRead {
        try decode(CitySurveysRead.self, try await rpcData("city_surveys_read", ["p_country": country, "p_city": city], read: true))
    }

    func adminCityState(country: String) async throws -> AdminCityState {
        try decode(AdminCityState.self, try await rpcData("city_admin_state", ["p_country": country], read: true))
    }

    func adminCityNextTown(country: String, early: Bool) async throws {
        _ = try await rpcData("city_admin_next_town", ["p_country": country, "p_early": early])
    }

    func adminCityShopTax(country: String, city: String, permille: Int) async throws {
        _ = try await rpcData("city_admin_shop_tax", ["p_country": country, "p_city": city, "p_permille": permille])
    }

    func adminCityStreet(country: String, city: String, area: Int) async throws {
        _ = try await rpcData("city_admin_street", ["p_country": country, "p_city": city, "p_area": area])
    }

    func adminCityAdd(place: String, kind: String) async throws {
        _ = try await rpcData("city_admin_add", ["p_place": place, "p_kind": kind])
    }

    func adminCityRemove(id: Int) async throws {
        _ = try await rpcData("city_admin_remove", ["p_id": id])
    }

    func adminCityTax(country: String, city: String, area: Int, percent: Int) async throws {
        _ = try await rpcData("city_admin_tax", ["p_country": country, "p_city": city, "p_area": area, "p_percent": percent])
    }
}

@MainActor enum CityWorkSync {
    static var last: Date = .distantPast
    static let gap: TimeInterval = 600
}

extension GameStore {
    func syncCityWork(_ service: any CityWorkService, now: Date = Date()) async {
        guard !isAdvancing, let engine, now.timeIntervalSince(CityWorkSync.last) >= CityWorkSync.gap else { return }
        CityWorkSync.last = now
        let towns: Set<CityKey> = Set(engine.state.companies.filter { $0.status.isLive }.map { CityKey(countryCode: $0.countryCode, cityID: $0.cityID) })
        try? await service.cityStaffReport(engine.cityStaffHeads())
        for paid in engine.cityShopTaxPayments() {
            let parts: [String] = paid.town.split(separator: ".").map(String.init)
            guard parts.count == 2 else { continue }
            try? await service.reportShopTax(country: parts[0], city: parts[1], companyKey: "own.\(paid.companyID)", amount: paid.amount)
        }
        for key in towns where !key.cityID.isEmpty {
            if let added = try? await service.cityAdditions(country: key.countryCode, city: key.cityID) {
                act { (e: inout GameEngine) in e.rememberCityAdditions(key.text, additions: added.additions) }
            }
            if let surveyed = try? await service.citySurveys(country: key.countryCode, city: key.cityID) {
                act { (e: inout GameEngine) in e.rememberCitySurveys(key.text, placeIDs: surveyed.places) }
            }
            if let market = try? await service.cityJobMarket(country: key.countryCode, city: key.cityID) {
                act { (e: inout GameEngine) in
                    e.rememberCityJobMarket(key.text, factors: market.factors)
                    e.rememberCityShopTax(key.text, permille: market.shopTax ?? 0)
                    e.rememberCityJobCounts(key.text, counts: market.roles.mapValues { CityJobCount(wanted: $0.wanted, supply: $0.supply) })
                }
            }
        }
    }
}
