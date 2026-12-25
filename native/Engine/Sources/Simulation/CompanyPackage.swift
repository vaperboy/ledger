import Foundation
import GameCore
import Countries
import Finance
import Businesses

public struct CompanyWorthParts: Equatable, Sendable {
    public var earnings: Double
    public var assets: Double
    public var debts: Double
    public var value: Double { max(0, jsRound(assets + earnings - debts)) }

    public init(earnings: Double, assets: Double, debts: Double) {
        self.earnings = earnings
        self.assets = assets
        self.debts = debts
    }
}

enum CompanyPackage {
    static let version = 1
    static let boughtDayKey = "boughtDay"
    static let resaleDays = 14

    static let profitMultiple = 2.5

    static func worth(_ s: GameState, companyID: Int, data: GameData) -> CompanyWorthParts? {
        guard let company = s.company(companyID), company.status.isLive else { return nil }
        let parts = Valuation.parts(company, state: s, trades: data.catalog)
        let earnings = min(parts.earnings, max(0, Valuation.tradingProfit(company, week: s.week)) * profitMultiple)
        return CompanyWorthParts(earnings: jsRound(max(0, earnings)), assets: jsRound(max(0, parts.assets)), debts: jsRound(max(0, parts.debts)))
    }

    static func export(_ s: GameState, companyID: Int, data: GameData) -> JSONValue? {
        guard let i = s.companyIndex(companyID) else { return nil }
        var company = s.companies[i]
        if let held = company.heldFrom { company.status = held }
        company.heldFrom = nil
        guard company.status.isLive else { return nil }
        let records: [HoldingRecord] = companyRecords(s, companyID: companyID)
        let refs = Set(records.map(\.ref))
        var people: [String: JSONValue] = [:]
        for r in records where r.ref.kind == .employmentContract {
            if let person = s.people[r.ref.id] { people[String(r.ref.id)] = .object(person.raw) }
        }
        let loans = s.loans(onAssetsOf: companyID)
        let bills: [JSONValue] = s.bills.owed(by: companyID).sorted { $0.key < $1.key }.map { .object(["k": .string($0.key), "a": .number($0.value)]) }
        let leases: [JSONValue] = s.leases.filter { refs.contains($0.building) && $0.tenant == s.playerOwner }.compactMap { JSONValue(encoding: $0) }
        let lux: [JSONValue] = (s.rest[StateKey.luxury]?.array ?? []).filter { $0["co"].int == companyID }
        guard let parts = worth({ var v = s; v.companies[i] = company; return v }(), companyID: companyID, data: data) else { return nil }
        return .object([
            "v": .number(Double(version)),
            "company": .object(company.raw),
            "records": .array(records.map { record($0, in: s) }),
            "people": .object(people),
            "loans": .array(loans.map { .object($0.raw) }),
            "bills": .array(bills),
            "wage": .number(s.bills.wageShortfalls[companyID] ?? 0),
            "recv": .array(s.bills.receivables(of: companyID).map { .object($0.raw) }),
            "invoices": .array(s.bills.invoices.filter { $0["biz"].int == companyID }),
            "luxury": .array(lux),
            "leases": .array(leases),
            "contracts": .array(s.openContracts(ofBusiness: companyID).compactMap { JSONValue(encoding: $0) }),
            "supply": .array(SupplierBook.packed(s, companyID: companyID)),
            "day": .number(Double(s.contractDay)),
            "week": .number(Double(s.week)),
            "debts": .number(parts.debts),
        ])
    }

    static func companyRecords(_ s: GameState, companyID: Int) -> [HoldingRecord] {
        let used = s.holdings.used(by: companyID).filter { $0.owner == s.playerOwner || $0.ref.kind == .building }
        let refs = Set(used.map(\.ref))
        let stock = s.holdings.held(by: s.playerOwner, kind: .stockLot)
            .filter { $0.detail[MarketStockDetail.business]?.int == companyID && !refs.contains($0.ref) }
        return (used + stock).sorted { ($0.ref.kind.rawValue, $0.ref.id) < ($1.ref.kind.rawValue, $1.ref.id) }
    }

