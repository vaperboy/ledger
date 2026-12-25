import Foundation
import GameCore
import Countries
import Finance

public enum CoverKind: String, CaseIterable, Sendable {
    case fire, theft, injury, vehicles, claims, closed, cyber

    static let theftEvents: Set<String> = ["g_theft", "c_gear", "v_robbery", "r_shoplift", "r_robbery", "p_burglary_attempt", "p_theft_stock"]
    static let injuryEvents: Set<String> = ["t_injury"]
    static let vehicleEvents: Set<String> = ["l_accident"]

    public static func forEvent(_ id: String, category: String) -> CoverKind? {
        if theftEvents.contains(id) { return .theft }
        if injuryEvents.contains(id) { return .injury }
        if vehicleEvents.contains(id) { return .vehicles }
        switch category {
        case "prop": return .fire
        case "liab", "prof": return .claims
        case "cyber": return .cyber
        case "bi": return .closed
        default: return nil
        }
    }

    public var claimTitle: String {
        switch self {
        case .fire: return "Damage claim"
        case .theft: return "Theft claim"
        case .injury: return "Staff injury claim"
        case .vehicles: return "Vehicle claim"
        case .claims: return "Customer claim"
        case .closed: return "Lost income claim"
        case .cyber: return "Online attack claim"
        }
    }
}

public enum CoverLevel: Int, CaseIterable, Sendable {
    case half, full, extra

    public var share: Double {
        switch self {
        case .half: return 0.5
        case .full: return 1
        case .extra: return 1.5
        }
    }
}

public enum CoverResult: Equatable, Sendable { case done, removed, unknown, blocked }

public enum Cover {
    public static let records = "polNo"
    public static let renewalDays = 364
    public static let reminderDays = 14
    static let underInsuredBelow = 0.9
    static let historyWeeks = 104

    public static func isOn(_ co: Company, _ kind: CoverKind) -> Bool { co.value(CompanyKey.insurance)[kind.rawValue].bool }

    public static func held(_ co: Company) -> [CoverKind] { CoverKind.allCases.filter { isOn(co, $0) } }

    public static func record(_ co: Company, _ kind: CoverKind) -> JSONValue { co.value(records)[kind.rawValue] }

    static func family(_ co: Company, _ catalog: TradeCatalog) -> String { catalog[co.type]?.family ?? "" }

    static let shopfrontServices: Set<String> = ["laundry", "barber", "physio", "optician", "vet", "travel", "insbroker", "finbroker", "pets", "carrepair", "dental", "gamestudio", "security"]

    public static func offered(_ kind: CoverKind, _ co: Company, _ s: GameState, data: GameData) -> Bool {
        if isOn(co, kind) { return true }
        let family = family(co, data.catalog)
        switch kind {
        case .fire: return family != "fin"
        case .theft: return ["venue", "retail", "prod"].contains(family) || ["photo", "realdev"].contains(co.type) || (shopfrontServices.contains(co.type) && s.premises(of: co).hasPlace)
        case .injury: return !s.staff(of: co).isEmpty
        case .vehicles: return !s.vehicles(of: co.id).isEmpty
        case .claims: return !["logi", "club"].contains(family) && co.type != "power"
        case .closed: return ["venue", "retail", "prod"].contains(family) && !["foodtruck", "indoorski"].contains(co.type)
        case .cyber: return Cyber.online.contains(co.type) || Cyber.exposure(co, data.catalog[co.type]) >= 1.2
        }
    }

    static func rounded(_ value: Double) -> Double {
        guard value > 0 else { return 0 }
        let step = pow(10, floor(log10(value)) - 1)
        return (value / step).rounded() * step
    }

