import Foundation
import GameCore
import Countries

public enum Competition {
    public static func rivalFactor(_ co: Company, _ w: World) -> Double {
        guard let m = w.market(for: co) else { return 1 }
        let pi = m["pi"].double == 0 ? 1 : m["pi"].double
        let r0 = Pricing.priceIndex(co, w) / pi
        let dv = r0 - 1
        let ratio = 1 + dv * min(1, abs(dv) / 0.06)
        let n = m["n"].double
        let moat = w.balance.mastery.rivalMoat * clamp((co.awareness - 30) / 70, 0, 1) * clamp((co.reputation - 40) / 60, 0, 1)
        var mult = 1 - min(0.3 + CityMarket.rivalCapBoost(co, w), 0.035 * n) * (0.7 + 0.5 * m["str"].double) * (1 - moat)
        mult *= ratio > 1 ? exp(-0.9 * (ratio - 1)) : exp(0.35 * (1 - ratio))
        mult *= cheapRivalFactor(co, m, w)
        let v = clamp(mult, 0.2, 1.25)
        let push = m["str16"].double
        return push != 0 ? clamp(v * (1 - push * 0.3), 0.2, 1.25) : v
    }

    static func cheapRivalFactor(_ co: Company, _ m: JSONValue, _ w: World) -> Double {
        let dis = m["dis"]
        if dis.isNull { return 1 }
        let pl = w.country(co).priceLevel
        let expo = clamp(0.45 + 0.6 * ((pl == 0 ? 1 : pl) - 0.5) + max(0, 0.08 * w.balance.priceLevel(multiplier: Pricing.companyPriceMultiplier(co, w.balance))), 0.35, 1.3)
        let shield = clamp((co.quality - 60) / 120, 0, 0.3) + clamp((co.reputation - 60) / 200, 0, 0.12)
        return 1 - clamp(dis["depth"].double * expo * (1 - shield), 0, 0.45)
    }

    public static func isFootTraffic(_ kind: String) -> Bool { ["shop", "kitchen", "hotel", "gym", "clinic"].contains(kind) }

    static func overlap(_ a: Company, _ b: Company, _ w: World) -> Double {
        let pop = w.city(a)?.population ?? 100
        var ov = clamp(0.25 * (300 / (pop == 0 ? 100 : pop)).squareRoot(), 0.12, 0.8) * w.balance.mastery.overlapScale
        let tiers = w.catalog.tables.raw["PL_TIERS"].array.map { $0[0].string }
        func tier(_ c: Company) -> Int {
            let n = w.state.premises(of: c).tierName
            return n.isEmpty ? -1 : (tiers.firstIndex(of: n) ?? -1)
        }
        let prem = w.state.premises(of: a)
        if let kind = prem.kind, isFootTraffic(kind) {
            let x = tier(a), y = tier(b)
            if x >= 3 && y >= 3 { ov *= 1.6 }
            else if (x >= 0 && x <= 1) || (y >= 0 && y <= 1) { ov *= 0.6 }
        }
        return min(0.9, ov)
    }

    public static func ownOutletShare(_ co: Company, _ w: World) -> Double {
        var t = 0.0
        for c in w.state.companies where c.id != co.id && c.status == .open && c.type == co.type && c.cityID == co.cityID && c.countryCode == co.countryCode {
            t += overlap(co, c, w)
        }
        return 1 / (1 + t)
    }

    public static func chainOutlets(_ co: Company, _ w: World) -> Int {
        var n = 0
        for c in w.state.companies where c.type == co.type && (c.status == .open || c.id == co.id) {
            n += Stores.tradingCount(c, w)
            let fr = c.value("fr")
            if fr["on"].bool {
                n += fr["units"].array.count
                for m in fr["masters"].array where Double(w.week) >= m["ready"].double { n += m["n"].int }
            }
        }
        let brandID = co.value(CompanyKey.franchisee)["brandId"]
        if !brandID.isNull, let b = FranchiseBrands.brand(brandID.string, w) { n = max(n, b.units + 1) }
        return max(1, n)
    }

    static func reachingOutlets(_ co: Company, _ w: World) -> Double {
        let empty = w.state.companies.filter { $0.type == co.type && ($0.status == .open || $0.id == co.id) }.reduce(0) { $0 + Stores.unreached($1, w) }
        return max(1, Double(chainOutlets(co, w)) - empty)
    }

    public static func chainReachFactor(_ co: Company, _ w: World) -> Double {
        1 + w.balance.mastery.chainReach * log2(reachingOutlets(co, w))
    }
}
