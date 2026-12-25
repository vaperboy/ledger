import Foundation
import GameCore
import Countries
import Employees
import LateGame

public struct DemandResult: Equatable {
    public var customers: Double
    public var parts: [(name: String, value: Double)]
    public var potential = 0.0
    var realUnits = 0.0
    var storeShares: [Double] = []

    public func part(_ name: String) -> Double? { parts.first { $0.name == name }?.value }
    public static func == (a: DemandResult, b: DemandResult) -> Bool { a.customers == b.customers && a.parts.map { $0.name } == b.parts.map { $0.name } }
}

public enum DemandModel {
    public static func compute(_ co: Company, _ bd: Trade, _ w: World) -> DemandResult {
        var parts: [(name: String, value: Double)] = [("base", bd.normalDemand)]
        let city = w.city(co)
        let cityDemand = city?.demand ?? 1
        var D = bd.normalDemand * w.balance.demandDesignFactor * cityDemand
        func apply(_ name: String, _ f: Double) { D *= f; parts.append((name, f)) }

        parts.append(("city", cityDemand))
        apply("season", season(bd, w, for: co))
        apply("marketing", awarenessFactor(co))
        apply("chain", Competition.chainReachFactor(co, w))
        apply("buzz", 1 + co.num(CompanyKey.hype) * 0.006)
        apply("reputation", 0.6 + 0.8 * co.reputation / 100)
        let fame = LocalFame.demandFactor(w.state, city: co.cityID)
        if fame != 1 { apply("local name", fame) }
        let pe = Pricing.demandEffect(co, bd, w)
        D *= pe
        let prem = w.state.premises(of: co)
        let footfall = co.value(CompanyKey.cityFootfall)
        let effects = CityEffectRules.footfallFactor(w.state.cityEffects(co.countryCode + "." + co.cityID))
        if !footfall.isNull { apply("place on the map", footfall.double * effects) }
        else {
            if let loc = prem.location, loc != 0, Competition.isFootTraffic(prem.kind ?? "") { D *= loc }
            if effects != 1 { apply("city event", effects) }
        }
        if Competition.isFootTraffic(prem.kind ?? "") {
            let road = TrafficRules.traffic(w.state, companyID: co.id)
            let slowed = TrafficRules.customerFactor(level: road.level, driveShare: road.driveShare)
            if slowed != 1 { apply("jammed road", slowed) }
        }
        parts.append(("price", pe))
        let places = Stores.demandFactors(co, bd, w)
        let spread = places.home + places.stores.reduce(0, +)
        if spread != 1 { apply("locations", spread) }
        apply("choices", Knobs.effect(co, bd, "d", w) * placeFit(co, bd, w))
        let channel = SalesChannel.demandFactor(co, week: w.week, seed: w.state.seed)
        if channel != 1 { apply("channel", channel) }
        apply("economy", 1 + (SharedEconomy.demand(w.state, countryCode: co.countryCode) - 1) * w.balance.sensitivity(trade: bd.id, family: bd.family))
        let credit = creditFactor(co, w)
        if credit != 1 { apply("credit", credit) }
        let rivals = Competition.rivalFactor(co, w)
        apply("rivals", rivals)
        let own = Competition.ownOutletShare(co, w)
        D *= own
        if own < 1 { parts.append(("own", own)) }
        let share = CityShare.factor(co, w)
        if share != 1 { apply("city share", share) }
        let events = modifier(co, "dem")
        apply("events", events)
        let players = PlayerDemand.factor(country: co.countryCode)
        if players != 1 { apply("players", players) }
        if w.state.newPlayerProtection && FirstYear.companyAge(co, week: w.state.week) * 7 < LateTuning.bundled.newPlayer.days {
            let reserved = NewPlayerRule.reservedFactor(taken: rivals * share * players)
            if reserved != 1 { apply("reserved customers", reserved) }
        }
        let attention = OwnerAttention.factor(co, bd, w)
        if attention != 1 { apply("owner attention", attention) }
        let fy = w.balance.firstYear.demandMultiplier(week: FirstYear.companyAge(co, week: w.state.week))
        if fy != 1 { apply("firstYear", fy) }
        if co.value(CompanyKey.franchisee)["fran"].bool { D *= 1 + co.value(CompanyKey.franchisee)["brand"].double * 0.002 }

        var r = DemandResult(customers: max(0, D), parts: parts)
        r.storeShares = places.stores.map { $0 / spread }
        applySteps(&r, co, bd, w)
        return r
    }

    static let placeFitStrength = 4.0

    static func placeFit(_ co: Company, _ bd: Trade, _ w: World) -> Double {
        let spot = SalesItems.spotStanding(co, w)
        let standing = Knobs.effect(co, bd, "t", w)
        guard spot != 1, standing > 0, standing != 1 else { return 1 }
        return clamp(pow(standing, (spot - 1) * placeFitStrength), 0.75, 1.3)
    }

