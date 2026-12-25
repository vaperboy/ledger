import Foundation
import Property
import Simulation

struct CityCompanyCard: Codable, Equatable, Sendable {
    var ownerID: String
    var company: String
    var owner: String?
    var name: String
    var trade: String
    var city: String
    var address: String?
    var staff: Int
    var openDays: Int
    var rating: Double?
    var ratings: Int?
}

protocol FundingService: Sendable {
    func fundingList(country: String, city: String) async throws -> [CityFunding]
    func fundingFriends() async throws -> [CityFunding]
    func fundingProject(ref: String) async throws -> CityFunding
    func fundingPlaque(place: String) async throws -> CityPlaque?
    func fundingBadge(player: String?) async throws -> CityFunderBadge
    func fundingOwner(place: String) async throws -> CityFunderBadge?
    func companyCard(place: String) async throws -> CityCompanyCard?
    func fundingFriendStates(ref: String) async throws -> [CityFriendState]
    func fundingFriendTowns() async throws -> [String: String]
    func fundingTell(ref: String, friend: String) async throws
    func fundingStart(place: String, kind: String, floors: Int, audience: String) async throws
    func fundingCancel(venture: String) async throws
}

extension FundingService {
    func fundingList(country: String, city: String) async throws -> [CityFunding] { throw OnlineError.offline }
    func fundingFriends() async throws -> [CityFunding] { throw OnlineError.offline }
    func fundingProject(ref: String) async throws -> CityFunding { throw OnlineError.offline }
    func fundingPlaque(place: String) async throws -> CityPlaque? { throw OnlineError.offline }
    func fundingBadge(player: String?) async throws -> CityFunderBadge { throw OnlineError.offline }
    func fundingOwner(place: String) async throws -> CityFunderBadge? { throw OnlineError.offline }
    func companyCard(place: String) async throws -> CityCompanyCard? { throw OnlineError.offline }
    func fundingFriendStates(ref: String) async throws -> [CityFriendState] { throw OnlineError.offline }
    func fundingFriendTowns() async throws -> [String: String] { throw OnlineError.offline }
    func fundingTell(ref: String, friend: String) async throws { throw OnlineError.offline }
    func fundingStart(place: String, kind: String, floors: Int, audience: String) async throws { throw OnlineError.offline }
    func fundingCancel(venture: String) async throws { throw OnlineError.offline }
}

extension SupabaseOnlineService {
    func fundingList(country: String, city: String) async throws -> [CityFunding] {
        let found: [CityFunding] = try decode([CityFunding].self, try await rpcData("funding_read", ["p_country": country, "p_city": city], read: true))
        return found.map { (f: CityFunding) -> CityFunding in
            var placed: CityFunding = f
            placed.countryCode = f.countryCode ?? country
            placed.cityID = f.cityID ?? city
            return placed
        }
    }

    func fundingFriends() async throws -> [CityFunding] {
        try decode([CityFunding].self, try await rpcData("funding_friends"))
    }

    func fundingProject(ref: String) async throws -> CityFunding {
        try decode(CityFunding.self, try await rpcData("funding_project", ["p_ref": ref]))
    }

    func fundingPlaque(place: String) async throws -> CityPlaque? {
        try decode(CityPlaque?.self, try await rpcData("funding_plaque", ["p_place": place]))
    }

    func fundingBadge(player: String?) async throws -> CityFunderBadge {
        var args: [String: Any] = [:]
        if let player { args["p_player"] = player }
        return try decode(CityFunderBadge.self, try await rpcData("funding_badge", args, read: true))
    }

    func fundingOwner(place: String) async throws -> CityFunderBadge? {
        try decode(CityFunderBadge?.self, try await rpcData("funding_owner", ["p_place": place], read: true))
    }

    func fundingFriendTowns() async throws -> [String: String] {
        try decode([String: String].self, try await rpcData("funding_friend_towns", read: true))
    }

    func companyCard(place: String) async throws -> CityCompanyCard? {
        try decode(CityCompanyCard?.self, try await rpcData("city_company_card", ["p_place": place], read: true))
    }

    func fundingFriendStates(ref: String) async throws -> [CityFriendState] {
        try decode([CityFriendState].self, try await rpcData("funding_friend_states", ["p_ref": ref]))
    }

    func fundingTell(ref: String, friend: String) async throws {
        _ = try await rpcData("funding_tell", ["p_ref": ref, "p_friend": friend])
    }

    func fundingStart(place: String, kind: String, floors: Int, audience: String) async throws {
        _ = try await rpcData("venture_fund", ["p_place": place, "p_kind": kind, "p_floors": floors, "p_audience": audience])
    }

    func fundingCancel(venture: String) async throws {
        _ = try await rpcData("venture_cancel", ["p_venture": venture])
    }
}
