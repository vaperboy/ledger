import Foundation
import Simulation

struct CityServiceDeal: Codable, Equatable, Sendable, Identifiable {
    var id: String
    var mine: Bool
    var kind: String
    var price: Int
    var runs: Int
    var company: String
    var other: String?
    var nextDue: Double
}

struct CityServiceMore: Codable, Equatable, Sendable {
    struct Muted: Codable, Equatable, Sendable, Identifiable {
        var fromID: String
        var company: String
        var name: String?
        var id: String { fromID + "/" + company }
    }

    var muted: [Muted]
    var deals: [CityServiceDeal]
    var repeatable: [CityServiceOffer]
}

struct CityServiceDesk: Codable, Equatable, Sendable {
    struct Service: Codable, Equatable, Sendable, Identifiable {
        var kind: String
        var name: String
        var market: Int
        var id: String { kind }
    }

    struct Goods: Codable, Equatable, Sendable, Identifiable {
        var id: String
        var good: String
        var quantity: Int
        var price: Int
    }

    struct Business: Codable, Equatable, Sendable, Identifiable {
        var ownerID: String
        var company: String
        var name: String
        var trade: String
        var address: String?
        var area: Int?
        var uses: [String]
        var id: String { ownerID + "/" + company }
    }

    var fee: Int
    var left: Int
    var daily: Int
    var services: [Service]
    var goods: [Goods]
    var businesses: [Business]

    func couldUse(_ good: Goods) -> [Business] { businesses.filter { $0.uses.contains(good.good) } }

    func couldUse(service: Service, mine trade: String) -> [Business] { businesses.filter { $0.trade != trade } }
}

struct CityServiceProvider: Codable, Equatable, Sendable, Identifiable {
    var ownerID: String
    var company: String
    var name: String
    var trade: String
    var market: Int
    var done: Int
    var total: Int
    var id: String { ownerID + "/" + company }
}

struct CityServiceCustomerRow: Codable, Equatable, Sendable {
    var ownerID: String
    var company: String
    var name: String?
    var mine: Bool
    var placeID: String
    var address: String
    var area: Int
}

struct CityAgentList: Codable, Equatable, Sendable {
    struct Mandate: Codable, Equatable, Sendable, Identifiable {
        var id: String
        var status: String
        var name: String?
    }

    struct Agent: Codable, Equatable, Sendable, Identifiable {
        var ownerID: String
        var company: String
        var name: String
        var deals: Int
        var id: String { ownerID + "/" + company }
    }

    var feeMille: Int
    var letMonths: Int?
    var letting: Bool?
    var area: Int?
    var mandate: Mandate?
    var agents: [Agent]
}

struct CityAgentProfile: Codable, Equatable, Sendable {
    struct Area: Codable, Equatable, Sendable, Identifiable {
        var area: Int
        var sold: Int
        var id: Int { area }
    }

    struct Home: Codable, Equatable, Sendable, Identifiable {
        var id: String
        var title: String
        var design: String
        var price: Double
        var currency: String
        var `let`: Bool?
    }

    var name: String
    var city: String
    var feeMille: Int
    var letMonths: Int?
    var letting: Bool?
    var address: String?
    var done: Int
    var areas: [Area]
    var listed: Int
    var homes: [Home]
}

struct CityAgentJob: Codable, Equatable, Sendable, Identifiable {
    var id: String
    var status: String
    var company: String
    var title: String
    var price: Double
    var currency: String
    var feeMille: Int
    var fee: Int?
    var area: Int?
    var `let`: Bool?
}

enum CityServiceAction: Equatable, Sendable {
    case call(job: String, provider: String, company: String, price: Int, own: String?)
    case advertise(job: String)
    case leave(job: String)
    case bid(job: String, company: String, price: Int)
    case offerService(company: String, to: String, toCompany: String, kind: String, price: Int)
    case offerGoods(company: String, to: String, toCompany: String, listing: String, quantity: Int)
    case answer(offer: String, accept: Bool)
    case mute(from: String, company: String, on: Bool)
    case authority(company: String, limit: Int)
    case standing(offer: String)
    case endDeal(deal: String)
    case askAgent(listing: String, agent: String, company: String)
    case answerAgent(mandate: String, accept: Bool)
    case endAgent(mandate: String)

