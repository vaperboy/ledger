import Foundation
import GameCore
import Countries
import Finance

public enum SupplierSwitch: Equatable, Sendable {
    case outside
    case ownCompany(Int, mode: String)
    case businessCustomer(Int)
}

public enum SupplierSwitchResult: Equatable, Sendable { case ok, notAllowed, notKnownWell, unknown, governed }

public enum SupplyDeals {

    public static func perform(_ s: inout GameState, _ d: GameData, companyID: Int, input: String, to change: SupplierSwitch) -> SupplierSwitchResult {
        guard let co = s.company(companyID), co.status.isLive else { return .unknown }
        switch change {
        case .outside:
            guard IntercompanySupply.kind(input) != nil else { return .notAllowed }
            IntercompanySupply.clearSupplier(&s, buyer: companyID, kind: input)
            AccountSupply.clear(&s, buyer: companyID, kind: input); return .ok
        case .ownCompany(let sid, let mode):
            guard let k = IntercompanySupply.kind(input), IntercompanySupply.suppliers(s, for: co, kind: k).contains(where: { $0.id == sid }) else { return .notAllowed }
            return IntercompanySupply.setSupplier(&s, buyer: companyID, kind: input, supplier: sid, mode: mode) ? .ok : .notAllowed
        case .businessCustomer(let aid):
            guard IntercompanySupply.kind(input) != nil else { return .notAllowed }
            switch AccountSupply.set(&s, buyer: companyID, kind: input, accountID: aid, data: d) {
            case .ok: return .ok
            case .notKnownWell: return .notKnownWell
            case .notAllowed: return .notAllowed
            case .unknownAccount: return .unknown
            }
        }
    }

    public static func isCurrent(_ s: GameState, _ co: Company, input: String, _ change: SupplierSwitch) -> Bool {
        switch change {
        case .outside:
            return IntercompanySupply.link(s, buyer: co.id, kind: input) == nil && AccountSupply.link(s, buyer: co.id, kind: input) == nil
        case .ownCompany(let sid, let mode):
            let l = IntercompanySupply.link(s, buyer: co.id, kind: input)
            return l?.supplierID == sid && l?.mode == mode
        case .businessCustomer(let aid):
            return AccountSupply.link(s, buyer: co.id, kind: input)?.accountID == aid
        }
    }

    static func encode(_ c: SupplierSwitch) -> JSONValue {
        switch c {
        case .outside: return .object(["t": "out"])
        case .ownCompany(let id, let mode): return .object(["t": "own", "n": .number(Double(id)), "mode": .string(mode)])
        case .businessCustomer(let id): return .object(["t": "acct", "n": .number(Double(id))])
        }
    }
    static func decode(_ j: JSONValue) -> SupplierSwitch? {
        switch j["t"].string {
        case "out": return .outside
        case "own": return .ownCompany(j["n"].int, mode: j["mode"].string)
        case "acct": return .businessCustomer(j["n"].int)
        default: return nil
        }
    }

    public static func chainRule(_ s: GameState, chainID: Int, input: String) -> SupplierSwitch? {
        Chains.chain(s, id: chainID).flatMap { decode($0["rules"]["sup"][input]) }
    }
    public static func chainRuleInputs(_ s: GameState, chainID: Int) -> [String] {
        (Chains.chain(s, id: chainID)?["rules"]["sup"].object.keys.sorted()) ?? []
    }

    public static func governedBy(_ s: GameState, _ co: Company, input: String) -> String? {
        let f = co.value(CompanyKey.franchisee)
        if f["fran"].bool, franchiseStandard(co, input: input) != nil {
            return "Your franchise agreement with \(f["brandName"].isNull ? "the franchisor" : f["brandName"].string) requires its approved supplier for this."
        }
        guard let ch = Chains.chain(s, of: co), !ch["rules"]["sup"][input].isNull else { return nil }
        if f["fran"].bool { return nil }
        return "\(ch["name"].string) sets this for all its stores."
    }

    public static func franchiseStandard(_ co: Company, input: String) -> SupplierSwitch? {
        let f = co.value(CompanyKey.franchisee)
        guard f["fran"].bool, !f["supStd"][input].isNull else { return nil }
        return decode(f["supStd"][input])
    }

    public struct ChainLine: Equatable, Identifiable, Sendable {
        public var id: Int { storeID }
        public var storeID: Int
        public var storeName: String
        public var changes: Bool
        public var reason: String?
        public var free: Bool
    }
    public struct ChainPlan: Equatable, Sendable {
        public var lines: [ChainLine]
        public init(lines: [ChainLine]) { self.lines = lines }
        public var changing: Int { lines.filter { $0.changes && $0.reason == nil }.count }
        public var exceptions: Int { lines.filter { $0.changes && $0.reason != nil }.count }
    }

