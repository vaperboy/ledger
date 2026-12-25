import Foundation
import GameCore
import Simulation

struct HomeSaleOffer: Codable, Equatable, Sendable, Identifiable {
    var id: String
    var name: String?
    var amount: Double
    var counter: Double?
    var status: String
}

struct HomeSaleState: Codable, Equatable, Sendable {
    var listingID: String
    var title: String
    var method: String
    var status: String
    var selling: Bool
    var asking: Double
    var custom: String
    var low: Double?
    var high: Double?
    var bid: Double?
    var leading: Bool
    var myMax: Double?
    var nextBid: Double?
    var belowReserve: Bool?
    var secondsLeft: Double?
    var paySecondsLeft: Double?
    var restToPay: Double?
    var mine: HomeSaleOffer.Mine?
    var offers: [HomeSaleOffer]

    var isBidding: Bool { method == "round" || method == "auction" }

    static func methodTitle(_ method: String) -> String {
        switch method {
        case "round": return "Bidding round"
        case "auction": return "Auction"
        case "private": return "One friend"
        default: return "Offers"
        }
    }

    static func timeLeft(_ seconds: Double) -> String {
        let minutes = Int(seconds / 60)
        if minutes >= 60 { return "\(minutes / 60) h \(minutes % 60) min" }
        return "\(max(1, minutes)) min"
    }
}

extension HomeSaleOffer {
    struct Mine: Codable, Equatable, Sendable {
        var id: String
        var amount: Double
        var counter: Double?
        var status: String
    }
}

struct PlaceSaleRow: Codable, Hashable, Identifiable, Sendable {
    var id: String
    var kind: String
    var countryCode: String
    var unitPrice: Double
    var status: String?
    var title: String?
    var sellerName: String?
    var mine: Bool?
    var method: String?

    var saleKind: String { kind == "plot" ? "plot" : "building" }
    var isPlace: Bool { kind == "plot" || kind == "buildingForSale" }
    var name: String { title ?? (kind == "plot" ? "Plot" : "Building") }
}

struct StateLandRow: Codable, Hashable, Identifiable, Sendable {
    var placeID: String
    var address: String
    var city: String
    var landM2: Double
    var minimum: Double
    var maximum: Double
    var secondsLeft: Double?
    var myBid: Double?

    var id: String { placeID }
}

enum HomeSaleStep: Equatable, Sendable {
    case choose(method: String, friendID: String?)
    case offer(Double, requestID: String)
    case bid(Double, requestID: String)
    case answer(offerID: String, action: String, counter: Double?)
    case seller(accept: Bool)
    case pay
}

protocol HomeSaleOnlineService: Sendable {
    func sale(_ kind: String, _ listingID: String) async throws -> HomeSaleState
    func sale(_ kind: String, _ listingID: String, step: HomeSaleStep) async throws
    func placesForSale(country: String?, kind: String) async throws -> [PlaceSaleRow]
    func myPlaceSales() async throws -> [PlaceSaleRow]
    func buyPlace(_ listingID: String, requestID: String) async throws
    func withdrawPlace(_ listingID: String) async throws
    func listPlace(requestID: String, kind: String, itemID: Int, country: String, price: Double, package: JSONValue) async throws -> String
    func repossess(requestID: String, itemID: Int, country: String, home: HomePackage?, place: JSONValue?) async throws
    func stateLand(country: String) async throws -> [StateLandRow]
    func sealedBid(_ placeID: String, amount: Double, requestID: String) async throws
    func endHomeLease(_ leaseID: String) async throws
}

extension SupabaseOnlineService {
    func sale(_ kind: String, _ listingID: String) async throws -> HomeSaleState {
        try decode(HomeSaleState.self, try await rpcData("sale_state", ["p_kind": kind, "p_listing": listingID]))
    }

    func placesForSale(country: String?, kind: String) async throws -> [PlaceSaleRow] {
        var params: [String: Any] = ["p_kind": kind, "p_limit": 100]
        if let country { params["p_country"] = country }
        return try decode([PlaceSaleRow].self, try await rpcData("player_market_browse", params, read: true))
    }

    func myPlaceSales() async throws -> [PlaceSaleRow] { try decode([PlaceSaleRow].self, try await rpcData("sale_places", [:])) }

    func buyPlace(_ listingID: String, requestID: String) async throws { _ = try await rpcData("player_market_buy", ["p_listing": listingID, "p_request_id": requestID]) }

    func withdrawPlace(_ listingID: String) async throws { _ = try await rpcData("player_market_withdraw", ["p_listing": listingID]) }

