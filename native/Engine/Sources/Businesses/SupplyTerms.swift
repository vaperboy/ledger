import Foundation
import GameCore
import Countries
import Finance

public enum SupplyTerms {
    public struct Term: Equatable, Identifiable, Sendable {
        public var id: String
        public var name: String
        public var days: Int
        public var weeks: Int { days <= 0 ? 0 : (days + 6) / 7 }
    }

    struct Tables {
        var group: [Term] = []
        var defaultMonthly = 0.02
        var lateChanceBase = 0.3, lateChanceRelationship = 0.25, weakEconomy = 1.6
        var customerLate: ClosedRange<Int> = 1...6
        var repeatNotice = 3
        var ownFlagAfter = 4, ownCapacityFactor = 0.8
    }

    static let tables: Tables = {
        var t = Tables()
        guard let url = Bundle.module.url(forResource: "supplier_terms", withExtension: "json", subdirectory: "Resources"),
              let raw = try? Data(contentsOf: url), let j = try? JSONDecoder().decode(JSONValue.self, from: raw) else { return t }
        func term(_ v: JSONValue) -> Term { Term(id: v["id"].string, name: v["name"].string, days: v["days"].int) }
        t.group = j["groupTerms"].array.map(term)
        t.defaultMonthly = j["late"]["defaultMonthlyInterest"].double
        let c = j["customer"]
        t.lateChanceBase = c["lateChanceBase"].double; t.lateChanceRelationship = c["lateChanceRelationship"].double; t.weakEconomy = c["weakEconomyFactor"].double
        let lw = c["lateWeeks"].array.map { $0.int }
        if lw.count == 2 { t.customerLate = lw[0]...max(lw[0], lw[1]) }
        t.repeatNotice = c["repeatNotice"].int
        if !j["ownLate"].isNull { t.ownFlagAfter = j["ownLate"]["flagAfterWeeks"].int; t.ownCapacityFactor = j["ownLate"]["capacityFactor"].double }
        return t
    }()

    public static var groupTerms: [Term] { tables.group }
    public static func groupTerm(_ id: String) -> Term? { tables.group.first { $0.id == id } }

    public static func lateAnnualRate(country: Country, policyRate: Double) -> Double {
        let rule = country.pack["commerce"]["latePayment"]
        if !rule["annual"].isNull { return max(0, rule["annual"].double) }
        if !rule["margin"].isNull { return max(0, policyRate + rule["margin"].double) }
        return tables.defaultMonthly * 12
    }
    public static func lateMonthlyRate(country: Country, policyRate: Double) -> Double { lateAnnualRate(country: country, policyRate: policyRate) / 12 }

    public static func ownLateWeeks(_ s: GameState, buyer: Int, supplier: Int) -> Int {
        raw(s).filter { $0["b"].int == buyer && $0["p"].int == supplier }.map { $0["l"].int }.max() ?? 0
    }
    public static func ownSupplierStrained(_ s: GameState, buyer: Int, supplier: Int) -> Bool {
        ownLateWeeks(s, buyer: buyer, supplier: supplier) >= tables.ownFlagAfter
    }
    public static var ownStrainFactor: Double { tables.ownCapacityFactor }

    public struct Invoice: Equatable, Identifiable, Sendable {
        public var id: Int
        public var buyerID: Int
        public var providerID: Int
        public var providerName: String
        public var kind: String
        public var amount: Double
        public var issuedWeek: Int
        public var dueWeek: Int
        public var lateWeeks: Int
        public var face: Double
        init(_ j: JSONValue) {
            id = j["id"].int; buyerID = j["b"].int; providerID = j["p"].int; providerName = j["n"].string; kind = j["k"].string
            amount = j["a"].double; issuedWeek = j["w0"].int; dueWeek = j["d"].int; lateWeeks = j["l"].int
            face = j["f"].isNull ? j["a"].double : j["f"].double
        }
    }

    static func raw(_ s: GameState) -> [JSONValue] { s.rest["sinv"]?.array ?? [] }
    static func save(_ s: inout GameState, _ list: [JSONValue]) { if list.isEmpty { s.rest.removeValue(forKey: "sinv") } else { s.rest["sinv"] = .array(list) } }

    public static func invoices(_ s: GameState, buyer: Int? = nil) -> [Invoice] {
        raw(s).map { Invoice($0) }.filter { buyer == nil || $0.buyerID == buyer }.sorted { $0.dueWeek != $1.dueWeek ? $0.dueWeek < $1.dueWeek : $0.id < $1.id }
    }
    public static func owed(_ s: GameState, buyer: Int) -> Double { invoices(s, buyer: buyer).reduce(0) { $0 + $1.amount } }

