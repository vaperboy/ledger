import Foundation
import GameCore
import Countries

public enum Pricing {
    static let noWorkFamilies: Set<String> = ["rent", "fin", "energy", "club"]

    public static func priceIndex(_ co: Company, _ w: World) -> Double {
        w.balance.priceMultiplier(level: co.priceLevel) * (1 - discount(co, w.week))
    }

    public static func companyPriceMultiplier(_ co: Company, _ balance: Balance) -> Double { balance.priceMultiplier(level: co.priceLevel) * SalesItems.averageMultiplier(co) }

    static let marketTolerance = 0.15
    static let comparableMarketTolerance = 0.05
    static let comparableFamilies: Set<String> = ["retail"]
    static let marketPenalty = 8.0

    public static func markup(_ co: Company, _ bd: Trade, _ w: World) -> Double { max(0.1, priceIndex(co, w)) * localFactor(co, bd, w) }

    public static func discount(_ co: Company, _ week: Int) -> Double {
        let c = co.value(CompanyKey.campaign)
        if c.isNull { return 0 }
        return Double(week) < c["end"].double ? c["pct"].double / 100 : 0
    }

    public static func rating(_ co: Company) -> Double {
        jsRound(clamp(1.8 + (co.quality * 0.6 + co.reputation * 0.4) / 100 * 3.1, 1.5, 4.9) * 10) / 10
    }

    public static func brandPull(_ co: Company) -> Double { clamp((co.reputation + co.awareness) / 170, 0, 1) }

    static func localFactor(_ co: Company, _ bd: Trade, _ w: World) -> Double {
        guard let c = w.city(co), c.price != 0, bd.normalDemand != 0, !noWorkFamilies.contains(bd.family) else { return 1 }
        let rent = (c.rent == 0 ? 1 : c.rent) / c.price, wage = (c.wage == 0 ? 1 : c.wage) / c.price
        let overhead = pow(rent, CompanyCosts.overheadRentWeight)
        if let own = ownCostShares(co, bd, w) {
            return 1 / (1 - own.wages * (1 - 1 / wage) - own.rent * (1 - 1 / rent) - own.overhead * (1 - 1 / overhead))
        }
        let (ws, rs) = costShares(bd, w.catalog.tables)
        let os = min(0.5, bd.fixedWeekly / max(1, bd.normalDemand * bd.ticket))
        return 1 + ws * (wage - 1) + rs * (rent - 1) + os * (overhead - 1)
    }

    static let ownBooksWeeks = 4

    static func ownCostShares(_ co: Company, _ bd: Trade, _ w: World) -> (wages: Double, rent: Double, overhead: Double)? {
        let b = co.activity.total
        let rev = b["rev"] ?? 0
        let weeks = w.week - co.foundedWeek
        guard weeks >= ownBooksWeeks, rev > 0 else { return nil }
        let weekly = rev / Double(weeks)
        let ws = max(0, co.lastWages) / weekly, rs = max(0, b["rent"] ?? 0) / rev, os = CompanyCosts.fixedOverhead(co, bd, w) / weekly
        let total = ws + rs + os
        let k = total > 0.85 ? 0.85 / total : 1
        return (ws * k, rs * k, os * k)
    }

    static func costShares(_ bd: Trade, _ t: TradeTables) -> (Double, Double) {
        let R0 = max(1, bd.normalDemand * bd.ticket)
        var W = 0.0
        for s in bd.standardStaff { W += s.count * (t.roles[s.role]?.baseMonthlyWage ?? 0) * 12 / 52 * 1.166 * 1.2 }
        var Rn = 0.0
        if let k = bd.premisesKind, let p = t.premises[k] { Rn = bd.premisesM2 * p.rentPerM2Year / 52 }
        var ws = W / R0, rs = Rn / R0
        let total = ws + rs
        if total > 0.85 { ws *= 0.85 / total; rs *= 0.85 / total }
        return (ws, rs)
    }

    public static func jobScale(_ co: Company) -> Double {
        clamp(0.5 * pow(clamp(co.size, 0.3, 1.5), 0.9), 0.15, 0.8)
    }

    public static func ticketMultiplier(_ co: Company, _ bd: Trade, _ w: World) -> Double {
        let city = w.city(co)
        var m = Knobs.effect(co, bd, "t", w) * priceIndex(co, w) * (city?.price ?? 1) * w.inflationIndex
        let ig = co.num("ig", 1)
        if ig != 1 { m /= ig }
        m *= localFactor(co, bd, w)
        if bd.family == "project" {
            m *= bd.hasTrait("dev") ? 1 : jobScale(co)
        } else {
            m *= w.balance.priceLevelByTrade[bd.id] ?? 1
        }
        m *= wineCountryFactor(co, w)
        m *= MarketPrices.index(w.state, co)
        m *= SalesChannel.priceFactor(co)
        return m
    }

