import Foundation
import GameCore
import Countries
import Finance
import Businesses

public enum SupplierProviderKind: String, Equatable, Sendable { case outside, businessCustomer, noneFixed }

public struct SupplierOption: Identifiable, Equatable, Sendable {
    public var id: String
    public var kind: SupplierProviderKind
    public var name: String
    public var subtitle: String
    public var change: SupplierSwitch
    public var isCurrent: Bool
    public var priceFactor: Double?
    public var yearlyVsMarket: Double?
    public var yearlyVsCurrent: Double?
    public var discount: Double?
    public var relationship: Double?
    public var relationshipWord: String?
    public var nextLevel: String?
    public var reliability: String
    public var terms: String
    public var delivery: String
    public var risks: [String]
    public var blocked: String?
}

public struct SupplierInput: Identifiable, Equatable, Sendable {
    public var id: String
    public var title: String
    public var what: String
    public var yearlySpend: Double?
    public var current: SupplierOption?
    public var options: [SupplierOption]
    public var governedBy: String?
}

public extension GameEngine {

    func supplierInputs(companyID: Int) -> [SupplierInput] {
        guard let co = state.company(companyID), co.status.isLive else { return [] }
        var out: [SupplierInput] = []
        for k in SupplyKinds.kindsFor(co) { out.append(supplierKindInput(co, k)) }
        for n in out.indices {
            out[n].governedBy = SupplyDeals.governedBy(state, co, input: out[n].id)
            out[n].current = out[n].options.first { $0.isCurrent }
        }
        return out
    }

    func supplierCurrentProviders(companyID: Int) -> [(inputID: String, title: String, provider: String)] {
        guard let co = state.company(companyID), co.status.isLive else { return [] }
        var out: [(inputID: String, title: String, provider: String)] = []
        for k in SupplyKinds.kindsFor(co) {
            if let a = AccountSupply.link(state, buyer: co.id, kind: k.id),
               let c = AccountSupply.candidates(state, buyer: co.id, kind: k.id, data: data).first(where: { $0.accountID == a.accountID }) {
                out.append((inputID: k.id, title: k.name, provider: c.accountName))
            } else {
                out.append((inputID: k.id, title: k.name, provider: "No supplier yet"))
            }
        }
        return out
    }

    private func supplierPct(_ x: Double) -> String { "\(Int(saturating: (x * 100).rounded()))%" }

    private func supplierKindInput(_ co: Company, _ k: SupplyKinds.Kind) -> SupplierInput {
        let spend = SupplyKinds.yearlySpend(co, k)
        let acctLink = AccountSupply.link(state, buyer: co.id, kind: k.id)
        let cogs = k.category == "cogs"
        let outsideRisk = cogs ? ["Exposed to supplier events: price rises, failures, cut deliveries."] : []
        let dway = k.delivered ? SupplyKinds.deliveryWay(co.type, data.balance) : nil
        let outsideRel = dway.map { "\(Int(saturating: (($0.options["rel"] ?? 1) * 100).rounded()))% of orders reach the customer" }
        var options: [SupplierOption] = []
        options.append(SupplierOption(id: "out", kind: .outside, name: "No supplier yet", subtitle: "Open market price", change: .outside, isCurrent: acctLink == nil,
                                      priceFactor: 1, yearlyVsMarket: 0, yearlyVsCurrent: nil, discount: nil, relationship: nil, relationshipWord: nil, nextLevel: nil, reliability: outsideRel ?? "Dependable",
                                      terms: k.delivered ? "Market price per delivered order (\(supplierPct(k.buyers[co.type] ?? 0)) of the order value), paid as you deliver" : "Market price, paid as you buy",
                                      delivery: k.delivered ? "Orders that are not delivered bring no customers" : (k.local ? "Same city" : "Same country"), risks: outsideRisk, blocked: nil))
        if let a = acctLink, let c = AccountSupply.candidates(state, buyer: co.id, kind: k.id, data: data).first(where: { $0.accountID == a.accountID }) {
            options.append(SupplierOption(id: "c:\(c.accountID)", kind: .businessCustomer, name: c.accountName, subtitle: "Business customer of \(c.ownerCompanyName)",
                                          change: .businessCustomer(c.accountID), isCurrent: true, priceFactor: c.priceFactor, yearlyVsMarket: c.yearlySaving, yearlyVsCurrent: nil,
                                          discount: nil, relationship: c.relationship, relationshipWord: Rivals.relationshipWord(c.relationship), nextLevel: nil,
                                          reliability: "Warms every week you buy", terms: "2% below the usual price, plus your relationship discount",
                                          delivery: k.local ? "Same city" : "Same country", risks: [], blocked: nil))
        }
        if let curPf = options.first(where: { $0.isCurrent })?.priceFactor {
            for i in options.indices { options[i].yearlyVsCurrent = options[i].priceFactor.map { spend * (curPf - $0) } }
        }
        var what = "A service or input this trade buys; a business customer can provide it"
        if k.delivered {
            let on = co.value(CompanyKey.salesWays)["on"]["platform"].bool
            what = "Couriers that take delivery orders to customers. The delivery add-on only brings customers for the orders that get delivered, and you pay for each delivery. "
                + (on ? "The add-on is on." : "The add-on is off, so nothing is delivered and nothing is paid.")
        }
        return SupplierInput(id: k.id, title: k.name, what: what, yearlySpend: spend,
                             current: options.first { $0.isCurrent }, options: options)
    }

    @discardableResult
    mutating func switchSupplier(companyID: Int, input: String, to change: SupplierSwitch) -> SupplierSwitchResult {
        var r = SupplierSwitchResult.unknown
        update { s, d, _ in
            guard let co = s.company(companyID), co.status.isLive else { return }
            if let std = SupplyDeals.franchiseStandard(co, input: input) {
                r = std == change ? SupplyDeals.perform(&s, d, companyID: companyID, input: input, to: change) : .governed
                return
            }
            if SupplyDeals.governedBy(s, co, input: input) != nil { r = .governed; return }
            r = SupplyDeals.perform(&s, d, companyID: companyID, input: input, to: change)
        }
        return r
    }

    func supplierInvoices(companyID: Int) -> [SupplyTerms.Invoice] { SupplyTerms.invoices(state, buyer: companyID) }
}