    static let rateSensitivity: [String: Double] = ["estate": 0.8, "realdev": 1.0, "construction": 0.7, "cardealer": 0.9, "carrental": 0.3,
                                                     "boutique": 0.4, "furniture": 0.5, "jeweller": 0.4, "solar": 0.8]

    static func creditFactor(_ co: Company, _ w: World) -> Double {
        guard let k = rateSensitivity[co.type] else { return 1 }
        return clamp(1 - (w.economy.policyRate - 0.04) * k * 1.0, 0.96, 1.03)
    }

    static func modifier(_ co: Company, _ key: String) -> Double {
        co.value(CompanyKey.modifiers).array.filter { $0["k"].string == key }.reduce(1) { $0 * $1["m"].double } * (key == "cogsup" ? VolumeTenders.qualityUplift(co) : 1)
    }

    static func season(_ bd: Trade, _ w: World, for co: Company? = nil) -> Double {
        let curve = w.catalog.tables.seasons[bd.seasonKey] ?? Array(repeating: 1, count: 12)
        let month = GameCalendar.month(week: w.week)
        let south = co.map { CountryTraits.isSouthernHemisphere($0.countryCode) } ?? false
        return curve[south ? (month + 6) % 12 : month]
    }

    static func awarenessFactor(_ co: Company) -> Double {
        0.08 + 1.5 * pow(clamp(co.awareness, 0, 100) / 100, 0.8)
    }

    static func applySteps(_ r: inout DemandResult, _ co: Company, _ bd: Trade, _ w: World) {
        if bd.normalDemand != 0 && !Pricing.noWorkFamilies.contains(bd.family) {
            let city = w.city(co)
            let k = w.balance.demandLevelByTrade[bd.id] ?? w.balance.defaultDemandLevel
            let dem = city?.demand ?? 1
            let ref = referenceStaffing(co, bd, w)
            let scale = ref * k * pow(dem, 0.3) / (w.balance.demandDesignFactor * dem)
            let pe = Pricing.elasticityDrift(co, bd, w)
            let inflationHold = pow(co.num("ig", 1), (bd.elasticity == 0 ? 1 : bd.elasticity) * 0.7)
            let projectScale = (bd.family == "project" && !bd.hasTrait("dev")) ? 1 / Pricing.jobScale(co) : 1
            r.customers *= scale * pe * inflationHold * projectScale
            if let i = r.parts.firstIndex(where: { $0.name == "price" }) { r.parts[i].value *= pe * inflationHold }
        }
        if bd.normalDemand != 0 && !["fin", "energy", "club"].contains(bd.family) {
            let a = affordability(co, bd, w)
            if a != 1 { r.customers *= a; r.parts.append(("affordability", a)) }
        }
        if bd.normalDemand != 0 && !["fin", "energy", "club"].contains(bd.family) {
            let c = CityMarket.demandFactor(co, bd, w)
            if c != 1 { r.customers *= c; r.parts.append(("market class", c)) }
        }
        let fit = tradeCountryFit(co, w)
        if fit != 1 && r.customers > 0 { r.customers *= fit }
        applyWaysToSell(&r, co, bd, w)
        let fleet = PersonalEquipment.demandFactor(co, bd, w)
        if fleet != 1 { r.customers *= fleet }
        let gifts = Giving.demandFactor(co, w.state) * Luxury.wineFactor(co, w.state)
        if gifts != 1 { r.customers *= gifts }
        let ts = touristShare(co, bd, w)
        let tf = ts > 0.01 ? 1 + ts * (touristSeason(co, w) - 1) : 1
        let wx = Weather.effect(for: co, trade: bd, week: w.week, seed: w.state.seed, tables: w.balance.weather).demand
        r.customers *= wx * tf
        if wx != 1 { r.parts.append(("weather", jsRound(wx * 100) / 100)) }
        if tf != 1 { r.parts.append(("tourists", jsRound(tf * 100) / 100)) }
        let drift = managerDrift(co, bd, w)
        if drift != 0 && r.customers != 0 { r.customers *= 1 - drift * 0.5 }
        let chase = ManagerTargets.demandFactor(w.state, co, week: w.week)
        if chase != 1 && r.customers != 0 { r.customers *= chase }
        let homeKind = bd.premisesKind == "home"
        if homeKind && w.state.premises(of: co).hasPlace && bd.businessShare >= 0.4 && r.customers != 0 { r.customers *= 1.06 }
        if homeKind && !w.state.premises(of: co).hasPlace && r.customers != 0 {
            r.customers *= max(0.72, min(0.95, 0.72 + co.awareness * 0.005))
        }
        let kept = EquipmentOutage.compute(co, bd, w).kept
        if kept < 1 && r.customers != 0 { r.customers *= kept; r.parts.append(("machines in repair", kept)) }
        r.potential = r.customers
        let consumers = CustomerMix.consumerShare(bd)
        if consumers != 1 { r.customers *= consumers; r.parts.append(("consumers", consumers)) }
        r.customers += r.realUnits
    }