    static func wineCountryFactor(_ co: Company, _ w: World) -> Double {
        guard co.type == "vineyard", let t = w.balance.tradeCountryFit.price["vineyard"] else { return 1 }
        return t[co.countryCode] ?? t["_"] ?? 1
    }

    public static func ticket(_ co: Company, _ bd: Trade, _ w: World, withItems: Bool = true) -> Double {
        let raw = bd.ticket * bd.ticketMultiplier * ticketMultiplier(co, bd, w) * (1 + (co.reputation - 50) / 500) * (withItems ? SalesItems.ticketFactor(co, bd, w) : 1)
        let fx = w.rates.rate(w.country(co))
        return Currency.nicePrice(raw / fx) * fx
    }

    public static func demandEffect(_ co: Company, _ bd: Trade, _ w: World) -> Double {
        let base = w.balance.priceMultiplier(level: co.priceLevel)
        let cp = discount(co, w.week)
        let eff = base * (1 - cp), effL = base * (1 - cp * 0.6)
        let sat = clamp((rating(co) - 3.8) / 0.9, 0, 1)
        let e0 = bd.elasticity
        let ela = e0 * (1 - 0.3 * sat)
        let dev = effL - 1
        let pe = 1 + dev * min(1, abs(dev) / 0.06)
        var d: Double
        if pe <= 1 {
            d = pow(pe, -ela)
        } else {
            let lvl = w.balance.priceLevel(multiplier: pe)
            let luxuryExponent = lvl <= 1 ? 0 : (lvl - 1) * 1.5
            d = pow(pe, -ela * 0.7) * pow(0.45 + 0.55 * brandPull(co), luxuryExponent)
        }
        let ref = co.value(CompanyKey.referencePrice).isNull ? base : co.num(CompanyKey.referencePrice)
        let x = eff / ref - 1
        if x > 0.03 {
            let mpi = w.market(for: co)?["pi"].double ?? 1
            let tol = clamp(0.2 + 0.45 * sat + (eff <= mpi ? 0.35 : 0), 0, 0.9)
            d *= exp(-(x - 0.03) * e0 * 1.3 * (1 - tol))
        } else if x < -0.03 && cp == 0 {
            d *= 1 + min(0.5, (-x - 0.03) * e0 * 0.9 * clamp(co.awareness / 60, 0.25, 1))
        }
        let overMarket = eff / max(1, w.market(for: co)?["pi"].double ?? 1) - 1
        let tolerance = comparableFamilies.contains(bd.family) ? comparableMarketTolerance : marketTolerance
        if overMarket > tolerance { d *= exp(-(overMarket - tolerance) * marketPenalty * (1 - 0.5 * brandPull(co))) }
        if cp != 0 { d *= 1 + cp * 0.8 * discountFatigue(co, w.week) }
        return d * SalesItems.demandFactor(co, bd, w) * SalesItems.rangeFactor(co, bd) * MarketPressure.demandMultiplier(co, week: w.week)
    }

    static func discountFatigue(_ co: Company, _ week: Int) -> Double {
        let start = co.value(CompanyKey.campaign).isNull ? Double(week) : co.value(CompanyKey.campaign)["w0"].double
        let recent = co.value("cw16").array.filter { Double(week) - $0.double < 13 && $0.double < start }.count
        return clamp(1 - Double(recent) / 13 * 1.4, 0.25, 1)
    }

    static func elasticityDrift(_ co: Company, _ bd: Trade, _ w: World) -> Double {
        let pd = demandEffect(co, bd, w)
        if pd <= 0 || abs(pd - 1) < 1e-6 { return 1 }
        var m2 = clamp(0.8 + 0.3 * SeededNoise.wave(seed: w.state.seed, key: "el\(co.id)", week: w.week)
                       + 0.4 * (SeededNoise.smooth(seed: w.state.seed, key: "el\(co.id)", week: w.week, span: 6) - 0.5), 0.2, 1.4)
        if w.balance.priceLevel(multiplier: companyPriceMultiplier(co, w.balance)) > 0 && co.quality > 68 { m2 *= 0.6 }
        let items = SalesItems.demandFactor(co, bd, w) * SalesItems.rangeFactor(co, bd)
        guard items > 0, items < 1 else { return pow(pd, m2 - 1) }
        return pow(pd / items, m2 - 1)
    }
}
