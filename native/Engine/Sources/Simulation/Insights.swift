import Foundation
import GameCore
import Countries
import Finance
import Businesses

public struct Insight: Identifiable, Equatable, Sendable {
    public enum Tone: String, Sendable { case good, warn, bad, neutral }
    public var id: String
    public var symbol: String
    public var text: String
    public var tone: Tone

    public var section: String? {
        switch id {
        case "cap", "rivals", "repair": return "operations"
        case "slack", "mkt": return "marketing"
        case "wages": return "staff"
        case "rent", "bigpay", "margin": return "finances"
        case "setup": return "setup"
        case "prop", "vacancy", "cover", "worn", "carry": return "properties"
        case "regulator", "solvency", "claims", "products", "capital", "cbfacility", "hwm": return "book"
        default: return nil
        }
    }
}

public struct CompanyHealth: Equatable, Sendable {
    public var value = 0.0
    public var revenueTTM = 0.0
    public var profitTTM = 0.0
    public var debt = 0.0
    public var revenueGrowth: Double?
    public var capacityUse = 0.0
    public var demandCoverage = 0.0
    public var rating = 0.0
    public var health = BusinessHealth.fresh
    public var healthReason = ""
    public var weeklyCost = 0.0
    public var weeksOfCash = 0.0
    public var runwayWeeks: Double?
    public var cashLastsWeeks: Int? { CompanyFigures.runwayWithinYear(runwayWeeks) }
    public var servedLastWeek = 0.0
    public var capacityLastWeek = 0.0
    public var bottleneck: String?
    public var limitedBy: String?
    public var marginTTM: Double? { revenueTTM > 0 ? profitTTM / revenueTTM : nil }
    public var revenueSeries: [Double] = []
    public var profitSeries: [Double] = []
    public var cashSeries: [Double] = []
}

public extension GameEngine {
    func companyHealth(_ co: Company) -> CompanyHealth {
        var h = CompanyHealth()
        h.value = Valuation.companyValue(co, state: state, trades: data.catalog)
        let hist = co.activityHistory
        h.revenueTTM = hist.suffix(12).reduce(0) { $0 + $1.revenue }
        h.profitTTM = hist.suffix(12).reduce(0) { $0 + $1.profit }
        h.debt = CompanyFigures.debts(co, bills: state.bills)
        h.revenueSeries = hist.suffix(24).map { $0.revenue }
        h.profitSeries = hist.suffix(24).map { $0.profit }
        h.cashSeries = state.books.history.suffix(24).map { $0.cash }
        if hist.count >= 6 {
            let a = hist.suffix(3).reduce(0) { $0 + $1.revenue }, b = hist.suffix(6).prefix(3).reduce(0) { $0 + $1.revenue }
            if b > homeCurrency.scaledPrice(1000) { h.revenueGrowth = a / b - 1 }
        }
        let lw = co.lastWeek
        if co.hasLastWeek {
            h.capacityUse = lw.capacity > 0 ? lw.units / lw.capacity : 0
            h.demandCoverage = lw.capacity > 0 ? lw.demand / lw.capacity : 0
        }
        h.rating = Pricing.rating(co)
        h.weeklyCost = weeklyCost(co)
        h.weeksOfCash = CompanyFigures.weeksOfCash(cash: state.cash, weeklyCost: h.weeklyCost)
        let recent = hist.suffix(3)
        let monthlyProfit = recent.isEmpty ? 0 : recent.reduce(0) { $0 + $1.profit } / Double(recent.count)
        h.runwayWeeks = CompanyFigures.runwayWeeks(cash: state.cash, weeklyLoss: -monthlyProfit * 12 / 52)
        if co.hasLastWeek { h.servedLastWeek = lw.units; h.capacityLastWeek = lw.capacity }
        if co.status == .open, let bd = data.catalog[co.type], !SpecialFamilies.handles(bd) {
            h.bottleneck = weakestLink(co, bd)
            h.limitedBy = salesLimit(co).name
        }
        let reading = BusinessHealth.reading(isOpen: co.status == .open, months: hist.count, periods: CashWatch.recentResults(state, company: co), year: CashWatch.yearResults(co))
        h.health = reading.health
        h.healthReason = reading.reason
        if co.status == .open, h.health == .healthy || h.health == .thriving, lastThirtyDays(co).estimatedProfit < 0 {
            h.health = .tight
            h.healthReason = "It lost money over the last 30 days."
        }
        return h
    }

