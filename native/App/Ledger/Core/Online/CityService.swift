import Foundation
import Property
import Simulation

struct CityBrowseRead: Decodable, Equatable, Sendable {
    struct Area: Decodable, Equatable, Sendable {
        var area: Int
        var openBlocks: Int
        var taxPercent: Int?
        var demandMille: Int?
    }

    struct Holder: Decodable, Equatable, Sendable {
        var placeID: String
        var name: String?
        var mine: Bool
        var tenure: String
        var companyKey: String?
        var askPrice: Double?
        var trade: String?
        var company: String?
        var style: String?
        var floors: Int?
        var floorM2: Int?
        var joined: String?
        var look: [String: String]?
    }

    var areas: [Area]
    var holders: [Holder]

    var cityHolders: [CityHolder] {
        holders.map { (h: Holder) -> CityHolder in
            CityHolder(placeID: h.placeID, name: h.name ?? "A player", mine: h.mine, tenure: CityTenure(rawValue: h.tenure) ?? .lease, companyKey: h.companyKey,
                       askPrice: h.askPrice.map { Int($0) }, trade: h.trade, company: h.company, style: h.style,
                       floors: h.floors, floorM2: h.floorM2, joined: h.joined, look: h.look)
        }
    }

    var openBlocks: [CityArea: Int] {
        Dictionary(areas.compactMap { a in CityArea(rawValue: a.area).map { ($0, a.openBlocks) } }, uniquingKeysWith: { first, _ in first })
    }

    var demandMille: [CityArea: Int] {
        Dictionary(areas.compactMap { a in CityArea(rawValue: a.area).map { ($0, a.demandMille ?? 1000) } }, uniquingKeysWith: { first, _ in first })
    }

    var taxPercent: [CityArea: Int] {
        Dictionary(areas.compactMap { a in CityArea(rawValue: a.area).map { ($0, a.taxPercent ?? 100) } }, uniquingKeysWith: { first, _ in first })
    }
}

struct CityRecordsRead: Decodable, Equatable, Sendable {
    struct Running: Decodable, Equatable, Sendable {
        var trade: String?
        var company: String?
        var owner: String?
        var placeID: String
        var since: Double?
    }

    struct Growth: Decodable, Equatable, Sendable {
        var company: String?
        var trade: String?
        var owner: String?
        var added: Double
    }

    struct Old: Decodable, Equatable, Sendable {
        var placeID: String
        var address: String
        var since: Double?
    }

    struct Street: Decodable, Equatable, Sendable {
        var street: String
        var passing: Double
        var businesses: Int
    }

    var longestRunning: [Running]
    var fastestGrowth: Growth?
    var oldestBuilding: Old?
    var busiestStreet: Street?
}

struct CityMineRead: Decodable, Sendable {
    struct Hold: Decodable, Sendable {
        var placeID: String
        var tenure: String
        var source: String
        var returnsAt: Double?
        var taxRisesAt: Double?
    }

    var holds: [Hold]
}

struct CityRegisterRead: Decodable, Sendable {
    var placements: [CityPlacement]?
}

protocol CityService: CityWorkService, FundingService {
    func cityBrowse(country: String, city: String) async throws -> CityBrowseRead
    func cityList(country: String) async throws -> CityCountryRead
    func cityRecords(country: String, city: String) async throws -> CityRecordsRead
    func cityRegister(companies: [String]) async throws -> CityRegisterRead
    func cityLink(place: String, kind: String, item: Int) async throws
    func cityMine() async throws -> CityMineRead
    func cityAsk(place: String, price: Int?) async throws
    func cityBuild(place: String, kind: String, floors: Int) async throws
    func cityStyle(place: String, style: String) async throws
    func cityLook(place: String, look: [String: String]) async throws
}

extension CityService {
    func cityBrowse(country: String, city: String) async throws -> CityBrowseRead { throw OnlineError.offline }
    func cityList(country: String) async throws -> CityCountryRead { throw OnlineError.offline }
    func cityRecords(country: String, city: String) async throws -> CityRecordsRead { throw OnlineError.offline }
    func cityRegister(companies: [String]) async throws -> CityRegisterRead { throw OnlineError.offline }
    func cityLink(place: String, kind: String, item: Int) async throws { throw OnlineError.offline }
    func cityMine() async throws -> CityMineRead { throw OnlineError.offline }
    func cityAsk(place: String, price: Int?) async throws { throw OnlineError.offline }
    func cityBuild(place: String, kind: String, floors: Int) async throws { throw OnlineError.offline }
    func cityStyle(place: String, style: String) async throws { throw OnlineError.offline }
    func cityLook(place: String, look: [String: String]) async throws { throw OnlineError.offline }
}

extension SupabaseOnlineService {
    func cityLook(place: String, look: [String: String]) async throws {
        _ = try await rpcData("city_look", ["p_place": place, "p_look": look])
    }

    func cityBrowse(country: String, city: String) async throws -> CityBrowseRead {
        try decode(CityBrowseRead.self, try await rpcData("city_browse", ["p_country": country, "p_city": city], read: true))
    }

    func cityList(country: String) async throws -> CityCountryRead {
        try decode(CityCountryRead.self, try await rpcData("city_list", ["p_country": country], read: true))
    }

    func cityRecords(country: String, city: String) async throws -> CityRecordsRead {
        try decode(CityRecordsRead.self, try await rpcData("city_records", ["p_country": country, "p_city": city], read: true))
    }

    func cityRegister(companies: [String]) async throws -> CityRegisterRead {
        try decode(CityRegisterRead.self, try await rpcData("city_register", ["p_companies": companies]))
    }

    func cityLink(place: String, kind: String, item: Int) async throws {
        _ = try await rpcData("city_link", ["p_place": place, "p_kind": kind, "p_item_id": item])
    }

    func cityMine() async throws -> CityMineRead {
        try decode(CityMineRead.self, try await rpcData("city_mine"))
    }

    func cityAsk(place: String, price: Int?) async throws {
        var args: [String: Any] = ["p_place": place]
        if let price { args["p_price"] = price }
        _ = try await rpcData("city_ask", args)
    }

    func cityBuild(place: String, kind: String, floors: Int) async throws {
        _ = try await rpcData("city_build", ["p_place": place, "p_kind": kind, "p_floors": floors])
    }

    func cityStyle(place: String, style: String) async throws {
        _ = try await rpcData("city_style", ["p_place": place, "p_style": style])
    }
}
