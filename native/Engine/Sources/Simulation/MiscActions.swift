import Employees
import Foundation
import GameCore
import Countries
import Finance
import Businesses

public struct DiscountRead: Equatable, Sendable {
    public var options: [Int]
    public var percent: Int
    public var weeksLeft: Int
    public var raisedWeeksAgo: Int
}

public extension GameEngine {
    func discountRead(companyID: Int) -> DiscountRead? {
        guard let co = state.company(companyID), co.status == .open else { return nil }
        let options = PriceMoves.discountOptions(co.type)
        guard !options.isEmpty else { return nil }
        let percent = Int(saturating: (Pricing.discount(co, state.week) * 100).rounded())
        let end = co.value(CompanyKey.campaign)["end"].int
        return DiscountRead(options: options, percent: percent, weeksLeft: percent > 0 ? max(0, end - state.week) : 0,
                            raisedWeeksAgo: PriceMoves.raisedWeeksAgo(co, week: state.week, balance: data.balance))
    }

    @discardableResult
    mutating func startDiscount(companyID: Int, percent: Int, weeks: Int) -> SettingResult {
        var why: String?
        update { s, d, _ in why = PriceMoves.startCampaign(&s, companyID: companyID, percent: percent, weeks: weeks, data: d) }
        return why.map { .refused($0) } ?? .applied
    }

    enum RenameResult: Equatable, Sendable { case ok, tooShort, nameTaken, notEnoughCash, cooldown, unknown }

    func renameCheck(companyID: Int, to newName: String, skipCooldown: Bool = false) -> RenameResult {
        var trial = self
        return trial.renameCompany(companyID: companyID, to: newName, skipCooldown: skipCooldown)
    }
    static let renameCooldownWeeks = 26
    enum CloseResult: Equatable, Sendable { case ok, unknown, notOpen, restricted(String) }

    func renameCost(companyID: Int) -> Double {
        guard let co = state.company(companyID) else { return 0 }
        let cur = context.currency(co.countryCode, state)
        return jsRound((cur.scaledPrice(2500) + cur.scaledPrice(15000) * co.size) / 500) * 500
    }

    func renameCooldownLeft(companyID: Int) -> Int {
        guard let co = state.company(companyID), let last = co.value("nameLog").array.last else { return 0 }
        return max(0, last["w"].int + Self.renameCooldownWeeks - state.week)
    }

    @discardableResult mutating func renameCompany(companyID: Int, to newName: String, skipCooldown: Bool = false) -> RenameResult {
        let n = newName.trimmingCharacters(in: .whitespaces)
        var r = RenameResult.unknown
        let cost = renameCost(companyID: companyID)
        update { s, d, _ in
            guard let i = s.companyIndex(companyID) else { return }
            if !skipCooldown, let last = s.companies[i].value("nameLog").array.last, last["w"].int + Self.renameCooldownWeeks > s.week { r = .cooldown; return }
            if n.count < 2 || n == s.companies[i].name { r = .tooShort; return }
            if s.companies.contains(where: { $0.status.isLive && $0.id != companyID && $0.name.lowercased() == n.lowercased() }) { r = .nameTaken; return }
            guard Payments.companyPays(&s, companyID: companyID, amount: cost, category: "oth", label: "New name and signs") else { r = .notEnoughCash; return }
            let old = s.companies[i].name
            s.companies[i].name = n
            s.companies[i].awareness = jsRound(s.companies[i].awareness * d.balance.oneName.rebrandKeeps * 10) / 10
            var log = s.companies[i].value("nameLog").array ?? []
            log.append(.object(["w": .number(Double(s.week)), "from": .string(old)]))
            s.companies[i].set("nameLog", .array(log))
            s.note("\(old) is now called \(n).", companyID: companyID)
            r = .ok
        }
        return r
    }