    public static func fullValue(_ co: Company, _ kind: CoverKind, _ w: World) -> Double {
        let currency = w.currency(co)
        let size = max(0.5, co.size)
        func floorAt(_ base: Double) -> Double { base * size }
        let equipment = CompanyFigures.equipmentBookValue(co, in: w.state)
        let yearRevenue = max(co.activity.year["rev"] ?? 0, co.lastWeek.revenue * 52)
        let value: Double
        switch kind {
        case .fire:
            let owned = w.state.locations(ofBusiness: co.id).filter { $0.owned }.reduce(0) { $0 + $1.value }
            value = max(floorAt(currency.scaledPrice(50_000)), equipment + co.inventory + owned, min(yearRevenue * 0.5, currency.scaledPrice(500_000)))
        case .theft: value = max(floorAt(currency.scaledPrice(20_000)), co.inventory + equipment * 0.25)
        case .injury: value = max(floorAt(currency.scaledPrice(50_000)), w.state.staff(of: co).reduce(0) { $0 + $1.monthlyWage * 12 } * 0.5)
        case .vehicles: value = max(floorAt(currency.scaledPrice(20_000)), w.state.vehicles(of: co.id).reduce(0) { $0 + $1["cost"].double })
        case .claims: value = max(floorAt(currency.scaledPrice(100_000)), yearRevenue * 0.05)
        case .closed: value = max(floorAt(currency.scaledPrice(20_000)), yearRevenue * 0.08)
        case .cyber: value = max(floorAt(currency.scaledPrice(50_000)), min(yearRevenue * 0.1, currency.scaledPrice(5_000_000)))
        }
        return rounded(value)
    }

    public static func amount(_ co: Company, _ kind: CoverKind, level: CoverLevel, _ w: World) -> Double {
        rounded(fullValue(co, kind, w) * level.share)
    }

    public static func level(_ co: Company, _ kind: CoverKind) -> CoverLevel {
        let stored = record(co, kind)["lv"]
        return stored.isNull ? .full : CoverLevel(rawValue: stored.int) ?? .full
    }

    public static func insuredAmount(_ co: Company, _ kind: CoverKind, _ w: World) -> Double {
        let stored = record(co, kind)["amt"].double
        return stored > 0 ? stored : amount(co, kind, level: level(co, kind), w)
    }

    public static func ownShare(_ amount: Double, _ currency: Currency) -> Double {
        jsRound(clamp(amount * 0.01, currency.scaledPrice(500), currency.scaledPrice(5_000)))
    }

    public static func payout(loss: Double, amount: Double, full: Double, own: Double) -> Double {
        let ratio = full <= 0 || amount >= full * underInsuredBelow ? 1 : amount / full
        return jsRound(max(0, min(amount, (loss - own) * ratio)))
    }

    static func claimsInHistory(_ s: GameState, companyID: Int, _ kind: CoverKind) -> Int {
        let from = Claims.today(s) - historyWeeks * 7
        return Claims.all(s).filter { $0.companyID == companyID && $0.product == kind.rawValue && $0.filed >= from }.count
    }

    static func equipmentCondition(_ co: Company, _ s: GameState) -> Double {
        let list = s.equipmentRecords(of: co.id).object.values.filter { $0["n"].double > 0 }
        let cost = list.reduce(0) { $0 + max(0, $1["cost"].double) }
        guard cost > 0 else { return 1 }
        return clamp(list.reduce(0) { $0 + max(0, $1["cost"].double) * ($1["cond"].isNull ? 1 : $1["cond"].double) } / cost, 0, 1)
    }

    static func cityFactor(_ co: Company, _ kind: CoverKind, _ countries: CountryBook) -> Double {
        guard let city = countries.city(co.cityID, preferring: co.countryCode)?.city else { return 1 }
        let spread = city.inequality - 0.33
        switch kind {
        case .theft: return clamp(1 + spread * 2, 0.8, 1.3)
        case .vehicles, .claims: return city.population >= 1_000 ? 1.1 : city.population < 200 ? 0.92 : 1
        case .fire, .injury, .closed, .cyber: return clamp(1 + spread * 0.5, 0.9, 1.1)
        }
    }

