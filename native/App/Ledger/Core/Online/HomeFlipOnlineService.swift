import Foundation

struct HomeFlipMaterial: Codable, Equatable, Sendable, Identifiable {
    var good: String
    var quantity: Double
    var cost: Double
    var id: String { good }
}

struct HomeFlipPlan: Codable, Equatable, Sendable, Identifiable {
    var level: Int
    var weeks: Int
    var materials: [HomeFlipMaterial]
    var materialsCost: Double
    var labour: Double
    var total: Double
    var faultCost: Double
    var after: Double
    var id: Int { level }

    static func title(_ level: Int) -> String {
        switch level {
        case 1: return "Paint"
        case 2: return "New kitchen and bath"
        default: return "Full rebuild"
        }
    }
}

struct HomeFlip: Codable, Equatable, Sendable, Identifiable {
    var id: String
    var design: String
    var title: String
    var countryCode: String
    var district: String
    var condition: Int
    var price: Double
    var ceiling: Double
    var status: String
    var inspected: Bool
    var inspectFee: Double
    var faults: [String]
    var level: Int?
    var contractor: String?
    var extraDue: Double
    var spent: Double
    var sale: Double?
    var secondsLeft: Double?
    var sellFor: Double?
    var plans: [HomeFlipPlan]

    var profit: Double? { sale.map { $0 - spent } }
}

struct HomeFlipBoard: Codable, Equatable, Sendable {
    var offers: [HomeFlip]
    var mine: [HomeFlip]
}

struct HomeFlipContractor: Codable, Equatable, Sendable, Identifiable {
    var ownerID: String
    var key: String
    var name: String
    var trade: String
    var mine: Bool
    var id: String { ownerID + key }
}

enum HomeFlipStep: Equatable, Sendable {
    case inspect, buy, stop, finish, sell
    case start(level: Int, contractor: HomeFlipContractor?, warehouse: Bool)
}

protocol HomeFlipOnlineService: Sendable {
    func homeFlips(country: String) async throws -> HomeFlipBoard
    func homeFlip(_ id: String, step: HomeFlipStep) async throws
    func homeFlipPlans(_ id: String, contractor: HomeFlipContractor) async throws -> [HomeFlipPlan]
    func homeFlipContractors(country: String) async throws -> [HomeFlipContractor]
}

extension SupabaseOnlineService {
    func homeFlips(country: String) async throws -> HomeFlipBoard {
        try decode(HomeFlipBoard.self, try await rpcData("home_flips", ["p_country": country]))
    }

    func homeFlip(_ id: String, step: HomeFlipStep) async throws {
        switch step {
        case .inspect: _ = try await rpcData("home_flip_inspect", ["p_flip": id])
        case .buy: _ = try await rpcData("home_flip_buy", ["p_flip": id])
        case .stop: _ = try await rpcData("home_flip_stop", ["p_flip": id])
        case .finish: _ = try await rpcData("home_flip_finish", ["p_flip": id])
        case .sell: _ = try await rpcData("home_flip_sell", ["p_flip": id])
        case .start(let level, let contractor, let warehouse):
            var params: [String: Any] = ["p_flip": id, "p_level": level]
            if warehouse { params["p_warehouse"] = true }
            if let contractor {
                params["p_contractor"] = contractor.ownerID
                params["p_company"] = contractor.key
            }
            _ = try await rpcData("home_flip_start", params)
        }
    }

    func homeFlipPlans(_ id: String, contractor: HomeFlipContractor) async throws -> [HomeFlipPlan] {
        try decode([HomeFlipPlan].self, try await rpcData("home_flip_plans", ["p_flip": id, "p_contractor": contractor.ownerID, "p_company": contractor.key], read: true))
    }

    func homeFlipContractors(country: String) async throws -> [HomeFlipContractor] {
        try decode([HomeFlipContractor].self, try await rpcData("home_flip_contractors", ["p_country": country], read: true))
    }
}

extension MockOnlineService {
    func homeFlips(country: String) async throws -> HomeFlipBoard { HomeFlipBoard(offers: [], mine: []) }
    func homeFlip(_ id: String, step: HomeFlipStep) async throws { throw OnlineError.offline }
    func homeFlipPlans(_ id: String, contractor: HomeFlipContractor) async throws -> [HomeFlipPlan] { [] }
    func homeFlipContractors(country: String) async throws -> [HomeFlipContractor] { [] }
}