    @discardableResult
    static func issue(_ s: inout GameState, buyer: Int, provider: Int, name: String, kind: String, amount: Double, weeks: Int) -> Int? {
        let a = jsRound(amount)
        guard a > 0, let bi = s.companyIndex(buyer) else { return nil }
        let id = s.makeID()
        var list = raw(s)
        list.append(.object(["id": .number(Double(id)), "b": .number(Double(buyer)), "p": .number(Double(provider)), "n": .string(name), "k": .string(kind),
                             "a": .number(a), "f": .number(a), "w0": .number(Double(s.week)), "d": .number(Double(s.week + weeks)), "l": 0]))
        save(&s, list)
        s.companies[bi].addPayable("inv", a)
        if provider != 0, let si = s.companyIndex(provider) {
            var r = Receivable(amount: a, dueWeek: s.week + weeks, willDefault: false)
            r.set("ic", id)
            var recv = s.companies[si].receivables
            recv.append(r)
            s.companies[si].receivables = recv
        }
        return id
    }

    static func lateEvent(_ s: inout GameState, _ inv: Invoice, buyerIndex bi: Int, data: GameData) {
        let co = s.companies[bi]
        s.addDeskNotice("finance", company: co, data: data, title: "Late payment: \(inv.providerName)", body: "An invoice to \(inv.providerName) for \(co.name) was not paid when due because your account could not cover it. It now carries late interest.", sev: 2)
    }

    static func weekly(_ s: inout GameState, data: GameData, context: FinanceContext) {
        var list = raw(s)
        if !list.isEmpty {
            let order = list.indices.sorted { a, b in
                let x = list[a], y = list[b]
                return x["d"].int != y["d"].int ? x["d"].int < y["d"].int : x["id"].int < y["id"].int
            }
            var room: [Int: Double] = [:]
            var gone: Set<Int> = []
            for k in order {
                var j = list[k]
                let bid = j["b"].int
                guard let bi = s.companyIndex(bid), s.companies[bi].status.isLive else { gone.insert(k); closeOut(&s, j); continue }
                guard s.week >= j["d"].int else { continue }
                let co = s.companies[bi]
                if room[bid] == nil { room[bid] = max(0, co.cash + context.overdraftRoom(co, s)) }
                let amount = j["a"].double
                let pid = j["p"].int
                let supplierLive = pid != 0 && (s.company(pid)?.status.isLive ?? false)
                if (room[bid] ?? 0) >= amount - 0.5 {
                    room[bid]! -= amount
                    payNow(&s, j, buyerIndex: bi)
                    gone.insert(k)
                } else {
                    let policy = s.economy.policyRate
                    let rate = lateAnnualRate(country: context.country(of: co, s), policyRate: policy) / 52
                    let interest = jsRound(amount * rate)
                    if j["l"].int == 0 { lateEvent(&s, Invoice(j), buyerIndex: bi, data: data) }
                    j["l"] = .number(Double(j["l"].int + 1))
                    if pid != 0, supplierLive, j["l"].int == tables.ownFlagAfter, let sp = s.company(pid) {
                        s.addDeskNotice("finance", company: co, data: data, title: "\(co.name) is short-paying \(sp.name)",
                                     body: "\(co.name) has owed \(sp.name), another company of yours, for \(tables.ownFlagAfter) weeks. \(sp.name) now keeps back part of its capacity for the group until it is paid. Move cash between the companies or settle weekly.", sev: 2)
                    }
                    if interest > 0 {
                        j["a"] = .number(amount + interest)
                        s.companies[bi].addPayable("inv", interest)
                        Payments.book(&s, companyID: bid, category: "int", amount: interest)
                        if pid != 0, supplierLive, let si = s.companyIndex(pid) {
                            Payments.book(&s, companyID: pid, category: "int", amount: -interest)
                            var recv = s.companies[si].receivables
                            if let r = recv.firstIndex(where: { $0.int("ic") == j["id"].int }) { recv[r].amount += interest; s.companies[si].receivables = recv }
                        }
                    }
                    list[k] = j
                }
            }
            list = list.indices.filter { !gone.contains($0) }.map { list[$0] }
            save(&s, list)
        }
    }

