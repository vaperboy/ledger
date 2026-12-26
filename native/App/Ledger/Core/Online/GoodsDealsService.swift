import Foundation
import Businesses
import GameCore
import Simulation

struct GoodsDealWire: Decodable, Equatable, Sendable, Identifiable {
    var id: String
    var good: String
    var quantity: Int
    var unitPrice: Double
    var currency: String
    var status: String
    var sellerName: String?
    var buyerName: String?
    var sellerID: String
    var sellerCompany: String
    var buyerCompany: String
    var delivered: Int
    var missed: Int
    var nextDue: Double?
    var answeredAt: Double?
    var deliveries: Int
    var missedTotal: Int
    var ending: Bool
    var buyerID: String
    var sellerPlayer: String?
    var buyerPlayer: String?
    var sellerCity: String?
}

extension GoodsDealWire {
    var term: SupplyDealTerm? {
        guard status == "live", let company = OnlineSettlements.companyID(fromKey: buyerCompany) else { return nil }
        return SupplyDealTerm(dealID: id, companyID: company, good: GoodID(rawValue: good), quantity: quantity, unitPrice: unitPrice, currency: currency,
                              sellerName: sellerName ?? sellerPlayer ?? "A player", missed: missed)
    }
}

struct GoodsDealInbox: Decodable, Equatable, Sendable {
    var toAnswer: [GoodsDealWire]
    var sent: [GoodsDealWire]
    var buying: [GoodsDealWire]
    var selling: [GoodsDealWire]
    var rentedCountries: [String]
    var rentedOutM2: [String: Double]?
}

struct GoodsDealProspect: Decodable, Equatable, Sendable, Identifiable {
    var ownerID: String
    var company: String
    var name: String
    var city: String
    var trade: String
    var id: String { ownerID + "|" + company }
}

struct WarehouseSpaceWire: Decodable, Equatable, Sendable, Identifiable {
    var id: String
    var placeID: String
    var address: String
    var countryCode: String
    var cityID: String
    var price: Int
    var ownerName: String
    var mine: Bool
    var taken: Int
    var slots: Int
    var floorM2: Int?
    var spaceM2: Int?
    var rented: Bool
    var tenants: [String]?
    var unpaid: Int?
    var arrivedAt: Double?
}

struct WarehousePlaceWire: Decodable, Equatable, Sendable, Identifiable {
    var placeID: String
    var address: String
    var id: String { placeID }
}

struct WarehouseBoardWire: Decodable, Equatable, Sendable {
    var spaces: [WarehouseSpaceWire]
    var places: [WarehousePlaceWire]
    var priceMin: Int
    var priceMax: Int
}

extension SupabaseOnlineService {
    func goodsDealInbox() async throws -> GoodsDealInbox {
        try decode(GoodsDealInbox.self, try await rpcData("goods_deal_inbox", [:], read: true))
    }

    func goodsDealProspects(listing: String) async throws -> [GoodsDealProspect] {
        try decode([GoodsDealProspect].self, try await rpcData("goods_deal_prospects", ["p_listing": listing], read: true))
    }

    func goodsDealOffer(company: String, to owner: String, theirCompany: String, listing: String, quantity: Int) async throws {
        _ = try await rpcData("goods_deal_offer", ["p_company": company, "p_to": owner, "p_to_company": theirCompany, "p_listing": listing, "p_quantity": quantity])
    }

    func goodsDealTake(company: String, listing: String, quantity: Int) async throws {
        _ = try await rpcData("goods_deal_take", ["p_company": company, "p_listing": listing, "p_quantity": quantity])
    }

    func publicGoodsPrices(country: String) async throws -> GoodsMarketBoard {
        try decode(GoodsMarketBoard.self, try await publicData("goods_prices_public", ["p_country": country]))
    }

    func goodsDealAnswer(_ deal: String, accept: Bool) async throws {
        _ = try await rpcData("goods_deal_answer", ["p_deal": deal, "p_accept": accept])
    }

    func goodsDealStop(_ deal: String) async throws {
        _ = try await rpcData("goods_deal_stop", ["p_deal": deal])
    }

