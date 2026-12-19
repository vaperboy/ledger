import Foundation
import GameCore
@testable import Employees
@testable import Businesses
@testable import Simulation

struct ShopTending {
    var levers: String
    var busyWeeks = 0
    var staffCap = Int.max

    static let priceStep = 0.5
    static let priceRoom = -1.0...1.5
    static let adPaybackWeeks = 12
    static let adCashWeeks = 12.0
    static let busyShare = 1.2
    static let growRoom = 1.15
    static let settledWeeks = 52

    mutating func week(_ e: inout GameEngine) {
        guard let co = e.state.companies.first, co.status == .open, let bd = e.data.catalog[co.type] else { return }
        let lw = co.lastWeek
        busyWeeks = lw.capacity > 0 && lw.demand >= lw.capacity * Self.busyShare ? busyWeeks + 1 : 0
        if levers.contains("p") { Self.price(&e, co, bd) }
        if levers.contains("s") { Self.stock(&e, co, bd) }
        if levers.contains("h"), busyWeeks >= 2, e.state.staff(of: co).count < staffCap, Self.hire(&e, co, bd) { busyWeeks = 0 }
        if levers.contains("a"), e.state.week % 4 == 0 { Self.ads(&e, co) }
        if levers.contains("k"), e.state.week % 8 == 0 { Self.hours(&e, co, bd) }
    }

    static func pinDemand(_ e: inout GameEngine, share: Double) {
        e.update { s, data, _ in
            guard let bd = data.catalog[s.companies[0].type] else { return }
            let kept = s.companies[0].value(CompanyKey.modifiers).array.filter { $0["pin"].isNull }
            var solo = s.companies[0]
            var bare = s
            bare[staffAt: 0] = []
            solo.ownerHours = OwnerHours.steadyWeek
            let target = share * CapacityModel.compute(solo, bd, World(state: bare, data: data)).capacity
            var m = 1.0
            for _ in 0..<4 {
                s.companies[0].set(CompanyKey.modifiers, .array(kept + [.object(["k": .string("dem"), "m": .number(m), "w": .number(2), "pin": .bool(true)])]))
                let d = DemandModel.compute(s.companies[0], bd, World(state: s, data: data)).customers
                guard d > 0, target > 0 else { return }
                m *= target / d
            }
            s.companies[0].set(CompanyKey.modifiers, .array(kept + [.object(["k": .string("dem"), "m": .number(m), "w": .number(2), "pin": .bool(true)])]))
        }
    }

    static func contribution(_ e: GameEngine, _ co: Company, _ bd: Trade, level: Double) -> Double {
        var st = e.state
        SalesItems.setAllPrices(&st, companyID: co.id, multiplier: e.data.balance.priceMultiplier(level: level), data: e.data)
        var c = st.company(co.id)!
        let w = World(state: st, data: e.data)
        let rate = CompanyWeek.costRate(c, bd, w, state: st)
        func sold(_ c: Company) -> Double { min(DemandModel.compute(c, bd, w).customers, CapacityModel.compute(c, bd, w).capacity) }
        let first = sold(c)
        c.set(CompanyKey.referencePrice, .number(e.data.balance.priceMultiplier(level: level)))
        let later = sold(c)
        return (first + later) / 2 * Pricing.ticket(c, bd, w) * (1 - rate / Pricing.markup(c, bd, w))
    }

    static func price(_ e: inout GameEngine, _ co: Company, _ bd: Trade) {
        let now = contribution(e, co, bd, level: e.effectivePriceLevel(co))
        let options = [e.effectivePriceLevel(co) - priceStep, e.effectivePriceLevel(co) + priceStep].filter { priceRoom.contains($0) }
        guard let best = options.max(by: { contribution(e, co, bd, level: $0) < contribution(e, co, bd, level: $1) }),
              contribution(e, co, bd, level: best) > now * 1.02 else {
            _ = e.setAllPrices(companyID: co.id, multiplier: e.data.balance.priceMultiplier(level: e.effectivePriceLevel(co)))
            return
        }
        _ = e.setAllPrices(companyID: co.id, multiplier: e.data.balance.priceMultiplier(level: best))
    }