    @discardableResult mutating func closeCompany(companyID: Int, weeks: Int, giveUpRent: Bool = false, pauseSubscriptions: Bool = false) -> CloseResult {
        var r = CloseResult.unknown
        update { s, _, _ in
            guard let i = s.companyIndex(companyID) else { return }
            guard s.companies[i].status == .open else { r = .notOpen; return }
            if let why = PublicRules.restriction(s, companyID: companyID, change: .close) { r = .restricted(why); return }
            let prem = s.premises(ofBusiness: companyID)
            if giveUpRent, prem.isRented {
                _ = Payments.companyPays(&s, companyID: companyID, amount: PremisesLease.exitCost(s, businessID: companyID), category: "rent", label: "Notice period")
                CompanySetup.returnDeposit(&s, companyID: companyID)
                s.releasePremises(ofBusiness: companyID)
            }
            s.companies[i].status = .closed
            s.companies[i].noteClosedByOwner()
            s.companies[i].set(CompanyKey.closedWeeksLeft, max(1, weeks)); s.companies[i].set("closeTot", max(1, weeks))
            s.companies[i].set("subPause", pauseSubscriptions)
            s.companies[i].set(CompanyKey.idle, 0)
            r = .ok
        }
        return r
    }

    @discardableResult mutating func reopenCompany(companyID: Int) -> CloseResult {
        var r = CloseResult.unknown
        update { s, _, _ in
            guard let i = s.companyIndex(companyID) else { return }
            guard s.companies[i].status == .closed else { r = .notOpen; return }
            if s.companies[i].closedReason == .authorities { r = .restricted("The authorities closed it. It opens by itself."); return }
            s.companies[i].status = .open
            s.companies[i].set(CompanyKey.closedWeeksLeft, 0); s.companies[i].set("subPause", false); s.companies[i].set(CompanyKey.idle, 0)
            r = .ok
        }
        return r
    }

    struct WindUpTerms: Equatable, Sendable {
        public var saleValue: Double
        public var loans: Double
        public var bills: Double
        public var debts: Double
        public var fromAccount: Double
        public var toOwner: Double
    }

    func windUpTerms(companyID: Int, keepingMachines: Bool = false) -> WindUpTerms? {
        guard let co = state.company(companyID), co.status.isLive else { return nil }
        return Self.windUpTerms(co, state, context, keepingMachines: keepingMachines)
    }

    private static func withoutOwnedBuildings(_ s: GameState, _ co: Company) -> GameState {
        var view = s
        view.idleOwnedBuildings(of: co.id)
        return view
    }

    func windUpEstimate(companyID: Int) -> Double { windUpTerms(companyID: companyID)?.toOwner ?? 0 }

    private static func windUpTerms(_ co: Company, _ state: GameState, _ ctx: FinanceContext, keepingMachines: Bool) -> WindUpTerms {
        let s = withoutOwnedBuildings(state, co)
        let kept: Double = keepingMachines ? s.keptMachineValue(of: co.id) : 0
        let lastDays: Double = jsRound(PeriodTotals.profit(DayAccrual.store(co).accrued))
        let sale: Double = max(0, CompanyFigures.assets(co, in: s) - kept) * 0.55 + max(0, lastDays)
        let loans = s.loans(onAssetsOf: co.id)
        let owedOnLoans: Double = loans.reduce(0.0) { $0 + $1.balance + Banking.accruedInterest(of: $1, state: s, context: ctx) }
        let bills: Double = CompanyFigures.billsOwed(co, bills: s.bills) + max(0, -lastDays)
        let debts = owedOnLoans + bills
        let fromAccount = jsRound(max(0, debts - sale))
        return WindUpTerms(saleValue: sale, loans: owedOnLoans, bills: bills, debts: debts, fromAccount: fromAccount, toOwner: max(0, sale - debts) * co.ownership / 100)
    }

