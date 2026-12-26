import Foundation
import GameCore
import Businesses
import Countries
import Property
import Finance
import Employees

public struct CityAddition: Equatable, Sendable, Identifiable, Codable {
    public var id: Int
    public var placeID: String
    public var kind: String
    public var opensAt: Double?

    public init(id: Int, placeID: String, kind: String, opensAt: Double? = nil) {
        self.id = id
        self.placeID = placeID
        self.kind = kind
        self.opensAt = opensAt
    }

    public func isOpen(at now: Date = TrustedClock.now()) -> Bool {
        opensAt.map { now.timeIntervalSince1970 >= $0 } ?? true
    }
}

public struct CityStaffHeads: Equatable, Sendable {
    public var companyKey: String
    public var role: String
    public var heads: Int
}

public struct JobPressureLine: Equatable, Sendable, Identifiable {
    public var role: String
    public var title: String
    public var percent: Int
    public var id: String { role }
}

public struct CityJobCount: Equatable, Sendable {
    public var wanted: Int
    public var supply: Int
    public init(wanted: Int, supply: Int) { self.wanted = wanted; self.supply = supply }
}

public struct CityWagePoint: Equatable, Sendable {
    public var week: Int
    public var wage: Double
}

public struct CityJobRole: Equatable, Sendable {
    public var count: CityJobCount?
    public var percent: Int
    public var pricesPercent: Int
}

enum CityAdditions {
    static let key = "cityAdds"
    static let tram = "tram"
    static let park = "park"
    static let tramPassengers = 2000
    static let shopTaxKey = "cityShopTax"
    static let shopTaxPaidKey = "cityShopTaxPaid"
    static let townTaxKey = "townTax"
    static let countsKey = "cityJobCounts"
    static let shopTaxMostPermille = 80
    static let smallShopM2 = 200
    static let parkLift = 1.03
}

public struct TownShopTaxRead: Equatable, Sendable {
    public struct Row: Equatable, Sendable, Identifiable {
        public var companyID: Int
        public var shop: String
        public var town: String
        public var permille: Int
        public var id: Int { companyID }
    }

    public var thisYear: Double
    public var rows: [Row]
}

extension GameState {
    func cityAdditionList(_ town: String) -> [CityAddition] {
        guard case .object(let towns)? = rest[CityAdditions.key], let listed = towns[town]?.array else { return [] }
        return listed.map { CityAddition(id: $0["id"].int, placeID: $0["place"].string, kind: $0["kind"].string, opensAt: $0["from"].isNull ? nil : $0["from"].double) }
    }

    func cityStops(_ town: String, map: CityNeighbourhood) -> [CityTransportStop] {
        cityAdditionList(town).compactMap { added in
            guard added.kind == CityAdditions.tram, added.isOpen(), let spot = map.plan.spots[added.placeID] else { return nil }
            let half = spot.side * CityPlan.cell / 2
            return CityTransportStop(x: (spot.x + half) / CityPlan.cell, y: (spot.y + half) / CityPlan.cell, passengers: CityAdditions.tramPassengers)
        }
    }

    func cityParkLift(_ town: String, placeID: String, map: CityNeighbourhood, on found: Double) -> Double {
        let near = cityAdditionList(town).contains { $0.kind == CityAdditions.park && ($0.placeID == placeID || map.walkable(placeID, $0.placeID)) }
        return near ? min(CityFootfall.highest, found * CityAdditions.parkLift) : found
    }

    func hasTramStop(near placeID: String, view: CityTownView) -> Bool {
        guard let key = Self.cityKey(ofPlace: placeID) else { return false }
        return view.read.customerInputs(for: placeID, transportStops: cityStops(key, map: view.map), in: view.map)?.transportStops.isEmpty == false
    }
}

extension GameState {
    func cityShopPermille(_ town: String) -> Int {
        guard case .object(let towns)? = rest[CityAdditions.shopTaxKey] else { return 0 }
        return min(CityAdditions.shopTaxMostPermille, max(0, towns[town]?.int ?? 0))
    }

    func smallShopTown(_ company: Company, data: GameData) -> String? {
        guard Competition.isFootTraffic(premises(of: company).kind ?? ""), let record = premisesRecord(ofBusiness: company.id),
              let placeID = cityPlaceID(of: record.ref), let town = Self.cityKey(ofPlace: placeID) else { return nil }
        let parts = town.split(separator: ".").map(String.init)
        guard let city = data.countries[parts[0]]?.city(parts[1]),
              let place = CityLayout.place(id: placeID, city: CityProfile(countryCode: parts[0], city: city)),
              place.floorM2 > 0, place.floorM2 < CityAdditions.smallShopM2 else { return nil }
        return town
    }