    private func weeklyCost(_ co: Company) -> Double { context.weeklyCost(co, state) }

    private func weakestLink(_ co: Company, _ bd: Trade) -> String? {
        let lw = co.lastWeek
        let then: String = lw.bottleneck
        if lw.capacity == 0 || !lw.outage.isEmpty, !then.isEmpty { return then }
        return CapacityModel.compute(co, bd, World(state: state, data: data)).bottleneck?.label
    }

    func salesLimit(_ co: Company) -> SalesLimit {
        let reading: SalesLimit = weekLimit(co)
        let away: Int = LivingWorld.turnedAwayLastDay(state, data, companyID: co.id)
        guard away > 0, reading.kind != .stopped, reading.kind != .capacity else { return reading }
        let who: String = "\(NumberStyle.home.whole(away)) \(away == 1 ? "customer was" : "customers were") turned away on the last day. "
        return SalesLimit(kind: reading.kind == .unknown ? .held : reading.kind, name: "Busy hour", text: who + whatHelps(co))
    }

    private func whatHelps(_ co: Company) -> String {
        if Int(saturating: co.value("dlast")["so"].double) > 0 { return "More stock would help." }
        if state.staff(of: co).isEmpty { return "Someone hired for the busy hour would help." }
        return "More staff at the busy hour or more equipment would help."
    }

    private func weekLimit(_ co: Company) -> SalesLimit {
        let lw = co.lastWeek
        let waiting = SalesLimit(kind: .unknown, name: nil, text: "Shows after the first trading week")
        guard co.status == .open, co.hasLastWeek, let bd = data.catalog[co.type] else { return waiting }
        let ownModel: Bool = SpecialFamilies.handles(bd)
        switch SalesLimit.reading(units: lw.units, demand: lw.demand, capacity: lw.capacity) {
        case .unknown:
            return waiting
        case .stopped:
            let why: String? = ownModel ? nil : weakestLink(co, bd)
            let reason: String = why.map { (t: String) -> String in t.prefix(1).lowercased() + t.dropFirst() } ?? "staff or equipment is missing"
            return SalesLimit(kind: .stopped, name: why, text: "Served no one last week: " + reason)
        case .capacity:
            let weak: String? = ownModel ? nil : weakestLink(co, bd)
            let short: String = weak.map { (t: String) -> String in " Short of: " + t.prefix(1).lowercased() + t.dropFirst() + "." } ?? ""
            return SalesLimit(kind: .capacity, name: weak ?? "Capacity", text: "Full: people are turned away." + short)
        case .demand:
            let today: CustomerHours? = LivingWorld.customerHours(state, data, companyID: co.id)
            if Int(saturating: co.value(CompanyKey.lastDayLog)["so"].double) > 0 {
                let why = heldBack(co, bd)
                return SalesLimit(kind: .held, name: why.name, text: why.text)
            }
            if let lost = today?.soldOut, lost > 0 {
                return SalesLimit(kind: .held, name: "Stock", text: "Sold out: \(Figures.counted(lost, "customer", "customers")) went home without buying")
            }
            if let away = today?.turnedAway, away > 0 {
                return SalesLimit(kind: .demand, name: "Demand", text: "Busy hours are full; other hours have room.")
            }
            return SalesLimit(kind: .demand, name: "Demand", text: "Room for more customers.")
        case .held:
            let why = heldBack(co, bd)
            return SalesLimit(kind: .held, name: why.name, text: why.text)
        }
    }

    private func heldBack(_ co: Company, _ bd: Trade) -> (name: String, text: String) {
        let soldOut = Int(saturating: co.value("dlast")["so"].double)
        if soldOut > 0 { return ("Stock", "Sold out on \(soldOut) day\(soldOut == 1 ? "" : "s") last week: the shelves ran empty") }
        if bd.hasTrait("sub") { return ("Members", "Members join over time: the place is still filling up") }
        if GoodsFlow.plan(co) != nil, GoodsFlow.lastFill(co) < 0.5 { return ("Stock", "Stock ran short: there was too little to sell") }
        return ("Sales", "Some people came but did not buy")
    }

