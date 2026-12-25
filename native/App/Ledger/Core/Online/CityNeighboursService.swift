import Foundation
import GameCore
import Property
import Simulation

struct CityChangesRead: Decodable, Equatable, Sendable {
    var since: Double?
    var changes: [CityChange]
}

struct CityPartyRead: Decodable, Equatable, Sendable {
    struct Gift: Decodable, Equatable, Sendable {
        var name: String?
        var gift: String
    }

    struct Mine: Decodable, Equatable, Sendable {
        var placeID: String
        var visits: Int
        var gifts: [Gift]
    }

    struct Price: Decodable, Equatable, Sendable, Identifiable {
        var gift: String
        var price: Double

        var id: String { gift }
    }

    var near: [CityOpeningNear]
    var mine: [Mine]
    var gifts: [Price]?
}

struct CityRareRead: Decodable, Equatable, Sendable, Identifiable {
    var placeID: String
    var kind: String
    var address: String
    var taken: Bool

    var id: String { placeID }

    var title: String {
        switch kind {
        case "cinema": return "The old cinema"
        case "corner": return "Corner on the main square"
        case "lighthouse": return "The lighthouse"
        default: return address
        }
    }

    var short: String {
        switch kind {
        case "cinema": return "Old cinema"
        case "corner": return "Square corner"
        case "lighthouse": return "Lighthouse"
        default: return address
        }
    }
}

struct CitySpecialsRead: Decodable, Equatable, Sendable {
    var rare: [CityRareRead]
}

struct CityUseQuote: Decodable, Equatable, Sendable, Identifiable {
    var kind: String
    var cost: Double
    var days: Int
    var permit: Double?
    var refusal: String?

    var id: String { kind }
}

struct CityUseDone: Decodable, Equatable, Sendable {
    var placeID: String
    var kind: String
    var charged: Double
    var readyAt: Double
}

struct CityBargainRead: Decodable, Equatable, Sendable {
    struct Asset: Decodable, Equatable, Sendable {
        var kind: String
        var id: Int
    }

    struct Item: Decodable, Equatable, Sendable, Identifiable {
        var id: String
        var sellerName: String?
        var closedCompany: String?
        var mine: Bool
        var kind: String
        var countryCode: String
        var good: String?
        var assets: [Asset]?
        var quantity: Int
        var unitPrice: Double
        var usual: Double?
        var ageYears: Double?
        var expiresAt: Double

        var percentBelow: Int? {
            guard let usual, usual > 0, unitPrice < usual else { return nil }
            return Int(((1 - unitPrice / usual) * 100).rounded())
        }
    }

    struct Place: Decodable, Equatable, Sendable, Identifiable {
        var id: String
        var sellerID: String
        var title: String?
        var price: Double
        var endsAt: Double?
    }

    var items: [Item]
    var places: [Place]
}

protocol CityNeighbourService: Sendable {
    func cityChanges(country: String, city: String, mark: Bool) async throws -> CityChangesRead
    func cityParties(country: String, city: String) async throws -> CityPartyRead
    func cityPartyVisit(placeID: String) async throws
    func cityContests() async throws -> [CityRivalry]
    func cityContestAsk(mine: String, theirs: String) async throws -> CityRivalry
    func cityContestAnswer(id: String, accept: Bool) async throws -> CityRivalry
    func cityRarePlaces(country: String, city: String) async throws -> [CityRareRead]
    func cityUseQuotes(placeID: String) async throws -> [CityUseQuote]
    func cityBargains(country: String) async throws -> CityBargainRead
    func cityBargainSell(companyKey: String, kind: String, country: String, good: String, asset: AssetRef?, quantity: Int, price: Double, ageYears: Int) async throws -> String
    func cityBargainName(listingID: String, company: String) async throws
    func cityBargainBuy(listingID: String, quantity: Int, requestID: String) async throws -> RunOnceResult?
}