    private static func record(_ r: HoldingRecord, in s: GameState) -> JSONValue {
        let own = r.owner == s.playerOwner
        var row: [String: JSONValue] = ["k": .string(r.ref.kind.rawValue), "id": .number(Double(r.ref.id)), "own": .bool(own), "used": .bool(r.usedBy != nil), "d": .object(r.detail)]
        if !own { row["o"] = JSONValue(encoding: r.owner) }
        if r.ref.kind == .stockLot {
            row["good"] = .string(r.detail[MarketStockDetail.good]?.string ?? "")
            row["qty"] = .number(max(0, (r.detail[MarketStockDetail.quantity]?.double ?? 0).rounded(.down)))
        }
        return .object(row)
    }

    static func remove(_ s: inout GameState, companyIndex i: Int) {
        let co = s.companies[i]
        let records = companyRecords(s, companyID: co.id)
        let refs = Set(records.map(\.ref))
        let loanIDs = Set(s.loans(onAssetsOf: co.id).map(\.id))
        s.loans.removeAll { loanIDs.contains($0.id) }
        let owner = s.playerOwner
        s.leases.removeAll { refs.contains($0.building) && $0.tenant == owner }
        for r in records {
            if r.ref.kind == .employmentContract, var person = s.people[r.ref.id] { person.employerID = 0; s.people[r.ref.id] = person }
            if r.owner == s.playerOwner { _ = try? s.holdings.remove(r.ref) } else { try? s.holdings.unassign(r.ref) }
        }
        for kind in s.bills.owed(by: co.id).keys { s.bills.set(kind, by: co.id, 0) }
        s.bills.wageShortfalls[co.id] = nil
        s.bills.setReceivables([], of: co.id)
        s.bills.invoices.removeAll { $0["biz"].int == co.id }
        if let lux = s.rest[StateKey.luxury]?.array { s.rest[StateKey.luxury] = .array(lux.filter { $0["co"].int != co.id }) }
        s.clearEquipmentLines(of: co.id)
        let contracts = Set(s.paymentContracts.filter { $0.isOpen && ($0.companyID == co.id || $0.assets.contains(where: refs.contains)) }.map(\.id))
        if !contracts.isEmpty { s.paymentContracts = s.paymentContracts.filter { !contracts.contains($0.id) } }
        SupplierBook.removeAll(&s, companyID: co.id)
        s.companies[i].heldFrom = nil
        s.companies[i].status = .sold
        for k in s.messages.indices where s.messages[k].companyID == co.id && s.messages[k].status == "open" { s.messages[k].set("status", "done") }
    }