    func insights(for co: Company, limit: Int = 4) -> [Insight] {
        var out: [Insight] = []
        let cur = currency(for: co)
        let lw = co.lastWeek
        let w = World(state: state, data: data)
        if co.status == .setup {
            let missing = openingChecklist(companyID: co.id).filter { !$0.isDone }
            out.append(Insight(id: "setup", symbol: "checklist", text: missing.isEmpty ? "Everything is ready; the company opens as soon as the first stock can be paid for." : "Not open yet: \(missing.prefix(3).map { $0.title }.joined(separator: ", ")) still to do.", tone: .warn))
        }
        let special = data.catalog[co.type].map { SpecialFamilies.handles($0) } ?? false
        if special { out += specialInsights(for: co) }
        if co.status == .open, co.hasLastWeek, !special {
            let cap = lw.capacity, D = lw.demand, util = lw.utilization
            if !lw.outage.isEmpty { out.append(Insight(id: "repair", symbol: "wrench.and.screwdriver", text: lw.outage, tone: .warn)) }
            if cap > 0, D > cap * 1.12, util > 0.93 { out.append(Insight(id: "cap", symbol: "gauge.with.dots.needle.100percent", text: "Full: about \(Int(saturating: jsRound(D - cap))) people a week are turned away. More staff or equipment would help.", tone: .warn)) }
            else if cap > 0, util < 0.5 {
                let limit = salesLimit(co)
                let used = "Only \(Figures.percent(util, decimals: 0)) of your room is used. "
                if LivingWorld.turnedAwayLastDay(state, data, companyID: co.id) > 0 { out.append(Insight(id: "slack", symbol: "person.3", text: limit.text, tone: .warn)) }
                else if limit.kind == .held { out.append(Insight(id: "slack", symbol: "person.3", text: used + limit.text + ".", tone: .warn)) }
                else { out.append(Insight(id: "slack", symbol: "person.3", text: used + "Room for more customers. Price and adverts matter more than hiring.", tone: .neutral)) }
            }
        }
        let rev = co.activity.month["rev"] ?? 0, wages = co.activity.month["wages"] ?? 0, rent = co.activity.month["rent"] ?? 0
        if rev > 0, wages / rev > 0.55 { out.append(Insight(id: "wages", symbol: "banknote", text: "Wages are \(Figures.percent(wages / rev, decimals: 0)) of this month's revenue, which leaves little for profit.", tone: .warn)) }
        if rev > 0, rent / rev > 0.2 { out.append(Insight(id: "rent", symbol: "building", text: "Rent takes \(Figures.percent(rent / rev, decimals: 0)) of revenue this month.", tone: .warn)) }
        let hist = co.activityHistory
        if let g = companyHealth(co).revenueGrowth, abs(g) > 0.08 {
            out.append(Insight(id: "growth", symbol: g > 0 ? "chart.line.uptrend.xyaxis" : "chart.line.downtrend.xyaxis", text: "Revenue is \(g > 0 ? "up" : "down") \(Figures.percent(abs(g), decimals: 0)) on the previous three months.", tone: g > 0 ? .good : .warn))
        }
        if let bd = data.catalog[co.type], co.status == .open, !special {
            let rival = Competition.rivalFactor(co, w)
            if rival < 0.8 { out.append(Insight(id: "rivals", symbol: "person.2", text: "Competitors are taking about \(Figures.percent((1 - rival), decimals: 0)) of the customers you would otherwise have. Their prices and number matter here.", tone: .warn)) }
            _ = bd
        }
        let open = co.value(CompanyKey.complaints).array.filter { $0["st"].string == "open" }.count
        if open > 0 { out.append(Insight(id: "compl", symbol: "text.bubble", text: "\(open) customer complaint\(open == 1 ? "" : "s") waiting. Unanswered ones turn into bad reviews.", tone: .bad)) }
        if co.value(CompanyKey.flags)["mktPausedWeek"].double >= Double(state.week - 4), co.value(CompanyKey.flags)["mktPausedWeek"].double > 0 {
            out.append(Insight(id: "mkt", symbol: "pause.circle", text: "Campaigns are paused because paying for them would break your cash reserve.", tone: .warn))
        }
        if hist.count >= 6 {
            let a = Array(hist.suffix(3)), b = Array(hist.suffix(6).prefix(3))
            let ra = a.reduce(0) { $0 + $1.revenue }, rb = b.reduce(0) { $0 + $1.revenue }
            let ma = ra > 0 ? a.reduce(0) { $0 + $1.profit } / ra : 0, mb = rb > 0 ? b.reduce(0) { $0 + $1.profit } / rb : 0
            if ra > rb * 1.05, mb - ma > 0.04 {
                out.append(Insight(id: "margin", symbol: "arrow.down.forward.and.arrow.up.backward", text: "Revenue is growing, but the profit margin fell from \(Figures.percent(mb, decimals: 0)) to \(Figures.percent(ma, decimals: 0)): costs are rising faster than sales.", tone: .warn))
            }
        }
        if co.status.isLive, let big = financeOverview(companyID: co.id).upcoming.filter({ $0.daysAway <= 31 && $0.essential }).max(by: { $0.amount < $1.amount }),
           big.amount > max(0, state.cash) * 0.6, big.amount > weeklyCost(co) {
            out.append(Insight(id: "bigpay", symbol: "calendar.badge.exclamationmark", text: "\(big.title) of \(cur.amount(big.amount)) is due \(big.daysAway <= 0 ? "today" : "in \(big.daysAway) days"); the account holds \(cur.amount(max(0, state.cash))).", tone: big.amount > state.cash ? .bad : .warn))
        }
        out += rentalFinanceInsights(for: co)
        out += projectInsights(for: co)
        if out.isEmpty, co.status == .open { out.append(Insight(id: "ok", symbol: "checkmark.seal", text: "Nothing unusual. The business is running as expected.", tone: .good)) }
        let order: [Insight.Tone: Int] = [.bad: 0, .warn: 1, .neutral: 2, .good: 3]
        return Array(out.sorted { (order[$0.tone] ?? 9) < (order[$1.tone] ?? 9) }.prefix(limit))
    }
}

