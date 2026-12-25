import Foundation
import Simulation

extension SupabaseOnlineService {
    func storefrontRules() async throws -> [StorefrontRule] {
        try JSONDecoder().decode([StorefrontRule].self, from: try await rpcData("storefront_rules", read: true))
    }

    func setStorefront(_ code: String) async throws {
        _ = try await rpcData("set_storefront", ["p_storefront": code])
    }
}

extension SupabaseOnlineService {
    func adminSetStorefrontRule(_ rule: StorefrontRule) async throws -> [StorefrontRule] {
        try JSONDecoder().decode([StorefrontRule].self, from: try await rpcData("admin_set_storefront_rule",
            ["p_storefront": rule.storefront, "p_paid_boxes": rule.paidBoxes, "p_look_trade": rule.lookTrade]))
    }
}