    static func stock(_ e: inout GameEngine, _ co: Company, _ bd: Trade) {
        guard bd.trait("stock") != nil, !Shelf.bakesDaily(bd) else { return }
        let last = co.value("dlast")
        let sold = last["u"].double, lost = last["lost"].double
        guard sold + lost > 0 else { return }
        let share = lost / (sold + lost)
        let now = StockHandling.level(co)
        let want = share > 0.03 ? 2 : share < 0.005 ? 1 : now
        guard want != now else { return }
        e.update { s, _, _ in if let i = s.companyIndex(co.id) { s.companies[i].set(CompanyKey.orderGenerosity, .number(Double(want))) } }
    }

    static func hire(_ e: inout GameEngine, _ co: Company, _ bd: Trade) -> Bool {
        guard (co.activityHistory.last?.profit ?? 0) > 0 else { return false }
        guard e.state.staff(of: co).allSatisfy({ StaffModel.rampFactor($0, week: e.state.week, person: e.state.people[$0.id]) >= 1 }) else { return false }
        let cap = CapacityModel.compute(co, bd, World(state: e.state, data: e.data))
        guard let neck = cap.bottleneck, neck.kind == .staff, neck.key.hasPrefix("role:") else { return false }
        var trial = e
        guard hireBest(&trial, companyID: co.id, role: String(neck.key.dropFirst(5))), var settled = trial.state.company(co.id) else { return false }
        var settledState = trial.state
        if let k = settledState.companyIndex(co.id) { settledState[staffAt: k] = settledState.staff(of: settled).map { var m = $0; m.hiredWeek -= settledWeeks; return m } }
        guard CapacityModel.compute(settled, bd, World(state: settledState, data: trial.data)).capacity >= cap.capacity * growRoom else { return false }
        e = trial
        return true
    }

    static func hireBest(_ e: inout GameEngine, companyID: Int, role: String) -> Bool {
        let cands = e.searchWorkers(companyID: companyID, role: role, mode: .ads)
        guard !cands.isEmpty else { return false }
        let p = Hiring.bestValue(cands)
        let post = HirePost.worker(role: role)
        guard var offer = e.hearTheirAsk(post: post, companyID: companyID, personID: p.id) else { return false }
        let staff = e.state.staff(ofBusiness: companyID).count ?? 0
        for _ in 0..<4 {
            switch e.hireOffer(post: post, companyID: companyID, personID: p.id, monthlyWage: offer) {
            case .countered(let a, _): offer = a
            default: return (e.state.staff(ofBusiness: companyID).count ?? 0) > staff
            }
        }
        return (e.state.staff(ofBusiness: companyID).count ?? 0) > staff
    }

    static func ads(_ e: inout GameEngine, _ co: Company) {
        let w = World(state: e.state, data: e.data)
        let country = w.country(co), cur = w.currency(co)
        var best: (channel: String, budget: Double, net: Double)? = nil
        for (id, ch) in e.marketing.channels.sorted(by: { $0.key < $1.key }) where ch.offered(in: country) != nil {
            for budget in ch.budgets(in: cur).dropFirst() where e.state.cash > budget * adCashWeeks {
                guard let est = Marketing.estimate(co, channel: id, weeklyBudget: budget, state: e.state, data: e.data, tables: e.marketing),
                      est.netPerWeek > 0, let pay = est.paybackWeeks, pay <= adPaybackWeeks else { continue }
                if best == nil || est.netPerWeek > best!.net { best = (id, budget, est.netPerWeek) }
            }
        }
        for (id, m) in co.value(CompanyKey.marketing).object.sorted(by: { $0.key < $1.key }) where m["b"].double > 0 && id != best?.channel {
            _ = e.setCampaign(companyID: co.id, channel: id, weeklyBudget: 0)
        }
        if let best, co.value(CompanyKey.marketing)[best.channel]["b"].double != best.budget {
            _ = e.setCampaign(companyID: co.id, channel: best.channel, weeklyBudget: best.budget)
        }
    }

    static func hours(_ e: inout GameEngine, _ co: Company, _ bd: Trade) {
        guard let k = bd.knobs.first(where: { $0.id == "hrs" }), !k.isMulti else { return }
        let current = KnobChange.currentValue(co, k)
        func score(_ v: Int) -> Double? {
            guard let p = e.knobChangePreview(companyID: co.id, knob: k.id, option: v), p.waitingForLicence.isEmpty else { return nil }
            return p.margin.after.typical
        }
        guard let now = score(current) else { return }
        var best = current, bestScore = now
        for v in k.options.indices where v != current {
            if let sc = score(v), sc > bestScore { best = v; bestScore = sc }
        }
        if best != current, bestScore > now * 1.03 { _ = e.changeKnob(companyID: co.id, knob: k.id, option: best) }
    }
}