extension CityNeighbourService {
    func cityChanges(country: String, city: String, mark: Bool) async throws -> CityChangesRead { throw OnlineError.offline }
    func cityParties(country: String, city: String) async throws -> CityPartyRead { throw OnlineError.offline }
    func cityPartyVisit(placeID: String) async throws { throw OnlineError.offline }
    func cityContests() async throws -> [CityRivalry] { throw OnlineError.offline }
    func cityContestAsk(mine: String, theirs: String) async throws -> CityRivalry { throw OnlineError.offline }
    func cityContestAnswer(id: String, accept: Bool) async throws -> CityRivalry { throw OnlineError.offline }
    func cityRarePlaces(country: String, city: String) async throws -> [CityRareRead] { throw OnlineError.offline }
    func cityUseQuotes(placeID: String) async throws -> [CityUseQuote] { throw OnlineError.offline }
    func cityBargains(country: String) async throws -> CityBargainRead { throw OnlineError.offline }
    func cityBargainSell(companyKey: String, kind: String, country: String, good: String, asset: AssetRef?, quantity: Int, price: Double, ageYears: Int) async throws -> String { throw OnlineError.offline }
    func cityBargainName(listingID: String, company: String) async throws { throw OnlineError.offline }
    func cityBargainBuy(listingID: String, quantity: Int, requestID: String) async throws -> RunOnceResult? { throw OnlineError.offline }
}

extension SupabaseOnlineService {
    func cityChanges(country: String, city: String, mark: Bool) async throws -> CityChangesRead {
        try decode(CityChangesRead.self, try await rpcData("city_changes", ["p_country": country, "p_city": city, "p_mark": mark]))
    }

    func cityParties(country: String, city: String) async throws -> CityPartyRead {
        try decode(CityPartyRead.self, try await rpcData("party_list", ["p_country": country, "p_city": city], read: true))
    }

    func cityPartyVisit(placeID: String) async throws { _ = try await rpcData("party_visit", ["p_place": placeID]) }

    func cityContests() async throws -> [CityRivalry] { try decode([CityRivalry].self, try await rpcData("rivalry_mine")) }

    func cityContestAsk(mine: String, theirs: String) async throws -> CityRivalry {
        try decode(CityRivalry.self, try await rpcData("rivalry_ask", ["p_my_place": mine, "p_their_place": theirs]))
    }

    func cityContestAnswer(id: String, accept: Bool) async throws -> CityRivalry {
        try decode(CityRivalry.self, try await rpcData("rivalry_answer", ["p_id": id, "p_accept": accept]))
    }

    func cityRarePlaces(country: String, city: String) async throws -> [CityRareRead] {
        try decode(CitySpecialsRead.self, try await rpcData("city_specials", ["p_country": country, "p_city": city])).rare
    }

    func cityUseQuotes(placeID: String) async throws -> [CityUseQuote] {
        try decode([CityUseQuote].self, try await rpcData("use_quote", ["p_place": placeID], read: true))
    }

    func cityBargains(country: String) async throws -> CityBargainRead {
        try decode(CityBargainRead.self, try await rpcData("bargain_list", ["p_country": country], read: true))
    }

    func cityBargainSell(companyKey: String, kind: String, country: String, good: String, asset: AssetRef?, quantity: Int, price: Double, ageYears: Int) async throws -> String {
        var params: [String: Any] = ["p_request": UUID().uuidString, "p_company_key": companyKey, "p_kind": kind, "p_country": country, "p_good": good,
                                     "p_quantity": quantity, "p_price": price, "p_age_years": ageYears]
        if let asset { params["p_assets"] = [["kind": asset.kind.rawValue, "id": asset.id] as [String: Any]] }
        else { params["p_assets"] = NSNull() }
        struct Made: Decodable { var id: String }
        return try decode(Made.self, try await rpcData("bargain_sell", params)).id
    }

    func cityBargainName(listingID: String, company: String) async throws {
        _ = try await rpcData("bargain_name", ["p_listing": listingID, "p_company": company])
    }

    func cityBargainBuy(listingID: String, quantity: Int, requestID: String) async throws -> RunOnceResult? {
        try await runOnce(key: requestID, op: "player_market_buy", args: ["listing": .string(listingID), "quantity": .number(Double(quantity)), "logistics": .bool(false)],
                          device: await DeviceIdentity.current)
    }
}