    static func payNow(_ s: inout GameState, _ j: JSONValue, buyerIndex bi: Int) {
        let amount = j["a"].double, bid = j["b"].int, pid = j["p"].int
        let supplierLive = pid != 0 && (s.company(pid)?.status.isLive ?? false)
        AccountingLedger.note(category: "cogs", label: "Supplier invoice: \(j["n"].string)", ref: "")
        Ledger.moveRaw(&s, .company(bid), -amount)
        s.companies[bi].addTransaction(week: s.week, amount: -jsRound(amount), label: "Invoice: \(j["n"].string)")
        var paidList = s.companies[bi].value("sinvPaid").array
        paidList.append(.object(["id": j["id"], "n": j["n"], "a": .number(amount), "f": j["f"].isNull ? .number(amount) : j["f"], "w0": j["w0"], "d": j["d"], "pw": .number(Double(s.week))]))
        if paidList.count > 200 { paidList.removeFirst(paidList.count - 200) }
        s.companies[bi].set("sinvPaid", .array(paidList))
        if pid != 0, supplierLive, let si = s.companyIndex(pid) {
            AccountingLedger.note(category: "rev", label: "Invoice paid by \(s.companies[bi].name)")
            Ledger.moveRaw(&s, .company(pid), amount)
            s.companies[si].addTransaction(week: s.week, amount: jsRound(amount), label: "Paid by \(s.companies[bi].name)")
        }
        closeOut(&s, j, paid: true)
    }

    public static func payEarly(_ s: inout GameState, buyer: Int, providerName: String, dueWeek: Int) -> Double {
        guard let bi = s.companyIndex(buyer) else { return 0 }
        var list = raw(s), paid = 0.0
        var keep: [JSONValue] = []
        for j in list {
            if j["b"].int == buyer, j["n"].string == providerName, j["d"].int == dueWeek {
                paid += j["a"].double
                payNow(&s, j, buyerIndex: bi)
            } else { keep.append(j) }
        }
        list = keep
        save(&s, list)
        return paid
    }

    static func closeOut(_ s: inout GameState, _ j: JSONValue, paid: Bool = false) {
        let a = j["a"].double
        if let bi = s.companyIndex(j["b"].int) {
            var p = s.companies[bi].payables
            p["inv"] = max(0, (p["inv"] ?? 0) - a)
            if (p["inv"] ?? 0) < 0.5 { p.removeValue(forKey: "sinv") }
            s.companies[bi].payables = p
        }
        if j["p"].int != 0, let si = s.companyIndex(j["p"].int) {
            s.companies[si].receivables = s.companies[si].receivables.filter { $0.int("ic") != j["id"].int }
        }
    }

    static func customerLateness(_ s: GameState, companyID: Int, accountID: Int, relationship r: Double) -> Int {
        let t = tables
        var h = HashedRandom("\(s.seed):cpay:\(s.week):\(companyID):\(accountID)")
        var p = max(0, t.lateChanceBase - t.lateChanceRelationship * min(100, r) / 100)
        if s.economy.demand < 0.97 { p *= t.weakEconomy }
        guard h.next() < p else { return 0 }
        return t.customerLate.lowerBound + Int(h.next() * Double(t.customerLate.count))
    }

    static func customersPaid(_ s: inout GameState, companyIndex i: Int, paid: [(account: Int, late: Int, amount: Double)], country: Country) {
        guard !paid.isEmpty else { return }
        let rate = lateAnnualRate(country: country, policyRate: s.economy.policyRate) / 52
        for p in paid {
            var list = s.companies[i].value(CompanyKey.keyAccounts).array
            guard let k = list.firstIndex(where: { $0["id"].int == p.account }) else { continue }
            if p.late > 0 {
                list[k]["lc"] = .number(list[k]["lc"].double + 1)
                list[k]["lw"] = .number(list[k]["lw"].double + Double(p.late))
                let interest = jsRound(p.amount * rate * Double(p.late))
                if interest > 0 {
                    Payments.companyReceives(&s, companyID: s.companies[i].id, amount: interest, category: nil, label: nil)
                    Payments.book(&s, companyID: s.companies[i].id, category: "int", amount: -interest)
                }
                if list[k]["lc"].int == tables.repeatNotice {
                    s.note("\(list[k]["name"].string) keeps paying \(s.companies[i].name) late. The cash comes in weeks after the sale.", tone: "warn", companyID: s.companies[i].id)
                }
            } else if list[k]["lc"].double > 0 {
                list[k]["lc"] = .number(0)
            }
            s.companies[i].set(CompanyKey.keyAccounts, .array(list))
        }
    }
}