    mutating func chargeCityShopTax(companyIndex i: Int, before: [String: Double], data: GameData) {
        guard rest[CityAdditions.shopTaxKey] != nil, let town = smallShopTown(companies[i], data: data) else { return }
        let profit = PeriodTotals.profit(companies[i].activity.total) - PeriodTotals.profit(before)
        let amount = (profit * Double(cityShopPermille(town)) / 1000).rounded()
        guard amount > 0 else { return }
        TaxBills.accrue(&self, amount)
        let year = GameCalendar.year(week: week)
        rest[CityAdditions.townTaxKey] = .object(["y": .number(Double(year)), "a": .number(townShopTaxThisYear + amount)])
        var paid: [String: JSONValue] = [:]
        if case .object(let held)? = rest[CityAdditions.shopTaxPaidKey] { paid = held }
        paid[String(companies[i].id)] = .object(["town": .string(town), "amount": .number(amount)])
        rest[CityAdditions.shopTaxPaidKey] = .object(paid)
    }

    var townShopTaxThisYear: Double {
        let held = rest[CityAdditions.townTaxKey] ?? .null
        return held["y"].int == GameCalendar.year(week: week) ? held["a"].double : 0
    }
}

public struct CityShopTaxPayment: Equatable, Sendable {
    public var companyID: Int
    public var town: String
    public var amount: Int
}

public extension GameEngine {
    func cityShopTaxPayments() -> [CityShopTaxPayment] {
        guard case .object(let held)? = state.rest[CityAdditions.shopTaxPaidKey] else { return [] }
        return held.compactMap { (key: String, value: JSONValue) -> CityShopTaxPayment? in
            guard let id = Int(key), state.company(id)?.status.isLive == true, !value["town"].string.isEmpty else { return nil }
            return CityShopTaxPayment(companyID: id, town: value["town"].string, amount: Int(value["amount"].double))
        }
        .sorted { $0.companyID < $1.companyID }
    }

    mutating func rememberCityShopTax(_ town: String, permille: Int) {
        var towns: [String: JSONValue] = [:]
        if case .object(let held)? = state.rest[CityAdditions.shopTaxKey] { towns = held }
        let next: JSONValue? = permille > 0 ? .number(Double(permille)) : nil
        guard towns[town] != next else { return }
        towns[town] = next
        let stored = towns
        update { s, _, _ in s.rest[CityAdditions.shopTaxKey] = stored.isEmpty ? nil : .object(stored) }
    }

    func cityShopPermille(_ town: String) -> Int { state.cityShopPermille(town) }

    var townShopTax: TownShopTaxRead {
        var rows: [TownShopTaxRead.Row] = []
        for co in state.companies where co.status.isLive {
            guard let town = state.smallShopTown(co, data: data) else { continue }
            let permille = state.cityShopPermille(town)
            guard permille > 0 else { continue }
            let parts = town.split(separator: ".").map(String.init)
            let name = data.countries[parts[0]]?.city(parts[1])?.name ?? town
            rows.append(TownShopTaxRead.Row(companyID: co.id, shop: co.name, town: name, permille: permille))
        }
        return TownShopTaxRead(thisYear: state.townShopTaxThisYear, rows: rows)
    }

    func cityAdditions(_ town: String) -> [CityAddition] { state.cityAdditionList(town) }

    mutating func rememberCityAdditions(_ town: String, additions: [CityAddition]) {
        guard additions != state.cityAdditionList(town) else { return }
        update { s, _, _ in
            var towns: [String: JSONValue] = [:]
            if case .object(let held)? = s.rest[CityAdditions.key] { towns = held }
            towns[town] = .array(additions.map { added -> JSONValue in
                var row: [String: JSONValue] = ["id": .number(Double(added.id)), "place": .string(added.placeID), "kind": .string(added.kind)]
                if let opens = added.opensAt { row["from"] = .number(opens) }
                return .object(row)
            })
            s.rest[CityAdditions.key] = .object(towns)
        }
    }

    mutating func rememberCityJobCounts(_ town: String, counts: [String: CityJobCount]) {
        var towns: [String: JSONValue] = [:]
        if case .object(let held)? = state.rest[CityAdditions.countsKey] { towns = held }
        let roles = counts.mapValues { JSONValue.object(["wanted": .number(Double($0.wanted)), "supply": .number(Double($0.supply))]) }
        let next: JSONValue? = roles.isEmpty ? nil : .object(roles)
        guard towns[town] != next else { return }
        towns[town] = next
        let stored = towns
        update { s, _, _ in s.rest[CityAdditions.countsKey] = stored.isEmpty ? nil : .object(stored) }
    }