    static func areaFactor(_ co: Company, _ kind: CoverKind) -> Double {
        let held = co.value(CompanyKey.areaCover)
        switch kind {
        case .theft: return held["t"].isNull ? 1 : held["t"].double
        case .fire, .closed: return held["f"].isNull ? 1 : held["f"].double
        case .injury, .vehicles, .claims, .cyber: return 1
        }
    }

    public static func alarmsFitted(_ co: Company) -> Bool { co.value(CompanyKey.flags)["secure"].bool }

    public static func safetyFactor(_ co: Company, _ kind: CoverKind, _ s: GameState) -> Double {
        var factor = 1.0
        switch kind {
        case .fire:
            factor = (1 + (1 - equipmentCondition(co, s)) * 0.6) * (alarmsFitted(co) ? 0.9 : 1)
        case .theft: factor = alarmsFitted(co) ? 0.7 : 1
        case .injury: factor = 1 + (1 - equipmentCondition(co, s)) * 0.6
        case .claims: factor = clamp(1.3 - co.quality / 200, 0.8, 1.3)
        case .cyber:
            let status = Cyber.status(co)
            factor = (0.5 + 0.5 * Cyber.odds[min(3, max(0, status.level))]) * (status.backups ? 0.9 : 1)
        case .vehicles, .closed: break
        }
        return factor * (1 + 0.15 * Double(min(4, claimsInHistory(s, companyID: co.id, kind))))
    }

    static let tradeRisk: [CoverKind: [String: Double]] = [
        .fire: ["venue": 1.6, "retail": 1.8, "prod": 1.7, "project": 0.7, "logi": 0.8, "energy": 1.8, "svc": 0.9, "fin": 0.8],
        .theft: ["retail": 1.6, "venue": 1.2, "svc": 0.6, "fin": 0.5, "rent": 0.5],
        .injury: ["project": 2, "prod": 1.6, "logi": 1.5, "energy": 1.5, "venue": 1.1, "retail": 0.8, "svc": 0.6, "fin": 0.4],
        .claims: ["project": 0.4, "venue": 1.2, "prod": 1.1, "svc": 0.6, "retail": 0.25, "logi": 1],
    ]

    public static func risk(_ kind: CoverKind, family: String) -> Double { tradeRisk[kind]?[family] ?? 1 }

    public static func weeklyPrice(_ co: Company, _ kind: CoverKind, amount: Double, rate: Double, _ w: World) -> Double {
        let size = kind == .vehicles ? 1.0 : risk(kind, family: family(co, w.catalog))
        let raised = co.value(CompanyKey.flags)["riskUp"].bool ? 1.4 : 1
        let yearly = amount * rate * size * cityFactor(co, kind, w.countries) * safetyFactor(co, kind, w.state) * Advisers.premiumFactor(co) * raised * areaFactor(co, kind)
        return max(1, jsRound(yearly / 52))
    }

    public static func surcharge(_ co: Company, week: Int) -> Double {
        co.value(CompanyKey.flags)["premUntil"].double > Double(week) ? 1 + co.value(CompanyKey.flags)["premUp"].double : 1
    }

    public static func price(_ co: Company, _ kind: CoverKind, rate: Double, _ w: World) -> Double {
        let locked = record(co, kind)["p"]
        if isOn(co, kind), !locked.isNull { return locked.double }
        return weeklyPrice(co, kind, amount: insuredAmount(co, kind, w), rate: rate, w)
    }

    static func hasLoss(_ fx: JSONValue, _ key: String) -> Bool {
        if fx.isNull { return false }
        return fx[key].double != 0 || hasLoss(fx["gamble"]["ok"], key) || hasLoss(fx["gamble"]["bad"], key)
    }

