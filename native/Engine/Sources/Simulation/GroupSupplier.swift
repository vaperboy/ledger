import Foundation
import GameCore
import Countries
import Finance
import Businesses

public struct GroupSupplierRule: Identifiable, Equatable, Sendable {
    public var id: String { input }
    public var input: String
    public var title: String
    public var providerName: String
    public var plan: SupplyDeals.ChainPlan
    public var keepingOwn: Int
}

public extension GameEngine {
    // Every input some live company buys, in first-seen order, with its title.
    func groupSupplierInputs() -> [(id: String, title: String)] {
        var out: [(id: String, title: String)] = []
        for co in state.liveCompanies {
            for inp in supplierInputs(companyID: co.id) where !out.contains(where: { $0.id == inp.id }) { out.append((id: inp.id, title: inp.title)) }
        }
        return out
    }

    func groupSupplierRule(input: String) -> GroupSupplierRule? {
        guard let c = SupplyDeals.groupRule(state, input: input) else { return nil }
        var name = "Chosen provider"
        for co in state.liveCompanies {
            if let o = supplierInputs(companyID: co.id).first(where: { $0.id == input })?.options.first(where: { $0.change == c }) { name = o.name; break }
        }
        let own = state.liveCompanies.filter { SupplyDeals.buys(data, $0, input: input) && SupplyDeals.keepsOwn(state, companyID: $0.id, input: input) }.count
        return GroupSupplierRule(input: input, title: SupplyDeals.inputTitle(input).capitalized, providerName: name,
                                 plan: SupplyDeals.groupPlan(state, data, input: input, c), keepingOwn: own)
    }

    func groupSupplierPlan(input: String, to change: SupplierSwitch) -> SupplyDeals.ChainPlan { SupplyDeals.groupPlan(state, data, input: input, change) }

    func groupSupplierKeepsOwn(companyID: Int, input: String) -> Bool { SupplyDeals.keepsOwn(state, companyID: companyID, input: input) }

    func groupSupplierChoices(input: String) -> [ChainSupplierChoice] {
        var order: [String] = []
        var seen: [String: SupplierOption] = [:]
        for co in state.liveCompanies {
            guard let inp = supplierInputs(companyID: co.id).first(where: { $0.id == input }) else { continue }
            for o in inp.options where seen[o.id] == nil { order.append(o.id); seen[o.id] = o }
        }
        return order.compactMap { id in
            guard let o = seen[id] else { return nil }
            let plan = SupplyDeals.groupPlan(state, data, input: input, o.change)
            return ChainSupplierChoice(id: id, name: o.name, subtitle: o.subtitle, change: o.change,
                                       using: plan.lines.filter { !$0.changes }.count, wouldSwitch: plan.changing,
                                       cannot: plan.lines.filter { $0.changes && $0.reason != nil }.count, total: plan.lines.count)
        }
    }

    @discardableResult
    mutating func setGroupSupplier(input: String, to change: SupplierSwitch) -> SupplyDeals.ChainPlan {
        var out = SupplyDeals.ChainPlan(lines: [])
        update { s, d, _ in out = SupplyDeals.setGroupRule(&s, d, input: input, change) }
        return out
    }

    @discardableResult
    mutating func releaseGroupSupplier(input: String) -> SettingResult {
        applySetting(probe: { $0.rest["supAll"] ?? .null }) { s, _, _ in SupplyDeals.releaseGroupRule(&s, input: input) }
    }

    @discardableResult
    mutating func setSupplierKeepsOwn(companyID: Int, input: String, own: Bool) -> SettingResult {
        applySetting(refuse: { SupplyDeals.groupRule($0, input: input) == nil ? "No shared supplier is set for this." : nil },
                     probe: { $0.rest["supAll"] ?? .null }) { s, d, _ in SupplyDeals.setKeepsOwn(&s, d, companyID: companyID, input: input, own: own) }
    }
}
