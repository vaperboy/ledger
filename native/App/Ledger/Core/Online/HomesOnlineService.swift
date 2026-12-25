import Foundation
import Simulation

struct HomeListingRow: Codable, Equatable, Identifiable, Sendable {
    var id: String
    var buildingID: Int
    var countryCode: String
    var city: String
    var title: String
    var price: Double
    var value: Double
    var status: String
    var seller: String?
    var mine: Bool
    var package: HomePackage
    var method: String? = nil
}

struct HomeRentRow: Codable, Equatable, Identifiable, Sendable {
    struct Asset: Codable, Equatable, Sendable {
        var kind: String
        var id: Int
    }

    var id: String
    var countryCode: String
    var unitPrice: Double
    var design: String?
    var assets: [Asset]
    var sellerName: String?
    var mine: Bool?
    var home: Place?

    struct Place: Codable, Equatable, Sendable {
        var city: String
        var district: String
        var title: String
    }

    var buildingID: Int { assets.first?.id ?? 0 }
}

struct HomeRentMine: Codable, Sendable { var listings: [HomeRentRow] }

struct HomeTerms: Codable, Equatable, Sendable {
    var value: Double
    var low: Double
    var high: Double
}

struct HomeGuestNote: Codable, Equatable, Identifiable, Sendable {
    var id: String
    var authorID: String
    var author: String?
    var body: String
    var mine: Bool
}

struct HomeAtPlace: Codable, Equatable, Sendable {
    var ownerID: String
    var name: String?
    var key: String
    var title: String?
}

struct FriendHome: Codable, Equatable, Identifiable, Sendable {
    var key: String
    var visit: HomeVisit
    var likes: [String: Int]
    var liked: [String]
    var notes: [HomeGuestNote]
    var id: String { key }
}

protocol HomesOnlineService: HomeFlipOnlineService, HomeSaleOnlineService, AveragesOnlineService {
    func browseHomes(country: String) async throws -> [HomeListingRow]
    func myHomeListings() async throws -> [HomeListingRow]
    func homeTerms(buildingID: Int, design: String, country: String) async throws -> HomeTerms
    func listHome(requestID: String, package: HomePackage, price: Double) async throws
    func withdrawHome(_ listingID: String) async throws
    func browseHomeRentals(country: String) async throws -> [HomeRentRow]
    func myHomeRentals() async throws -> [HomeRentRow]
    func publishHomeRental(requestID: String, offer: HomeRentOffer) async throws
    func withdrawHomeRental(_ listingID: String) async throws
    func signHomeLease(_ listingID: String, requestID: String) async throws
    func homeLeases() async throws -> [HomeLeaseRow]
    func evictHomeTenant(_ leaseID: String) async throws
    func buyPlayerHome(_ listingID: String, requestID: String) async throws -> HomeListingRow
    func confirmPlayerHome(_ listingID: String, buildingID: Int) async throws
    func shareHome(key: String, visit: HomeVisit?) async throws
    func friendHomes(ownerID: String) async throws -> [FriendHome]
    func homeAtPlace(_ placeID: String) async throws -> HomeAtPlace?
    func likeHomeRoom(ownerID: String, key: String, room: String) async throws
    func writeHomeNote(requestID: String, ownerID: String, key: String, body: String) async throws
    func removeHomeNote(_ noteID: String) async throws
    func reportHomeNote(_ noteID: String) async throws
}

extension SupabaseOnlineService {
    func browseHomes(country: String) async throws -> [HomeListingRow] {
        try decode([HomeListingRow].self, try await rpcData("home_browse", ["p_country": country], read: true))
    }

    func myHomeListings() async throws -> [HomeListingRow] {
        try decode([HomeListingRow].self, try await rpcData("home_mine", read: true))
    }

    func homeTerms(buildingID: Int, design: String, country: String) async throws -> HomeTerms {
        try decode(HomeTerms.self, try await rpcData("home_terms", ["p_building": buildingID, "p_design": design, "p_country": country], read: true))
    }

    func listHome(requestID: String, package: HomePackage, price: Double) async throws {
        let json: Any = try JSONSerialization.jsonObject(with: JSONEncoder().encode(package))
        _ = try await rpcData("home_list", ["p_request_id": requestID, "p_building": package.buildingID, "p_design": package.design,
                                            "p_country": package.countryCode, "p_city": package.cityID, "p_title": package.title,
                                            "p_price": price, "p_package": json])
    }

    func withdrawHome(_ listingID: String) async throws { _ = try await rpcData("home_withdraw", ["p_listing": listingID]) }

    func browseHomeRentals(country: String) async throws -> [HomeRentRow] {
        let rows = try decode([HomeRentRow].self, try await rpcData("player_market_browse", ["p_country": country, "p_kind": "buildingForRent", "p_limit": 300], read: true))
        return rows.filter { $0.design != nil && $0.mine != true }
    }