    func warehouseSpaceBoard(country: String) async throws -> WarehouseBoardWire {
        try decode(WarehouseBoardWire.self, try await rpcData("warehouse_space_board", ["p_country": country], read: true))
    }

    func warehouseSpaceOffer(place: String, price: Int) async throws {
        _ = try await rpcData("warehouse_space_offer", ["p_place": place, "p_price": price])
    }

    func warehouseSpaceTake(_ space: String) async throws {
        _ = try await rpcData("warehouse_space_take", ["p_space": space])
    }

    func warehouseSpaceLeave(_ space: String) async throws {
        _ = try await rpcData("warehouse_space_leave", ["p_space": space])
    }

    func warehouseSpaceRemoveIdle(_ space: String) async throws {
        _ = try await rpcData("warehouse_space_remove_idle", ["p_space": space])
    }

    func warehouseSpaceClose(_ space: String) async throws {
        _ = try await rpcData("warehouse_space_close", ["p_space": space])
    }
}

@MainActor
final class GoodsDealsStore: ObservableObject {
    static let shared = GoodsDealsStore()

    @Published private(set) var inbox: GoodsDealInbox?
    @Published private(set) var board: WarehouseBoardWire?
    @Published private(set) var problem: ServerFeatureProblem?

    func sync(store: GameStore, service: SupabaseOnlineService) async {
        do {
            let read: GoodsDealInbox = try await service.goodsDealInbox()
            inbox = read
            problem = nil
            let rented: Set<String> = Set(read.rentedCountries)
            store.act { (e: inout GameEngine) in e.applyRentedWarehouseSpace(countryCodes: rented, rentedOutM2: read.rentedOutM2 ?? [:]) }
            let terms: [SupplyDealTerm] = read.buying.compactMap(\.term)
            store.act { (e: inout GameEngine) in e.mirrorSupplyDeals(terms) }
        } catch {
            problem = Self.problem(error)
        }
    }

    func loadBoard(country: String, service: SupabaseOnlineService) async {
        do {
            board = try await service.warehouseSpaceBoard(country: country)
            problem = nil
        } catch {
            problem = Self.problem(error)
        }
    }

    func take(store: GameStore, companyID: Int, listing: String, quantity: Int) async -> String? {
        guard PlayerMarketGateway.shared.isOnline, let service = ServerWorldStore.shared.service else { return "No connection. A deal with a player needs one." }
        await PlayerMarketGateway.shared.syncWallet(store: store)
        do {
            try await service.goodsDealTake(company: "own." + String(companyID), listing: listing, quantity: quantity)
        } catch {
            return Self.refusal(error)
        }
        await PlayerMarketGateway.shared.refresh(store: store)
        return nil
    }

    func stop(store: GameStore, deal: String) async -> String? {
        guard PlayerMarketGateway.shared.isOnline, let service = ServerWorldStore.shared.service else { return "No connection. Connect and try again." }
        do {
            try await service.goodsDealStop(deal)
        } catch {
            return Self.refusal(error)
        }
        await sync(store: store, service: service)
        return nil
    }

    nonisolated static func problem(_ error: Error) -> ServerFeatureProblem {
        switch error {
        case OnlineError.notSignedIn: return .signIn
        case OnlineError.notAvailable: return .missing
        default: return .failed
        }
    }

    static func refusal(_ error: Error) -> String {
        if case OnlineError.notAvailable = error { return OnlineError.notAvailableLine }
        guard case OnlineError.rejected(let code) = error else { return "Not available right now. Try again soon." }
        switch code {
        case "insufficient_funds": return "Not enough money."
        case "offer_gone": return "That offer is no longer there."
        case "cannot_deliver": return "They cannot deliver right now."
        case "already_offered": return "You already have one with them."
        case "offer_limit": return "No more offers today."
        case "muted": return "They do not take your offers."
        case "wrong_trade": return "Their trade does not use this good."
        case "company_full": return "All space is taken."
        case "too_small": return "The floor area is too small to rent any of it out."
        case "price_outside_market": return "The price is outside the allowed range."
        default: return "Not possible right now."
        }
    }
}