    func cityJobRole(companyID: Int, role: String) -> CityJobRole? {
        guard let company = state.company(companyID) else { return nil }
        var count: CityJobCount?
        if case .object(let towns)? = state.rest[CityAdditions.countsKey], case .object(let roles)? = towns[JobMarket.townKey(company)],
           let held = roles[role] {
            count = CityJobCount(wanted: held["wanted"].int, supply: held["supply"].int)
        }
        let percent = Int(((JobMarket.demand(role: role, company: company, state: state) - 1) * 100).rounded())
        let rise = Wages.pricesAndDemand(country: company.countryCode, state: state)
        return CityJobRole(count: count, percent: max(0, percent), pricesPercent: Int(saturating: ((rise - 1) * 100).rounded()))
    }

    mutating func rememberCityJobMarket(_ town: String, factors: [String: Double]) {
        rememberCityJobHistory(town, factors: factors)
        var towns: [String: JSONValue] = [:]
        if case .object(let held)? = state.rest[JobMarket.demandKey] { towns = held }
        let dearer = factors.filter { $0.value > 1 }.mapValues { JSONValue.number($0) }
        let next: JSONValue? = dearer.isEmpty ? nil : .object(dearer)
        guard towns[town] != next else { return }
        towns[town] = next
        let stored = towns
        update { s, _, _ in s.rest[JobMarket.demandKey] = stored.isEmpty ? nil : .object(stored) }
    }

    private mutating func rememberCityJobHistory(_ town: String, factors: [String: Double]) {
        let week = state.week
        var towns = state.rest[JobMarket.historyKey]?.object ?? [:]
        var roles = towns[town]?.object ?? [:]
        var changed = false
        for role in Set(roles.keys).union(factors.filter { $0.value > 1 }.keys) {
            var points = roles[role]?.array ?? []
            let factor = max(1, factors[role] ?? 1)
            if points.last?.array.first?.int == week { continue }
            points.append(.array([.number(Double(week)), .number(factor)]))
            roles[role] = .array(Array(points.suffix(JobMarket.historyWeeks)))
            changed = true
        }
        guard changed else { return }
        towns[town] = .object(roles)
        let stored = towns
        update { s, _, _ in s.rest[JobMarket.historyKey] = .object(stored) }
    }

    func cityWageHistory(companyID: Int, role: String, wage: Double) -> [CityWagePoint] {
        guard wage > 0, let company = state.company(companyID) else { return [] }
        let base = wage / JobMarket.demand(role: role, company: company, state: state)
        let held = state.rest[JobMarket.historyKey]?[JobMarket.townKey(company)][role].array ?? []
        var points = held.compactMap { entry -> CityWagePoint? in
            guard entry.array.count == 2 else { return nil }
            return CityWagePoint(week: entry.array[0].int, wage: base * min(JobMarket.wageMost, max(1, entry.array[1].double)))
        }.filter { $0.week < state.week }
        points.append(CityWagePoint(week: state.week, wage: wage))
        return points
    }

    @discardableResult
    mutating func waitAWeekToHire(companyID: Int, role: String) -> Bool {
        var done = false
        update { s, data, _ in done = JobAds.wait(&s, companyID: companyID, role: role, data: data) }
        return done
    }

    func waitsToHire(companyID: Int, role: String) -> Bool {
        state.company(companyID).map { JobAds.waits($0).contains { $0["role"].string == role } } ?? false
    }

    func cityStaffHeads() -> [CityStaffHeads] {
        state.companies.filter { $0.status.isLive }.flatMap { company -> [CityStaffHeads] in
            var heads: [String: Int] = [:]
            for member in state.staff(of: company) where !member.isOffSeason && !member.isManager {
                heads[member.role, default: 0] += 1
            }
            return heads.keys.sorted().map { CityStaffHeads(companyKey: "own.\(company.id)", role: $0, heads: heads[$0] ?? 0) }
        }
    }

    func jobPressure(companyID: Int) -> [JobPressureLine] {
        guard let company = state.company(companyID), case .object(let towns)? = state.rest[JobMarket.demandKey],
              case .object(let listed)? = towns[JobMarket.townKey(company)] else { return [] }
        let tables = World(state: state, data: data).catalog.tables.roles
        let hired = Set(state.staff(of: company).map(\.role))
        return listed.keys.sorted().compactMap { role in
            let percent = Int(((JobMarket.demand(role: role, company: company, state: state) - 1) * 100).rounded())
            return hired.contains(role) && percent > 0 ? JobPressureLine(role: role, title: tables[role]?.name ?? role, percent: percent) : nil
        }
    }
}