    static func matter(_ m: Message, companyID: Int, _ kind: CoverKind) -> Bool {
        if m.actionID == WeatherEvents.prepareAction {
            return m.status == "open" && (kind == .fire || kind == .closed) && m.value("data")["cos"].array.contains { $0.int == companyID }
        }
        guard m.companyID == companyID else { return false }
        let unanswered = m.status == "done" && m.int("pick") == -1
        if m.actionID == "cy56r" || m.actionID == "cy56l" { return kind == .cyber && (m.status == "open" || (unanswered && !m.flag("cy56d"))) }
        if m.actionID == "sue16" { return kind == .claims && !m.value("data")["done"].bool && (m.status == "open" || unanswered || m.flag("auto")) }
        guard m.kind == "decision", m.status == "open" else { return false }
        let category = m.value("cat").string
        return m.options.contains { option in
            let fx = option["fx"]
            if hasLoss(fx, "loss"), CoverKind.forEvent(m.eventID, category: category) == kind { return true }
            if hasLoss(fx, "close"), kind == .closed { return true }
            return hasLoss(fx, "stock") && kind == .fire
        }
    }

    public static func openMatter(_ s: GameState, companyID: Int, _ kind: CoverKind) -> Bool {
        if s.messages.contains(where: { matter($0, companyID: companyID, kind) }) { return true }
        if kind == .claims, (s.rest["court16"]?.array ?? []).contains(where: { $0["co"].int == companyID }) { return true }
        let waiting = AftermathQueue.pending(s, companyID: companyID).map(\.kind)
        return (kind == .cyber && waiting.contains("breachclaim")) || (kind == .claims && waiting.contains("copycat"))
    }

    static func newNumber(_ s: GameState, companyID: Int, _ kind: CoverKind) -> String {
        var r = HashedRandom("\(s.seed):pol:\(companyID):\(kind.rawValue):\(s.week):\(s.day)")
        let digits: String = (0..<5).map { _ in String(Int(saturating: (r.next() * 10).rounded(.down))) }.joined()
        return "AT-" + String(GameCalendar.year(week: s.week)) + "-" + digits
    }

    public static func write(_ s: inout GameState, _ i: Int, _ kind: CoverKind, _ record: JSONValue?) {
        var all = s.companies[i].value(records).object
        all[kind.rawValue] = record
        s.companies[i].set(records, .object(all.filter { !$0.value.isNull }))
    }

    static func setOn(_ s: inout GameState, _ i: Int, _ kind: CoverKind, _ on: Bool) {
        var held = s.companies[i].value(CompanyKey.insurance).object
        held[kind.rawValue] = on ? 1 : nil
        s.companies[i].set(CompanyKey.insurance, .object(held))
    }

    static func charge(_ s: inout GameState, _ i: Int, _ amount: Double) {
        guard amount > 0 else { return }
        Payments.companyPays(&s, companyID: s.companies[i].id, amount: amount, category: "ins", label: "Insurance premium")
        Advisers.premiumsPaid(&s, i, total: amount)
    }

    @discardableResult
    public static func buy(_ s: inout GameState, companyID: Int, _ kind: CoverKind, level: CoverLevel = .full, rate: Double, data: GameData) -> CoverResult {
        guard let i = s.companyIndex(companyID), s.companies[i].status.isLive, offered(kind, s.companies[i], s, data: data) else { return .unknown }
        let wasOn = isOn(s.companies[i], kind)
        let current = World(state: s, data: data)
        let oldAmount = wasOn ? insuredAmount(s.companies[i], kind, current) : 0
        let newAmount = amount(s.companies[i], kind, level: level, current)
        if newAmount > oldAmount, openMatter(s, companyID: companyID, kind) { return .blocked }
        if s.companies[i].value(CompanyKey.insurer).isNull {
            s.companies[i].set(CompanyKey.insurer, .object(["id": .string("atlas"), "name": .string("Atlas Insurance"), "premM": .number(1.0), "payM": .number(0.95), "rating": .number(4.3)]))
        }
        let weekly = weeklyPrice(s.companies[i], kind, amount: newAmount, rate: rate, World(state: s, data: data))
        var next = record(s.companies[i], kind)
        let oldWeekly = next["p"].double
        if !wasOn || next.isNull {
            next = .object(["no": .string(newNumber(s, companyID: companyID, kind)), "w": .number(Double(s.week)), "d": .number(Double(s.day)),
                            "r": .number(Double(Claims.today(s) + renewalDays))])
        }
        next["lv"] = .number(Double(level.rawValue))
        next["amt"] = .number(newAmount)
        next["p"] = .number(weekly)
        if !wasOn { next["pd"] = .number(Double(s.week)) }
        setOn(&s, i, kind, true)
        write(&s, i, kind, next)
        let factor = surcharge(s.companies[i], week: s.week)
        if !wasOn { charge(&s, i, jsRound(weekly * factor)) } else if newAmount > oldAmount { charge(&s, i, jsRound(max(0, weekly - oldWeekly) * factor)) }
        return .done
    }

