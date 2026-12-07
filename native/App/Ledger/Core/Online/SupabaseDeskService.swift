import Foundation

final class SupabaseDeskService: DeskService, @unchecked Sendable {
    private let online: SupabaseOnlineService

    init(online: SupabaseOnlineService) { self.online = online }

    func send(_ draft: DeskRequestDraft) async throws -> String {
        let params: [String: Any] = [
            "p_kind": draft.kind, "p_seller": draft.sellerID, "p_seller_key": draft.sellerKey, "p_buyer_key": draft.buyerKey, "p_product": draft.product,
            "p_quantity": draft.quantity, "p_price": draft.price, "p_units": draft.units, "p_discount": draft.discount, "p_weeks": draft.weeks,
            "p_pay": draft.payWeeks, "p_reliability": draft.reliability, "p_share": draft.share, "p_trade": draft.trade,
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

    func endSupply(requestID: String) async throws {
        _ = try await online.rpcData("end_desk_supply", ["p_request": requestID])
    }
}
