import Foundation
import GameCore
import Countries
import Finance

// One supplier for an input across every company that buys it; a company can opt out and keep its own.
extension SupplyDeals {
    public static func groupRule(_ s: GameState, input: String) -> SupplierSwitch? {
        decode((s.rest["supAll"] ?? .null)[input]["c"])
    }

    public static func groupRuleInputs(_ s: GameState) -> [String] {
        (s.rest["supAll"] ?? .null).object.keys.sorted()
    }

    public static func keepsOwn(_ s: GameState, companyID: Int, input: String) -> Bool {
        (s.rest["supAll"] ?? .null)[input]["own"].array.contains { $0.int == companyID }
    }

    // Whether the company buys this input at all (goods, repairs, or one of the group's service lines).
    public static func buys(_ d: GameData, _ co: Company, input: String) -> Bool {
        guard let bd = d.catalog[co.type] else { return false }
        if input == "goods" { return Suppliers.hasGoods(bd, co) }
        if input == "repair" { return !bd.equipment.isEmpty }
        return IntercompanySupply.kindsFor(co).contains { $0.id == input }
    }

    public static func groupPlan(_ s: GameState, _ d: GameData, input: String, _ change: SupplierSwitch) -> ChainPlan {
        var committed: [Int: Double] = [:]
        var lines: [ChainLine] = []
        for co in s.liveCompanies where buys(d, co, input: input) && !keepsOwn(s, companyID: co.id, input: input) {
            let same = isCurrent(s, co, input: input, change)
            var reason: String? = nil
            if let std = franchiseStandard(co, input: input), std != change { reason = governedBy(s, co, input: input, data: d) }
            else if governedBy(s, co, input: input) != nil, !same { reason = governedBy(s, co, input: input, data: d) }
            else if !same { reason = problem(s, d, store: co, input: input, change, committed: &committed) }
            lines.append(ChainLine(storeID: co.id, storeName: co.name, changes: !same, reason: reason, free: false))
        }
        return ChainPlan(lines: lines)
    }

    @discardableResult
    public static func setGroupRule(_ s: inout GameState, _ d: GameData, input: String, _ change: SupplierSwitch) -> ChainPlan {
        let plan0 = groupPlan(s, d, input: input, change)
        var all = s.rest["supAll"] ?? .object([:])
        all[input] = .object(["c": encode(change), "own": (s.rest["supAll"] ?? .null)[input]["own"]])
        s.rest["supAll"] = all
        var lines = plan0.lines
        for n in lines.indices where lines[n].changes && lines[n].reason == nil {
            let r = perform(&s, d, companyID: lines[n].storeID, input: input, to: change)
            if r != .ok { lines[n].reason = "The switch was not possible (\(r))." }
        }
        for l in lines where l.changes && l.reason != nil {
            s.note("\(l.storeName) keeps its own supplier for \(inputTitle(input)): \(l.reason ?? "")", tone: "warn", companyID: l.storeID)
        }
        return ChainPlan(lines: lines)
    }

    public static func releaseGroupRule(_ s: inout GameState, input: String) {
        var all = s.rest["supAll"] ?? .object([:])
        var o = all.object
        o.removeValue(forKey: input)
        all = .object(o)
        s.rest["supAll"] = o.isEmpty ? nil : all
    }

    // Opts one company out of (or back into) the group-wide choice; opting back in switches it to the shared supplier when it can.
    public static func setKeepsOwn(_ s: inout GameState, _ d: GameData, companyID: Int, input: String, own: Bool) {
        guard let change = groupRule(s, input: input) else { return }
        var ids: [JSONValue] = (s.rest["supAll"] ?? .null)[input]["own"].array.filter { $0.int != companyID }
        if own { ids.append(.number(Double(companyID))) }
        var all = s.rest["supAll"] ?? .object([:])
        all[input] = .object(["c": encode(change), "own": .array(ids)])
        s.rest["supAll"] = all
        guard !own, let co = s.company(companyID), co.status.isLive, !isCurrent(s, co, input: input, change), governedBy(s, co, input: input) == nil else { return }
        var committed: [Int: Double] = [:]
        if problem(s, d, store: co, input: input, change, committed: &committed) == nil { _ = perform(&s, d, companyID: companyID, input: input, to: change) }
    }
}