public struct SalesLimit: Equatable, Sendable {
    public enum Kind: String, Sendable { case unknown, demand, capacity, stopped, held }
    public var kind: Kind
    public var name: String?
    public var text: String

    static let usedShare = 0.85
    static let servedShare = 0.7

    public static func reading(units: Double, demand: Double, capacity: Double) -> Kind {
        if capacity <= 0 { return demand > 0 ? .stopped : .unknown }
        if demand > capacity { return units >= capacity * usedShare - 1 ? .capacity : .held }
        return units >= demand * servedShare - 2 ? .demand : .held
    }
}

public struct OperationsFigures: Equatable, Sendable {
    public struct Week: Equatable, Sendable, Identifiable {
        public var week: Int
        public var demand: Double
        public var capacity: Double
        public var served: Double
        public var id: Int { week }
        public var capacityUse: Double { capacity > 0 ? served / capacity : 0 }
    }
    public var capacityUse: Double?
    public var limit: SalesLimit
    public var profitPerWeek: Double?
    public var profitChangePerWeek: Double?
    public var weeks: [Week]
}

public extension GameEngine {
    func operationsFigures(companyID: Int) -> OperationsFigures? {
        guard let co = state.company(companyID) else { return nil }
        let lw = co.lastWeek
        let hist = co.activityHistory
        var f = OperationsFigures(capacityUse: nil, limit: salesLimit(co), profitPerWeek: nil, profitChangePerWeek: nil, weeks: [])
        if co.hasLastWeek, lw.capacity > 0 { f.capacityUse = lw.units / lw.capacity }
        if let last = hist.last {
            f.profitPerWeek = last.profit / 4.33
            if hist.count >= 2 { f.profitChangePerWeek = (last.profit - hist[hist.count - 2].profit) / 4.33 }
        }
        f.weeks = co.value(CompanyKey.weekHistory).array.map { (j: JSONValue) -> OperationsFigures.Week in
            let served: Double = j["u"].isNull ? min(j["D"].double, j["cap"].double) : j["u"].double
            return OperationsFigures.Week(week: j["w"].int, demand: j["D"].double, capacity: j["cap"].double, served: served)
        }
        return f
    }
}
