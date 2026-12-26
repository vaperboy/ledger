import Foundation
import GameCore
import Countries
import Employees
import Finance

public struct StoreForecast: Equatable, Sendable {
    public enum Year: String, CaseIterable, Sendable {
        case bad, normal, good
        var phase: String { self == .bad ? "recession" : self == .good ? "boom" : "steady" }
    }

    public struct Purchase: Equatable, Sendable {
        public var downPayment: Double
        public var monthly: Double
        public init(downPayment: Double, monthly: Double) {
            self.downPayment = downPayment
            self.monthly = monthly
        }
    }

    public static let months = 24
    static let weeksPerMonth = 52.0 / 12
    static let badYearTurnover = 3.0

    public var paidToOpen: Double
    public var fitOutWeeks: Int
    public var money: [Year: [Double]]

    public func balance(_ year: Year, month: Int) -> Double {
        guard let line = money[year], !line.isEmpty else { return -paidToOpen }
        return line[max(0, min(month, line.count - 1))]
    }

    public func monthsToMoneyBack(_ year: Year) -> Int? { money[year]?.indices.dropFirst().first { (money[year]?[$0] ?? -1) >= 0 } }

    public static func make(_ s: GameState, companyID: Int, site: StorePlans.Site, choices: StorePlans.Choices, purchase: Purchase? = nil, data: GameData, tables: MarketingTables) -> StoreForecast? {
        guard let co = s.company(companyID), let bd = data.catalog[co.type], CompanyWeek.sellsByDemand(bd), co.status == .open else { return nil }
        let costs = WeekEstimate.costs(s, companyID: companyID, data: data)
        var with = s
        let need = site.terms.deposit + site.terms.fitOut * 2 + (StorePlans.preparation(s, companyID: companyID, site: site, pace: choices.pace, data: data)?.machineCost ?? 0) * 2
        Payments.playerReceives(&with, need * 2, label: "Forecast", companyID: companyID)
        let cash = with.cash
        guard StorePlans.open(&with, companyID: companyID, site: site, choices: choices, data: data) == .ok else { return nil }
        let machines = cash - with.cash - site.terms.deposit
        let paid = machines + (purchase?.downPayment ?? site.terms.deposit)
        let place = purchase.map { ($0.monthly - site.terms.monthlyRent) * 12 / 52 } ?? 0
        let added = with.equipmentValue(of: companyID) - s.equipmentValue(of: companyID)
        let standing = place + max(0, added) * RentalUnits.upkeepRate / 52
        let weeks = Int(saturating: (Double(months) * weeksPerMonth).rounded(.up))
        let joined = Set(with.staff(of: co).map(\.id)).subtracting(s.staff(of: co).map(\.id))
        var money: [Year: [Double]] = [:]
        for year in Year.allCases {
            var a = s, b = with
            var total = -paid
            var line = [total]
            for k in 1...weeks {
                step(&a, companyID: companyID, year: year)
                step(&b, companyID: companyID, year: year)
                guard let base = WeekEstimate.result(a, companyID: companyID, costs: costs, data: data),
                      let more = WeekEstimate.result(b, companyID: companyID, costs: costs, data: data) else { return nil }
                total += more - base - standing - (year == .bad ? replacing(b, companyID: companyID, joined: joined, since: s.week, data: data) * badYearTurnover : 0)
                carryOn(&a, companyID: companyID, cash: s.cash, data: data, tables: tables)
                carryOn(&b, companyID: companyID, cash: s.cash, data: data, tables: tables)
                if line.count <= months, k == Int(saturating: (Double(line.count) * weeksPerMonth).rounded()) { line.append(total) }
            }
            money[year] = line
        }
        let fitOut = Stores.branches(with, businessID: companyID).first { $0.ref == site.listing.building }.map { Stores.readyWeek($0) - s.week } ?? 0
        return StoreForecast(paidToOpen: paid, fitOutWeeks: max(0, fitOut), money: money)
    }

    private static func replacing(_ s: GameState, companyID: Int, joined: Set<Int>, since: Int, data: GameData) -> Double {
        guard let co = s.company(companyID), let bd = data.catalog[co.type], s.week - since >= data.balance.replacementGuaranteeWeeks else { return 0 }
        let staff = s.staff(of: co)
        let lead = staff.contains { $0.role == "lead" }
        return staff.filter { joined.contains($0.id) }.reduce(0) { sum, m in
            guard let n = s.people[m.id] else { return sum }
            let market = Wages.market(role: m.role, company: co, state: s, data: data) * m.partTimeShare
            let odds = StaffWeek.quitOdds(family: bd.family, tradeID: co.type, staff: m, person: n, payGap: StaffRoutine.payGap(market: market, person: n, member: m),
                                          tenure: Double(s.week - since), week: s.week, hasHRManager: s.hasHeadOffice("hr"), hasTeamLead: lead)
            return sum + StaffRoutine.quitChance(odds: odds, company: co, member: m) * Hiring.recruitmentFee(monthlyWage: m.monthlyWage)
        }
    }

    private static func step(_ s: inout GameState, companyID: Int, year: Year) {
        s.week += 1
        s.economy.demand += EconomyPhases.drift(s.economy.demand, phase: year.phase)
        if var shared = s.rest[SharedEconomy.key]?.object {
            for (code, country) in shared {
                guard case .number(let demand) = country["demand"] else { continue }
                var next = country.object
                next["demand"] = .number(demand + EconomyPhases.drift(demand, phase: year.phase))
                shared[code] = .object(next)
            }
            s.rest[SharedEconomy.key] = .object(shared)
        }
        guard let i = s.companyIndex(companyID) else { return }
        s.companies[i].set(CompanyKey.modifiers, .array(s.companies[i].value(CompanyKey.modifiers).array.compactMap {
            var m = $0
            m["w"] = .number($0["w"].double - 1)
            return m["w"].double > 0 ? m : nil
        }))
        OwnerAttention.stamp(&s, companyID: companyID)
    }

    private static func carryOn(_ s: inout GameState, companyID: Int, cash: Double, data: GameData, tables: MarketingTables) {
        guard let i = s.companyIndex(companyID), let bd = data.catalog[s.companies[i].type] else { return }
        let w = World(state: s, data: data)
        let demand = DemandModel.compute(s.companies[i], bd, w).customers, capacity = CapacityModel.compute(s.companies[i], bd, w).capacity
        let units = WeekEstimate.sold(s.companies[i], bd, w)
        Payments.playerReceives(&s, cash - s.cash, label: "Forecast", companyID: companyID)
        Marketing.weekly(&s, companyIndex: i, bd, data: data, tables: tables, withLuck: false)
        CompanyWeek.standing(&s, i, bd, demand: demand, capacity: capacity, utilisation: capacity > 0 ? min(1, units / capacity) : 0, data: data)
        s.companies[i].set("unitsW", units)
        Satisfaction.wordOfMouth(&s, i, bd)
        Satisfaction.knownByUse(&s, i, bd, data: data)
        Satisfaction.buzzWeek(&s, i)
        Satisfaction.reachCap(&s, i, data: data)
    }
}

private extension GameState {
    func equipmentValue(of companyID: Int) -> Double {
        equipmentRecords(of: companyID).object.filter { $0.key != "fit" }.values.reduce(0) { $0 + $1["cost"].double }
    }
}
