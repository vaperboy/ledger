import Foundation

final class SupabaseOrderRequestsService: OrderRequestsService, @unchecked Sendable {
    private let online: SupabaseOnlineService

    init(online: SupabaseOnlineService) { self.online = online }

    func inbox() async throws -> OrderRequestInbox {
        try online.decode(OrderRequestInbox.self, try await online.rpcData("order_requests_inbox"))
    }

    func acknowledge(incoming: [String], answers: [String]) async throws {
        _ = try await online.rpcData("ack_order_requests", ["p_incoming": incoming, "p_answers": answers])
    }

    func answer(requestID: String, accepted: Bool) async throws {
        _ = try await online.rpcData("answer_order_request", ["p_request": requestID, "p_accept": accepted])
    }

    func send(_ draft: OrderRequestDraft) async throws {
        let params: [String: Any] = [
            "p_kind": draft.kind, "p_company_key": draft.companyKey, "p_target": draft.targetID, "p_target_key": draft.targetCompanyKey,
            "p_trade": draft.trade, "p_units": draft.units, "p_discount": draft.discount, "p_weeks": draft.weeks, "p_pay": draft.payWeeks,
            "p_reliability": draft.reliability, "p_share": draft.share,
        ]
        _ = try await online.rpcData("make_order_request", params)
    }
}
