import Foundation
import OnlineLogic

struct AccountSyncReceipt: Decodable, Equatable, Sendable {
    var accepted: Bool
    var stale: Bool
    var holdings: Int?
    var cash: Double?
    var sync: Int?
}

protocol AccountSyncService: Sendable {
    func syncPlayerAccount(_ snapshot: AccountSnapshot) async throws -> AccountSyncReceipt
}

extension AccountSyncService {
    func syncPlayerAccount(_ snapshot: AccountSnapshot) async throws -> AccountSyncReceipt { throw OnlineError.offline }
}

enum AccountSyncParams {
    static func account(_ snapshot: AccountSnapshot) -> [String: Any] {
        AccountSyncWire.account(snapshot).mapValues(any)
    }

    static func holdings(_ snapshot: AccountSnapshot) -> [[String: Any]] {
        AccountSyncWire.holdings(snapshot).map { $0.mapValues(any) }
    }

    private static func any(_ scalar: JSONScalar) -> Any {
        switch scalar {
        case .string(let s): return s
        case .number(let n): return n
        case .bool(let b): return b
        case .object, .array, .null: return scalar.wire
        }
    }
}

extension SupabaseOnlineService {
    func syncPlayerAccount(_ snapshot: AccountSnapshot) async throws -> AccountSyncReceipt {
        let params: [String: Any] = ["p_account": AccountSyncParams.account(snapshot), "p_holdings": AccountSyncParams.holdings(snapshot)]
        return try decode(AccountSyncReceipt.self, try await rpcData("sync_player_account", params))
    }
}