    func myHomeRentals() async throws -> [HomeRentRow] {
        try decode(HomeRentMine.self, try await rpcData("player_market_mine", [:], read: true)).listings.filter { $0.design != nil }
    }

    func publishHomeRental(requestID: String, offer: HomeRentOffer) async throws {
        _ = try await rpcData("home_rent_publish", ["p_request_id": requestID, "p_building": offer.buildingID, "p_design": offer.design, "p_country": offer.countryCode,
                                                    "p_city": offer.cityID, "p_district": offer.district, "p_title": offer.title, "p_rent": offer.monthlyRent])
    }

    func withdrawHomeRental(_ listingID: String) async throws { _ = try await rpcData("player_market_withdraw", ["p_listing": listingID]) }

    func signHomeLease(_ listingID: String, requestID: String) async throws {
        _ = try await rpcData("player_market_start_lease", ["p_listing": listingID, "p_request_id": requestID])
    }

    func homeLeases() async throws -> [HomeLeaseRow] {
        try decode([HomeLeaseRow].self, try await rpcData("home_leases", [:]))
    }

    func evictHomeTenant(_ leaseID: String) async throws { _ = try await rpcData("player_market_evict", ["p_lease": leaseID]) }

    func buyPlayerHome(_ listingID: String, requestID: String) async throws -> HomeListingRow {
        try decode(HomeListingRow.self, try await rpcData("home_buy", ["p_listing": listingID, "p_request_id": requestID]))
    }

    func confirmPlayerHome(_ listingID: String, buildingID: Int) async throws {
        _ = try await rpcData("home_confirm", ["p_listing": listingID, "p_building": buildingID])
    }

    func shareHome(key: String, visit: HomeVisit?) async throws {
        let json: Any = try visit.map { (v: HomeVisit) -> Any in try JSONSerialization.jsonObject(with: JSONEncoder().encode(v)) } ?? NSNull()
        _ = try await rpcData("home_share", ["p_key": key, "p_visit": json])
    }

    func friendHomes(ownerID: String) async throws -> [FriendHome] {
        try decode([FriendHome].self, try await rpcData("home_visit", ["p_owner": ownerID], read: true))
    }

    func homeAtPlace(_ placeID: String) async throws -> HomeAtPlace? {
        try decode(HomeAtPlace?.self, try await rpcData("home_at_place", ["p_place": placeID], read: true))
    }

    func likeHomeRoom(ownerID: String, key: String, room: String) async throws {
        _ = try await rpcData("home_like", ["p_owner": ownerID, "p_key": key, "p_room": room])
    }

    func writeHomeNote(requestID: String, ownerID: String, key: String, body: String) async throws {
        _ = try await rpcData("home_note", ["p_request_id": requestID, "p_owner": ownerID, "p_key": key, "p_body": body])
    }

    func removeHomeNote(_ noteID: String) async throws { _ = try await rpcData("home_note_remove", ["p_note": noteID]) }

    func reportHomeNote(_ noteID: String) async throws { _ = try await rpcData("home_note_report", ["p_note": noteID]) }
}

extension MockOnlineService {
    func browseHomes(country: String) async throws -> [HomeListingRow] { [] }
    func myHomeListings() async throws -> [HomeListingRow] { [] }
    func homeTerms(buildingID: Int, design: String, country: String) async throws -> HomeTerms { throw OnlineError.offline }
    func listHome(requestID: String, package: HomePackage, price: Double) async throws { throw OnlineError.offline }
    func withdrawHome(_ listingID: String) async throws { throw OnlineError.notFound }
    func browseHomeRentals(country: String) async throws -> [HomeRentRow] { [] }
    func myHomeRentals() async throws -> [HomeRentRow] { [] }
    func publishHomeRental(requestID: String, offer: HomeRentOffer) async throws {}
    func withdrawHomeRental(_ listingID: String) async throws {}
    func signHomeLease(_ listingID: String, requestID: String) async throws { throw OnlineError.notFound }
    func homeLeases() async throws -> [HomeLeaseRow] { [] }
    func evictHomeTenant(_ leaseID: String) async throws {}
    func buyPlayerHome(_ listingID: String, requestID: String) async throws -> HomeListingRow { throw OnlineError.notFound }
    func confirmPlayerHome(_ listingID: String, buildingID: Int) async throws {}
    func shareHome(key: String, visit: HomeVisit?) async throws {}
    func friendHomes(ownerID: String) async throws -> [FriendHome] { [] }
    func homeAtPlace(_ placeID: String) async throws -> HomeAtPlace? { nil }
    func likeHomeRoom(ownerID: String, key: String, room: String) async throws {}
    func writeHomeNote(requestID: String, ownerID: String, key: String, body: String) async throws { throw OnlineError.offline }
    func removeHomeNote(_ noteID: String) async throws {}
    func reportHomeNote(_ noteID: String) async throws {}
}