    func listPlace(requestID: String, kind: String, itemID: Int, country: String, price: Double, package: JSONValue) async throws -> String {
        let data = try await rpcData("sale_list_place", ["p_request": requestID, "p_kind": kind, "p_item": itemID, "p_country": country, "p_price": price, "p_package": try jsonObject(package)])
        return try decode(PlaceSaleRow.self, data).id
    }

    func repossess(requestID: String, itemID: Int, country: String, home: HomePackage?, place: JSONValue?) async throws {
        var params: [String: Any] = ["p_kind": home == nil ? "building" : "home", "p_item": itemID, "p_country": country, "p_request": requestID]
        if let home {
            params["p_package"] = try jsonObject(home)
            params["p_design"] = home.design
            params["p_city"] = home.cityID
            params["p_title"] = home.title
        } else if let place {
            params["p_package"] = try jsonObject(place)
        }
        _ = try await rpcData("sale_repossess", params)
    }

    private func jsonObject<T: Encodable>(_ value: T) throws -> Any { try JSONSerialization.jsonObject(with: try JSONEncoder().encode(value)) }

    func stateLand(country: String) async throws -> [StateLandRow] { try decode([StateLandRow].self, try await rpcData("sealed_read", ["p_country": country])) }

    func sealedBid(_ placeID: String, amount: Double, requestID: String) async throws {
        _ = try await rpcData("sealed_bid", ["p_place": placeID, "p_amount": Int(amount), "p_request": requestID])
    }

    func sale(_ kind: String, _ listingID: String, step: HomeSaleStep) async throws {
        var params: [String: Any] = ["p_kind": kind, "p_listing": listingID]
        switch step {
        case .choose(let method, let friendID):
            params["p_method"] = method
            if let friendID { params["p_to"] = friendID }
            _ = try await rpcData("sale_choose", params)
        case .offer(let amount, let requestID):
            params["p_amount"] = amount
            params["p_request"] = requestID
            _ = try await rpcData("sale_offer", params)
        case .bid(let amount, let requestID):
            params["p_max"] = amount
            params["p_request"] = requestID
            _ = try await rpcData("sale_bid", params)
        case .answer(let offerID, let action, let counter):
            var answer: [String: Any] = ["p_offer": offerID, "p_action": action]
            if let counter { answer["p_counter"] = counter }
            _ = try await rpcData("sale_answer", answer)
        case .seller(let accept):
            params["p_action"] = accept ? "accept" : "refuse"
            _ = try await rpcData("sale_seller", params)
        case .pay:
            _ = try await rpcData("sale_pay", params)
        }
    }

    func endHomeLease(_ leaseID: String) async throws { _ = try await rpcData("player_market_lease_notice", ["p_lease": leaseID]) }
}

extension MockOnlineService {
    func sale(_ kind: String, _ listingID: String) async throws -> HomeSaleState { throw OnlineError.notFound }
    func sale(_ kind: String, _ listingID: String, step: HomeSaleStep) async throws { throw OnlineError.offline }
    func placesForSale(country: String?, kind: String) async throws -> [PlaceSaleRow] { [] }
    func myPlaceSales() async throws -> [PlaceSaleRow] { [] }
    func buyPlace(_ listingID: String, requestID: String) async throws { throw OnlineError.offline }
    func withdrawPlace(_ listingID: String) async throws { throw OnlineError.offline }
    func listPlace(requestID: String, kind: String, itemID: Int, country: String, price: Double, package: JSONValue) async throws -> String { throw OnlineError.offline }
    func repossess(requestID: String, itemID: Int, country: String, home: HomePackage?, place: JSONValue?) async throws { throw OnlineError.offline }
    func stateLand(country: String) async throws -> [StateLandRow] { [] }
    func sealedBid(_ placeID: String, amount: Double, requestID: String) async throws { throw OnlineError.offline }
    func endHomeLease(_ leaseID: String) async throws { throw OnlineError.notFound }
}

@MainActor
enum Repossessions {
    static func sync(store: GameStore, service: any HomesOnlineService) async {
        if store.engine?.state.homesRecord.auctionsOpen != true { store.act { (e: inout GameEngine) in e.setPublicAuctions(true) } }
        for waiting in store.engine?.repossessionsToSend() ?? [] {
            do {
                try await service.repossess(requestID: UUID().uuidString, itemID: waiting.buildingID, country: waiting.countryCode, home: waiting.package, place: waiting.place)
                store.act { (e: inout GameEngine) in e.noteRepossessionSent(waiting.buildingID) }
            } catch OnlineError.offline {
                return
            } catch OnlineError.rejected(let why) where why == "A bid at your price is binding." {
                continue
            } catch {
                store.act { (e: inout GameEngine) in e.sellRepossessionNow(waiting.buildingID) }
            }
        }
    }
}