    var rpc: (name: String, args: [String: Any]) {
        switch self {
        case .call(let job, let provider, let company, let price, let own):
            var args: [String: Any] = ["p_job": job, "p_provider": provider, "p_company": company, "p_price": price]
            if let own { args["p_own_company"] = own }
            return ("city_service_call", args)
        case .advertise(let job): return ("city_service_advertise", ["p_job": job])
        case .leave(let job): return ("city_service_leave", ["p_job": job])
        case .bid(let job, let company, let price): return ("city_service_bid", ["p_job": job, "p_company": company, "p_price": price])
        case .offerService(let company, let to, let toCompany, let kind, let price):
            return ("city_service_approach", ["p_company": company, "p_to": to, "p_to_company": toCompany, "p_kind": kind, "p_price": price])
        case .offerGoods(let company, let to, let toCompany, let listing, let quantity):
            return ("city_service_approach", ["p_company": company, "p_to": to, "p_to_company": toCompany, "p_kind": NSNull(), "p_price": 1,
                                              "p_listing": listing, "p_quantity": quantity])
        case .answer(let offer, let accept): return ("city_service_answer", ["p_offer": offer, "p_accept": accept])
        case .mute(let from, let company, let on): return ("city_service_mute", ["p_from": from, "p_company": company, "p_on": on])
        case .authority(let company, let limit): return ("city_service_authority_set", ["p_company": company, "p_limit": limit])
        case .standing(let offer): return ("city_service_standing", ["p_offer": offer])
        case .endDeal(let deal): return ("city_service_standing_end", ["p_deal": deal])
        case .askAgent(let listing, let agent, let company): return ("city_agent_ask", ["p_listing": listing, "p_agent": agent, "p_company": company])
        case .answerAgent(let mandate, let accept): return ("city_agent_answer", ["p_mandate": mandate, "p_accept": accept])
        case .endAgent(let mandate): return ("city_agent_end", ["p_mandate": mandate])
        }
    }

    static func words(_ error: Error) -> String {
        guard case OnlineError.rejected(let why) = error else { return error.localizedDescription }
        let known: [(String, String)] = [
            ("job_gone", "This job is no longer open."),
            ("offer_gone", "This offer is no longer open."),
            ("insufficient_funds", "There is not enough money for this."),
            ("price_outside_market", "That price is too far from the market price."),
            ("pair_limit", "You have traded with this business as often as allowed this week."),
            ("offer_limit", "This company has sent all its offers for today."),
            ("company_full", "This company has too many offers waiting."),
            ("already_called", "You have already asked a company."),
            ("already_offered", "There is already an offer waiting."),
            ("wrong_trade", "That business cannot do this."),
            ("own_building", "This is your own."),
            ("linked_account", "Accounts that belong together cannot trade."),
            ("muted", "This business does not take your offers."),
            ("in_grace", "New players cannot do this yet.")
        ]
        return known.first { why.contains($0.0) }?.1 ?? "The city did not accept this."
    }
}

extension SupabaseOnlineService {
    func cityServiceInbox() async throws -> CityServiceInbox {
        try decode(CityServiceInbox.self, try await rpcData("city_service_inbox"))
    }

    func cityServiceMore() async throws -> CityServiceMore {
        try decode(CityServiceMore.self, try await rpcData("city_service_more"))
    }

    func cityServiceMap(country: String, city: String) async throws -> [CityServiceJob] {
        try decode([CityServiceJob].self, try await rpcData("city_service_map", ["p_country": country, "p_city": city]))
    }

    func cityServiceDesk(company: String, country: String, city: String) async throws -> CityServiceDesk {
        try decode(CityServiceDesk.self, try await rpcData("city_service_desk", ["p_company": company, "p_country": country, "p_city": city]))
    }

    func cityServiceProviders(job: String) async throws -> [CityServiceProvider] {
        try decode([CityServiceProvider].self, try await rpcData("city_service_providers", ["p_job": job]))
    }

    func cityServiceStreets(company: String, country: String, city: String) async throws -> [CityServiceCustomerRow] {
        try decode([CityServiceCustomerRow].self, try await rpcData("city_service_streets", ["p_company": company, "p_country": country, "p_city": city]))
    }

    func cityAgentList(listing: String) async throws -> CityAgentList {
        try decode(CityAgentList.self, try await rpcData("city_agent_list", ["p_listing": listing]))
    }

    func cityAgentPage(listing: String, agent: String, company: String) async throws -> CityAgentProfile {
        try decode(CityAgentProfile.self, try await rpcData("city_agent_page", ["p_listing": listing, "p_agent": agent, "p_company": company]))
    }

    func cityAgentJobs() async throws -> [CityAgentJob] {
        try decode([CityAgentJob].self, try await rpcData("city_agent_jobs"))
    }

    func cityServiceRun(_ action: CityServiceAction) async throws {
        let call = action.rpc
        _ = try await rpcData(call.name, call.args)
    }
}
