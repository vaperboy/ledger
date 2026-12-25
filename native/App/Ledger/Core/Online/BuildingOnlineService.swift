import Foundation

struct BuildingServerUnit: Decodable, Equatable, Sendable {
    var level: Int
    var part: Int
    var fair: Int
    var askRent: Int?
    var rent: Int?
    var tenant: String?
    var mine: Bool
    var arrears: Int?
    var missed: Int?
    var noticeAt: Double?
    var paidAt: Double?
    var unpaid: Bool?
}

struct BuildingServerWorks: Decodable, Equatable, Sendable {
    var floors: Int
    var cost: Int
    var readyAt: Double
}

struct BuildingServerRead: Decodable, Equatable, Sendable {
    var placeID: String
    var owned: Bool
    var units: [BuildingServerUnit]
    var works: BuildingServerWorks?
    var missedLimit: Int
    var depositMonths: Int
}

struct BuildingFloorOffer: Decodable, Equatable, Sendable, Identifiable {
    var placeID: String
    var level: Int
    var part: Int
    var address: String
    var m2: Int?
    var rent: Int
    var deposit: Int
    var landlord: String
    var arrears: Int?
    var noticeAt: Double?

    var id: String { "\(placeID).\(level).\(part)" }
}

struct BuildingRebuildAnswer: Decodable, Equatable, Sendable {
    var noticed: Int?
    var charged: Int?
}

protocol BuildingOnlineService: Sendable {
    func buildingGet(place: String) async throws -> BuildingServerRead
    func buildingMine() async throws -> [BuildingFloorOffer]
    func buildingOffers(country: String, city: String) async throws -> [BuildingFloorOffer]
    func buildingOffer(place: String, level: Int, part: Int, rent: Int?) async throws
    func buildingTake(place: String, level: Int, part: Int, rent: Int) async throws
    func buildingEnd(place: String, level: Int, part: Int) async throws
    func buildingDivide(place: String, level: Int, divided: Bool) async throws
    func buildingJoin(place: String, other: String) async throws
    func buildingSeparate(place: String) async throws
    func buildingRebuild(place: String, floors: Int, cost: Int) async throws -> BuildingRebuildAnswer
}

extension SupabaseOnlineService: BuildingOnlineService {
    func buildingGet(place: String) async throws -> BuildingServerRead {
        try decode(BuildingServerRead.self, try await rpcData("building_get", ["p_place": place]))
    }

    func buildingMine() async throws -> [BuildingFloorOffer] {
        try decode([BuildingFloorOffer].self, try await rpcData("building_mine"))
    }

    func buildingOffers(country: String, city: String) async throws -> [BuildingFloorOffer] {
        try decode([BuildingFloorOffer].self, try await rpcData("building_offers", ["p_country": country, "p_city": city]))
    }

    func buildingOffer(place: String, level: Int, part: Int, rent: Int?) async throws {
        var args: [String: Any] = ["p_place": place, "p_level": level, "p_part": part]
        if let rent { args["p_rent"] = rent }
        _ = try await rpcData("building_offer", args)
    }

    func buildingTake(place: String, level: Int, part: Int, rent: Int) async throws {
        _ = try await rpcData("building_take", ["p_key": UUID().uuidString, "p_place": place, "p_level": level, "p_part": part, "p_rent": rent])
    }

    func buildingEnd(place: String, level: Int, part: Int) async throws {
        _ = try await rpcData("building_end", ["p_place": place, "p_level": level, "p_part": part])
    }

    func buildingDivide(place: String, level: Int, divided: Bool) async throws {
        _ = try await rpcData("building_divide", ["p_key": UUID().uuidString, "p_place": place, "p_level": level, "p_divided": divided])
    }

    func buildingJoin(place: String, other: String) async throws {
        _ = try await rpcData("building_join", ["p_key": UUID().uuidString, "p_place": place, "p_other": other])
    }

    func buildingSeparate(place: String) async throws {
        _ = try await rpcData("building_separate", ["p_place": place])
    }

    func buildingRebuild(place: String, floors: Int, cost: Int) async throws -> BuildingRebuildAnswer {
        try decode(BuildingRebuildAnswer.self, try await rpcData("building_rebuild", ["p_key": UUID().uuidString, "p_place": place, "p_floors": floors, "p_cost": cost]))
    }
}