    static func managerDrift(_ co: Company, _ bd: Trade, _ w: World) -> Double {
        guard co.managerID != nil, w.state.people[co.managerID!] != nil, co.status == .open, bd.family != "club" else { return 0 }
        let lastMeeting = co.value(CompanyKey.lastMeetingWeek).isNull ? -1e9 : co.num(CompanyKey.lastMeetingWeek)
        let started = co.value(CompanyKey.managerStartWeek).isNull ? Double(co.openedWeek ?? 0) : co.num(CompanyKey.managerStartWeek)
        let since = Double(w.week) - max(lastMeeting, started)
        let weeks = since - 8
        if weeks <= 0 { return 0 }
        return min(0.12, weeks * 0.005)
    }

    static func applyWaysToSell(_ r: inout DemandResult, _ co: Company, _ bd: Trade, _ w: World) {
        let ways = w.balance.salesWays[co.type] ?? []
        guard !ways.isEmpty || SalesChannel.takesContracts(co), co.status == .open, r.customers >= 0 else { return }
        let s = co.value(CompanyKey.salesWays)
        let on = s["on"]
        let d0 = r.customers
        var f = 1.0
        func way(_ k: String) -> Balance.SalesWay? { ways.first { $0.kind == k } }
        if let p = way("platform"), on["platform"].bool {
            f *= 1 + (p.options["lift"] ?? 0.2)
        }
        if way("members") != nil, on["members"].bool {
            let dc = max(0.3, bd.normalDemand * (w.city(co)?.demand ?? 1))
            f *= 1 + min(0.2, s["mem"].double / (dc * 6 + 1))
        }
        if let pk = way("peak"), pk.peakMonths.contains(GameCalendar.month(week: w.week) + 1) { f *= 1 + (pk.options["b"] ?? 0.3) }
        if way("emergency") != nil, on["emergency"].bool { f *= 1.07 }
        let priceHold = min(1, SalesItems.demandFactor(co, bd, w))
        let referral = way("referral") != nil ? s["ref"].double * priceHold : 0
        let contracts = s["ct"].array.reduce(0) { $0 + $1["u"].double }
        let oneOffs = s["one"].array.filter { $0["w"].int == w.week }.reduce(0) { $0 + $1["u"].double }
        r.customers = d0 * f + referral
        r.realUnits = contracts + oneOffs
        r.parts.append(("sales33", d0 > 0 ? (r.customers + r.realUnits) / d0 : 1))
    }

    static func referenceStaffing(_ co: Company, _ bd: Trade, _ w: World) -> Double {
        let face = w.balance.customerFacingRoles
        let fr = bd.standardStaff.filter { face.contains($0.role) }
        if fr.isEmpty { return 0.5 * co.size + 0.5 * clamp(co.size, 0.2, 2.5) }
        let ownF = (bd.standardStaff.first.map { face.contains($0.role) } ?? false) ? bd.ownerFTE : 0
        let heads = fr.reduce(0) { $0 + $1.count } + ownF
        let away = Stores.plan(co, bd, w).staffIDs
        let have = Double(w.state.staff(of: co).filter { face.contains($0.role) && !away.contains($0.id) }.count)
            + (co.managerID != nil ? 0.5 : min(1, co.ownerHours / 40) * ownF)
        return 0.5 * co.size + 0.5 * clamp(have / max(1, heads), 0.2, 2.5)
    }

    static func affordability(_ co: Company, _ bd: Trade, _ w: World) -> Double {
        let bp = w.country(co).buyingPower
        if abs(bp - 1) < 0.005 { return 1 }
        let tk = max(1, bd.ticket * bd.ticketMultiplier)
        let dear = clamp(log10(tk / 150) / 2.5, 0, 1)
        var ex = (0.2 + 0.9 * dear) * (1 - 0.6 * bd.audience) * clamp(Pricing.priceIndex(co, w), 0.7, 1.6)
        ex *= 1 - 0.15 * clamp((co.reputation - 50) / 50, 0, 1)
        return pow(bp, ex)
    }

    static func tradeCountryFit(_ co: Company, _ w: World) -> Double {
        guard let t = w.balance.tradeCountryFit.demand[co.type] else { return 1 }
        return t[co.countryCode] ?? t["_"] ?? 1
    }

    static func touristShare(_ co: Company, _ bd: Trade, _ w: World) -> Double {
        let trade = w.balance.tourismShareByTrade[co.type] ?? 0.03
        let visitors = CityMarket.visitorShare(country: w.country(co), city: w.city(co))
        return min(0.55, trade * (0.2 + 0.8 * visitors))
    }

    static func touristSeason(_ co: Company, _ w: World) -> Double {
        let table = w.balance.tourismSeasonByCountry[co.countryCode] ?? Array(repeating: 1, count: 12)
        var f = table[GameCalendar.month(week: w.week)]
        for e in w.state.rest[StateKey.weatherEvents]?["ev"].array ?? [] {
            let wk = Double(w.week)
            if e["cc"].string == co.countryCode && wk >= e["w0"].double && wk < e["end"].double && (e["city"].isNull || e["city"].string == co.cityID) { f *= e["f"].double }
        }
        return f
    }
}