    static func add(_ s: inout GameState, package: JSONValue, keepTeam: Bool = false) -> Int? {
        let raw = package["company"].object
        guard package["v"].int == version, !raw.isEmpty else { return nil }
        var company = Company(raw: raw)
        let oldID = company.id
        let newID = s.makeID()
        company.id = newID
        company.ownership = 100
        company.heldFrom = nil
        company.raw["jv"] = nil
        company.set(boughtDayKey, .number(Double(s.week * 7 + s.day)))
        var accrual = DayAccrual.store(company)
        accrual.accrued = [:]
        accrual.accruedInterest = 0
        company.set(DayAccrual.key, accrual.json)
        var assets: [Int: Int] = [:]
        var refs: [AssetRef: AssetRef] = [:]
        var people: [Int: Int] = [:]
        for row in package["records"].array {
            guard let kind = AssetKind(rawValue: row["k"].string) else { return nil }
            let old = row["id"].int
            var id = assets[old] ?? s.makeID()
            while s.holdings.contains(AssetRef(kind: kind, id: id)) || (kind == .employmentContract && s.people[id] != nil) { id = s.makeID() }
            assets[old] = id
            refs[AssetRef(kind: kind, id: old)] = AssetRef(kind: kind, id: id)
            if kind == .employmentContract { people[old] = id }
        }
        for row in package["records"].array {
            guard let kind = AssetKind(rawValue: row["k"].string), let ref = refs[AssetRef(kind: kind, id: row["id"].int)] else { return nil }
            var detail = row["d"].object
            if detail["id"] != nil { detail["id"] = .number(Double(ref.id)) }
            if kind == .stockLot, detail[MarketStockDetail.business] != nil { detail[MarketStockDetail.business] = .number(Double(newID)) }
            let own = row["own"] == .bool(true)
            guard let owner: OwnerRef = own ? s.playerOwner : row["o"].decoded(as: OwnerRef.self) else { return nil }
            let used: Int? = row["used"] == .bool(true) ? newID : nil
            guard (try? s.holdings.add(HoldingRecord(ref: ref, owner: owner, usedBy: used, detail: detail))) != nil else { return nil }
        }
        let daysLater = s.contractDay - package["day"].int
        for (key, value) in package["people"].object {
            guard let old = Int(key), let id = people[old] else { continue }
            var person = Person(raw: value.object)
            person.id = id
            person.employerID = newID
            let carried = person.int(Dismissal.teamPromiseKey) > 0 ? person.int(Dismissal.teamPromiseKey) + daysLater : 0
            let promised = max(carried, keepTeam ? s.contractDay + Dismissal.teamPromiseLength : 0)
            if promised > 0 { person.set(Dismissal.teamPromiseKey, promised) }
            s.people[id] = person
        }
        if let manager = company.managerID { company.raw["mgr"] = people[manager].map { .number(Double($0)) } ?? .null }
        s.companies.append(company)
        for entry in package["loans"].array {
            var loan = Loan(raw: entry.object)
            loan.id = s.makeID()
            if loan.int("pb") == oldID { loan.set("pb", newID) }
            loan.security = loan.security.flatMap { refs[$0] }
            s.loans.append(loan)
        }
        for entry in package["contracts"].array {
            guard var c = entry.decoded(as: PaymentContract.self) else { return nil }
            let moved = c.assets.compactMap { refs[$0] }
            guard moved.count == c.assets.count else { return nil }
            c.id = s.makeID()
            c.assets = moved
            c.companyID = newID
            c.projectID = nil
            c.startDay += daysLater
            c.collectedDay += daysLater
            c.missedSince = c.missedSince.map { $0 + daysLater }
            c.paidOnDay = c.paidOnDay.map { $0 + daysLater }
            s.storeContract(c)
        }
        SupplierBook.unpack(&s, package["supply"].array, companyID: newID, weeksLater: s.week - package["week"].int)
        for entry in package["leases"].array {
            guard let lease = entry.decoded(as: Lease.self), let building = refs[lease.building] else { continue }
            s.leases.removeAll { $0.building == building }
            var moved = Lease(id: building.id, building: building, landlord: lease.landlord, tenant: s.playerOwner, monthlyRent: lease.monthlyRent, termMonths: lease.termMonths,
                              startDay: lease.startDay, nextRentDueDay: max(lease.nextRentDueDay, s.week * 7 + s.day + 1), missedPayments: lease.missedPayments)
            moved.arrears = lease.arrears
            s.leases.append(moved)
        }
        for entry in package["bills"].array { s.bills.set(entry["k"].string, by: newID, entry["a"].double) }
        if package["wage"].double != 0 { s.bills.wageShortfalls[newID] = package["wage"].double }
        s.bills.setReceivables(package["recv"].array.map { Receivable(raw: $0.object) }, of: newID)
        for entry in package["invoices"].array {
            var invoice = entry
            invoice["biz"] = .number(Double(newID))
            s.bills.invoices.append(invoice)
        }
        let lux: [JSONValue] = package["luxury"].array.map { (item: JSONValue) -> JSONValue in var x = item; x["co"] = .number(Double(newID)); return x }
        if !lux.isEmpty { s.rest[StateKey.luxury] = .array((s.rest[StateKey.luxury]?.array ?? []) + lux) }
        return newID
    }

    static func resaleProblem(_ s: GameState, companyID: Int) -> String? {
        guard let co = s.company(companyID) else { return nil }
        let bought = co.value(boughtDayKey)
        guard !bought.isNull else { return nil }
        let left = resaleDays - (s.week * 7 + s.day - bought.int)
        return left > 0 ? "You just bought \(co.name). You can sell it in \(left) days." : nil
    }
}
