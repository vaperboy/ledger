import Foundation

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

enum HomeSaleStep: Equatable, Sendable {
    case choose(method: String, friendID: String?)
    case offer(Double, requestID: String)
    case bid(Double, requestID: String)
    case answer(offerID: String, action: String, counter: Double?)
    case seller(accept: Bool)
    case pay
}

protocol HomeSaleOnlineService: Sendable {
    func homeSale(_ listingID: String) async throws -> HomeSaleState
    func homeSale(_ listingID: String, step: HomeSaleStep) async throws
    func endHomeLease(_ leaseID: String) async throws
}

extension SupabaseOnlineService {
    func homeSale(_ listingID: String) async throws -> HomeSaleState {
        try decode(HomeSaleState.self, try await rpcData("sale_state", ["p_kind": "home", "p_listing": listingID]))
    }

    func homeSale(_ listingID: String, step: HomeSaleStep) async throws {
        var params: [String: Any] = ["p_kind": "home", "p_listing": listingID]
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
    func homeSale(_ listingID: String) async throws -> HomeSaleState { throw OnlineError.notFound }
    func homeSale(_ listingID: String, step: HomeSaleStep) async throws { throw OnlineError.offline }
    func endHomeLease(_ leaseID: String) async throws { throw OnlineError.notFound }
}
