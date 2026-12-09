import Foundation
import GameCore
import Countries
import Finance

public enum OwnListings {
    static func spareSlots(_ s: GameState, seller sp: Company, _ sbd: Trade, _ w: World) -> Double {
        let lw = sp.lastWeek
        let cap = (lw.reportedCapacity ?? CapacityModel.compute(sp, sbd, w).capacity)
        let used = lw.units
        let sup = sp.value("ownSup")
        let already = (!sup.isNull && sup["w"].int == s.week) ? sup["n"].double : 0
        return max(0, cap - used - already)
    }

    static func slotsPerUnit(price: Double, seller sp: Company, _ sbd: Trade, _ w: World) -> Double {
        max(1e-6, price / max(0.01, Pricing.ticket(sp, sbd, w)))
    }

    public static func spareUnits(_ s: GameState, seller sp: Company, _ sbd: Trade, price: Double, _ w: World) -> Int {
        let n = spareSlots(s, seller: sp, sbd, w) / slotsPerUnit(price: price, seller: sp, sbd, w)
        return n.isFinite ? Int(saturating: min(n, Double(Int32.max)).rounded(.down)) : 0
    }
}