    static func problem(_ s: GameState, _ d: GameData, store co: Company, input: String, _ change: SupplierSwitch, committed: inout [Int: Double]) -> String? {
        switch change {
        case .outside:
            return IntercompanySupply.kind(input) != nil && IntercompanySupply.kindsFor(co).contains(where: { $0.id == input }) ? nil : "This store does not buy that input."
        case .ownCompany(let sid, _):
            guard let k = IntercompanySupply.kind(input), IntercompanySupply.kindsFor(co).contains(where: { $0.id == input }) else { return "This store does not buy that input." }
            guard let sp = IntercompanySupply.suppliers(s, for: co, kind: k).first(where: { $0.id == sid }) else {
                return "\(s.company(sid)?.name ?? "That company") cannot supply this store" + (k.local ? " (it must be in the same city)." : " (it must be in the same country).")
            }
            if k.noCapacity { return nil }
            guard sp.status == .open else { return "\(sp.name) is not trading yet." }
            guard let bd = d.catalog[sp.type] else { return nil }
            let ticket = Pricing.ticket(sp, bd, World(state: s, data: d))
            guard ticket > 0 else { return nil }
            let need = IntercompanySupply.weeklySpend(co, k) / ticket
            let lw = sp.lastWeek
            let free = max(0, lw.capacity - lw.units) - (committed[sid] ?? 0)
            let already = IntercompanySupply.link(s, buyer: co.id, kind: input)?.supplierID == sid
            if !already && need > free + 1e-9 { return "\(sp.name) has no spare capacity for it (needs about \(Int(saturating: need.rounded())) sales a week, \(Int(saturating: free.rounded())) free)." }
            if !already { committed[sid, default: 0] += need }
            return nil
        case .businessCustomer(let aid):
            guard IntercompanySupply.kindsFor(co).contains(where: { $0.id == input }) else { return "This store does not buy that input." }
            guard let c = AccountSupply.candidates(s, buyer: co.id, kind: input, data: d).first(where: { $0.accountID == aid }) else { return "That business customer is not available to this store." }
            return c.canBuy ? nil : "They do not know this store well enough yet."
        }
    }

    public static func chainPlan(_ s: GameState, _ d: GameData, chainID: Int, input: String, _ change: SupplierSwitch) -> ChainPlan {
        guard let ch = Chains.chain(s, id: chainID) else { return ChainPlan(lines: []) }
        var committed: [Int: Double] = [:]
        var lines: [ChainLine] = []
        for co in Chains.stores(s, ch) {
            let f = co.value(CompanyKey.franchisee)
            let free = f["fran"].bool && f["supStd"][input].isNull
            let same = isCurrent(s, co, input: input, change)
            var reason: String? = nil
            if free { reason = "A franchised unit: its agreement does not cover this, so it decides." }
            else if let std = franchiseStandard(co, input: input), std != change { reason = governedBy(s, co, input: input) }
            else if !same { reason = problem(s, d, store: co, input: input, change, committed: &committed) }
            lines.append(ChainLine(storeID: co.id, storeName: co.name, changes: !same, reason: reason, free: free))
        }
        return ChainPlan(lines: lines)
    }

    @discardableResult
    public static func setChainRule(_ s: inout GameState, _ d: GameData, chainID: Int, input: String, _ change: SupplierSwitch) -> ChainPlan {
        guard var ch = Chains.chain(s, id: chainID) else { return ChainPlan(lines: []) }
        let plan0 = chainPlan(s, d, chainID: chainID, input: input, change)
        ch["rules"]["sup"][input] = encode(change)
        Chains.save(&s, ch)
        var lines = plan0.lines
        for n in lines.indices where lines[n].changes && lines[n].reason == nil {
            let r = perform(&s, d, companyID: lines[n].storeID, input: input, to: change)
            if r != .ok {
                lines[n].reason = "The switch was not possible (\(r))."
                s.note("\(lines[n].storeName) keeps its supplier for \(inputTitle(input)): the switch was not possible.", tone: "warn", companyID: lines[n].storeID)
            }
        }
        for l in lines where l.changes && l.reason != nil && !l.free {
            s.note("\(l.storeName) keeps its own supplier for \(inputTitle(input)): \(l.reason ?? "")", tone: "warn", companyID: l.storeID)
        }
        return ChainPlan(lines: lines)
    }

    public static func releaseChainRule(_ s: inout GameState, chainID: Int, input: String) {
        guard var ch = Chains.chain(s, id: chainID) else { return }
        var sup = ch["rules"]["sup"].object
        sup.removeValue(forKey: input)
        if sup.isEmpty { var r = ch["rules"].object; r.removeValue(forKey: "sup"); ch["rules"] = .object(r) } else { ch["rules"]["sup"] = .object(sup) }
        Chains.save(&s, ch)
    }

    static func applyChainRules(_ s: inout GameState, _ d: GameData, storeID: Int) {
        guard let co = s.company(storeID), let ch = Chains.chain(s, of: co) else { return }
        for input in ch["rules"]["sup"].object.keys.sorted() {
            guard let c = decode(ch["rules"]["sup"][input]), let cur = s.company(storeID), governedBy(s, cur, input: input) != nil, !isCurrent(s, cur, input: input, c),
                  franchiseStandard(cur, input: input).map({ $0 == c }) ?? true else { continue }
            var committed: [Int: Double] = [:]
            if let why = problem(s, d, store: cur, input: input, c, committed: &committed) {
                s.note("\(cur.name) joined \(ch["name"].string) but keeps its own supplier for \(inputTitle(input)): \(why)", tone: "warn", companyID: storeID)
            } else { _ = perform(&s, d, companyID: storeID, input: input, to: c) }
        }
    }

    public static func inputTitle(_ input: String) -> String { IntercompanySupply.kind(input)?.name.lowercased() ?? input }
}
