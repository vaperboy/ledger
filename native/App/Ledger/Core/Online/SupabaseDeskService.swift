import Foundation

final class SupabaseDeskService: DeskService, @unchecked Sendable {
    private let online: SupabaseOnlineService

    init(online: SupabaseOnlineService) { self.online = online }

    func priceLists(sellerID: String?, companyKey: String?) async throws -> [DeskPriceRow] {
        var params: [String: Any] = [:]
        if let sellerID { params["p_seller"] = sellerID }
        if let companyKey { params["p_company_key"] = companyKey }
        let data = try await online.rpcData("desk_price_lists", params, read: true)
        return try await online.decode([DeskPriceRow].self, data)
    }

    func publish(_ prices: [DeskPricePost], removed: [DeskPricePost]) async throws {
        for p in prices {
            _ = try await online.rpcData("set_desk_price", ["p_company_key": p.companyKey, "p_product": p.product, "p_currency": p.currency, "p_price": p.price, "p_stock": p.stock])
        }
        for p in removed {
            _ = try await online.rpcData("remove_desk_price", ["p_company_key": p.companyKey, "p_product": p.product])
        }
    }

    func reportCash(_ report: DeskCashReport) async throws {
        _ = try await online.rpcData("report_desk_cash", ["p_company_key": report.companyKey, "p_cash": report.cash, "p_currency": report.currency])
    }

    func send(_ draft: DeskRequestDraft) async throws -> String {
        let params: [String: Any] = [
            "p_kind": draft.kind, "p_seller": draft.sellerID, "p_seller_key": draft.sellerKey, "p_buyer_key": draft.buyerKey, "p_product": draft.product,
            "p_quantity": draft.quantity, "p_price": draft.price, "p_days": draft.days, "p_units": draft.units, "p_discount": draft.discount, "p_weeks": draft.weeks,
            "p_pay": draft.payWeeks, "p_reliability": draft.reliability, "p_share": draft.share, "p_trade": draft.trade, "p_cash": draft.cash,
        ]
        let data: Data = try await online.rpcData("send_desk_request", params)
        return try await online.decode(String.self, data)
    }

    func inbox() async throws -> [DeskInboxRow] {
        let data = try await online.rpcData("desk_inbox")
        return try await online.decode([DeskInboxRow].self, data)
    }

    func acknowledge(_ ids: [String]) async throws {
        _ = try await online.rpcData("ack_desk_inbox", ["p_ids": ids])
    }

    func answer(requestID: String, action: String, counter: Double?) async throws {
        var params: [String: Any] = ["p_request": requestID, "p_action": action]
        if let counter { params["p_counter"] = counter }
        _ = try await online.rpcData("answer_desk_request", params)
    }

    func answerCounter(requestID: String, accept: Bool) async throws {
        _ = try await online.rpcData("accept_desk_counter", ["p_request": requestID, "p_accept": accept])
    }

    func deliver(requestID: String, units: Int) async throws {
        _ = try await online.rpcData("deliver_desk_request", ["p_request": requestID, "p_units": units])
    }
}