    @discardableResult
    public static func cancel(_ s: inout GameState, companyID: Int, _ kind: CoverKind) -> CoverResult {
        guard let i = s.companyIndex(companyID), isOn(s.companies[i], kind) else { return .unknown }
        setOn(&s, i, kind, false)
        write(&s, i, kind, nil)
        return .removed
    }

    public static func weeklyCharge(_ s: inout GameState, _ i: Int, rates: [CoverKind: Double], data: GameData) {
        let co = s.companies[i]
        let w = World(state: s, data: data)
        var total = 0.0
        for kind in held(co) where record(co, kind)["pd"].isNull || record(co, kind)["pd"].int != s.week {
            total += price(co, kind, rate: rates[kind] ?? 0, w)
        }
        charge(&s, i, jsRound(total * surcharge(co, week: s.week)))
    }

    @discardableResult
    public static func claim(_ s: inout GameState, companyID: Int, _ kind: CoverKind, damage: Double, title: String? = nil, book: String? = "loss", data: GameData) -> Double {
        guard damage > 0, damage.isFinite, let i = s.companyIndex(companyID), isOn(s.companies[i], kind) else { return 0 }
        let co = s.companies[i]
        let w = World(state: s, data: data)
        let amount = insuredAmount(co, kind, w)
        var full = fullValue(co, kind, w)
        if kind == .fire || kind == .theft { full = max(full, rounded(damage)) }
        let due = payout(loss: damage, amount: amount, full: full, own: ownShare(amount, w.currency(co)))
        guard due > 0 else { return 0 }
        var h = HashedRandom("\(s.seed):cover:\(s.week):\(s.day):\(companyID):\(kind.rawValue):\(damage)")
        var paid = due
        if h.next() < 1 - Advisers.payoutReliability(co) {
            paid = jsRound(due * (0.3 + 0.4 * h.next()))
            s.note("Your insurer will pay only part of the claim at \(co.name).", tone: "bad", companyID: co.id)
        }
        return Claims.file(&s, ClaimDraft(companyID: companyID, product: kind.rawValue, title: title ?? kind.claimTitle, place: co.name, damage: damage, approved: paid,
                                          insured: amount, reliability: Advisers.payoutReliability(co), book: book,
                                          ownFirm: Advisers.ownInsurerFirm(s, co), reducedByInsurer: paid < due))
    }

    public static func fitAlarmsCost(_ co: Company, _ currency: Currency) -> Double {
        jsRound(currency.scaledPrice(2_500) * max(1, pow(max(0.5, co.size), 0.7)))
    }

    @discardableResult
    public static func fitAlarms(_ s: inout GameState, companyID: Int, data: GameData) -> CoverResult {
        guard let i = s.companyIndex(companyID), s.companies[i].status.isLive, !alarmsFitted(s.companies[i]) else { return .unknown }
        let cost = fitAlarmsCost(s.companies[i], World(state: s, data: data).currency(s.companies[i]))
        if s.cash < cost { return .blocked }
        Payments.companyPays(&s, companyID: companyID, amount: cost, category: "oth", label: "Alarm system")
        var flags = s.companies[i].value(CompanyKey.flags); flags["secure"] = 1; s.companies[i].set(CompanyKey.flags, flags)
        return .done
    }
}