    @discardableResult mutating func windUpCompany(companyID: Int, keepingMachines: Bool = false) -> Bool {
        var done = false
        update { s, _, ctx in
            guard let i = s.companyIndex(companyID), s.companies[i].status.isLive, Dismissal.closingRefusal(s, companyID: companyID) == nil else { return }
            let co = s.companies[i]
            let t = Self.windUpTerms(co, s, ctx, keepingMachines: keepingMachines)
            DayAccrual.close(&s, openDaysOf: i)
            var end = CompanyEnd(s, co, kind: .closed)
            end.bill = CompanyEnd.Bill(things: t.saleValue, loans: t.loans, bills: t.bills, others: t.fromAccount > 0 ? 0 : max(0, t.saleValue - t.debts - t.toOwner),
                                       paid: t.toOwner, fromAccount: t.fromAccount)
            s.idleOwnedBuildings(of: co.id)
            let interest = s.loans(onAssetsOf: co.id).reduce(0.0) { $0 + Banking.accruedInterest(of: $1, state: s, context: ctx) }
            if interest > 0 { Payments.book(&s, companyID: co.id, category: "int", amount: interest) }
            if t.fromAccount > 0 { Payments.companyPays(&s, companyID: co.id, amount: t.fromAccount, category: nil, label: "Debts repaid at closing") }
            for l in s.loans(onAssetsOf: co.id) { Banking.close(loanID: l.id, repaid: l.balance, state: &s) }
            s.bills.clear(business: co.id)
            if t.toOwner > 0 {
                Payments.playerReceives(&s, t.toOwner, label: "Liquidation of \(co.name)", companyID: co.id)
            }
            s.endContracts(ofBusiness: co.id)
            EquipmentMarket.endAllLeases(&s, companyIndex: i)
            if keepingMachines { s.keepMachines(of: co.id) }
            s.releaseEquipmentAndVehicles(of: co.id)
            s.removeMarketStock(ofBusiness: co.id)
            s.endLeasedBuildings(of: co.id)
            s.companies[i].status = .sold
            s.companies[i].end = end
            s.stats.companiesSold += 1
            for k in s.messages.indices where s.messages[k].companyID == co.id && s.messages[k].status == "open" { s.messages[k].set("status", "done") }
            s.note("\(co.name) is closed down, its things sold and its debts paid.", companyID: co.id)
            done = true
        }
        return done
    }

    @discardableResult
    mutating func hire(personID: Int, companyID: Int, monthlyWage: Double, terms: Hiring.Terms = Hiring.Terms()) -> Hiring.HireResult {
        var r = Hiring.HireResult.refused
        if let co = state.company(companyID), Workplaces.hireBlock(state, co, role: state.people[personID]?.role, data: data) != nil { return .refused }
        update { s, data, _ in r = Hiring.hire(personID, into: companyID, monthlyWage: monthlyWage, state: &s, data: data, terms: terms) }
        if r == .ok { notePayoff(.hire, companyID: companyID, wage: monthlyWage) }
        return r
    }
    func busyMonths(companyID: Int) -> [Int] { state.company(companyID).map { StaffTalks.busyMonths($0, data: data) } ?? [] }

    func marketWage(role: String, companyID: Int) -> Double { Wages.market(role: role, company: state.company(companyID), state: state, data: data) }

    func staffCityPay(companyID: Int, staffID: Int) -> Double? { StaffProfile.cityPay(state, companyID: companyID, staffID: staffID, data: data) }

    mutating func startTrialWeek(personID: Int, companyID: Int) -> [WorkLog.Observation]? {
        var r: [WorkLog.Observation]?
        update { s, data, _ in r = Hiring.trialWeek(personID, for: companyID, state: &s, data: data) }
        return r
    }
    var salesRoles: Set<String> { data.catalog.tables.salesRoles }

    func openComplaints(companyID: Int) -> [JSONValue] { state.company(companyID).map(Satisfaction.openComplaints) ?? [] }

    @discardableResult mutating func giveUpPremises(companyID: Int) -> Bool {
        var r = false
        update { s, d, _ in r = CompanySetup.giveUpPremises(&s, companyID: companyID, data: d) }
        return r
    }

    var pendingCelebrations: [Celebration] { Celebrations.pending(state) }
    func pendingAwards() -> [AwardInfo] {
        Celebrations.pending(state).map { AwardInfo(id: String($0.id), title: $0.title, detail: $0.detail, tier: $0.tier, artKey: $0.art) }
    }
    mutating func takeCelebrations() -> [Celebration] {
        var r: [Celebration] = []
        update { s, _, _ in r = Celebrations.take(&s) }
        return r
    }

    private mutating func setFlag(_ companyID: Int, _ key: String, _ on: Bool) {
        update { s, _, _ in
            guard let i = s.companyIndex(companyID) else { return }
            var f = s.companies[i].value(CompanyKey.flags)
            if f.isNull { f = .object([:]) }
            f[key] = .number(on ? 1 : 0)
            s.companies[i].set(CompanyKey.flags, f)
        }
    }
}
