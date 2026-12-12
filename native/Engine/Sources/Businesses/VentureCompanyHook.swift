import Foundation
import GameCore
import Finance
import Ventures

public enum VentureCompanyHook {
    public static func settle(_ s: inout GameState, companyID: Int, proceeds: Double) {
        guard s.rest[StateKey.ventureWorld] != nil else { return }
        var world = s.ventureWorld
        guard let venture = world.ventures.first(where: { $0.company?.companyID == companyID }) else { return }
        let price = max(0, min(proceeds, s.cash))
        guard case .success(let outcome) = VentureCompanyFunding.sold(venture: venture, price: price) else { return }
        world.replace(outcome.venture)
        s.ventureWorld = world
        if price > 0 {
            Payments.playerPays(&s, price, label: "Sale of the company paid to \(venture.name)", companyID: companyID)
        }
    }

    public static func closeUnsold(_ s: inout GameState) {
        guard s.rest[StateKey.ventureWorld] != nil else { return }
        let gone = s.ventureWorld.ventures.compactMap { v -> Int? in
            guard let id = v.company?.companyID, s.company(id)?.status.isLive != true else { return nil }
            return id
        }
        for id in gone { settle(&s, companyID: id, proceeds: 0) }
    }
}
