import Foundation
import GameCore
import Countries
import Finance
import Businesses

public enum SupplierProviderKind: String, Equatable, Sendable { case outside, ownCompany, businessCustomer, noneFixed }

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

public struct PaymentTermChoice: Identifiable, Equatable, Sendable {
    public var id: String
    public var name: String
    public var detail: String
    public var isCurrent: Bool
    public var blocked: String?
}

public struct SupplierInput: Identifiable, Equatable, Sendable {
    public var id: String
    public var title: String
    public var what: String
    public var yearlySpend: Double?
    public var current: SupplierOption?
    public var options: [SupplierOption]
    public var noOwnProvider: String?
    public var paymentTerms: [PaymentTermChoice] = []
    public var governedBy: String?
}

public extension GameEngine {

    func supplierInputs(companyID: Int) -> [SupplierInput] {
        guard let co = state.company(companyID), co.status.isLive else { return [] }
        var out: [SupplierInput] = []
        for k in IntercompanySupply.kindsFor(co) { out.append(supplierKindInput(co, k)) }
        for n in out.indices {
            out[n].governedBy = SupplyDeals.governedBy(state, co, input: out[n].id)
            out[n].paymentTerms = supplierPaymentTerms(co, input: out[n].id)
            out[n].current = out[n].options.first { $0.isCurrent }
        }
        return out
    }

    private func supplierPaymentTerms(_ co: Company, input: String) -> [PaymentTermChoice] {
        guard let k = IntercompanySupply.kind(input), let l = IntercompanySupply.link(state, buyer: co.id, kind: k.id) else { return [] }
        let cur = l.termsID ?? "weekly"
        return SupplyTerms.groupTerms.map { t in
            PaymentTermChoice(id: t.id, name: t.name, detail: t.days == 0 ? "Settled between the two companies' books every week." : "Invoiced weekly; the buyer owes it and the supplier holds the receivable until it is paid \(t.days) days later. Late payment carries interest.",
                              isCurrent: t.id == cur, blocked: nil)
        }
    }

    func supplierCurrentProviders(companyID: Int) -> [(inputID: String, title: String, provider: String)] {
        guard let co = state.company(companyID), co.status.isLive else { return [] }
        var out: [(inputID: String, title: String, provider: String)] = []
        for k in IntercompanySupply.kindsFor(co) {
            if let l = IntercompanySupply.link(state, buyer: co.id, kind: k.id), let s = state.company(l.supplierID) {
                out.append((inputID: k.id, title: k.name, provider: s.name))
            } else {
                out.append((inputID: k.id, title: k.name, provider: "No supplier yet"))
            }
        }
        return out
    }

    private func supplierPct(_ x: Double) -> String { "\(Int(saturating: (x * 100).rounded()))%" }

    private func supplierKindInput(_ co: Company, _ k: IntercompanySupply.Kind) -> SupplierInput {
        let spend = IntercompanySupply.yearlySpend(co, k)
        let link = IntercompanySupply.link(state, buyer: co.id, kind: k.id)
        let acctLink = AccountSupply.link(state, buyer: co.id, kind: k.id)
        let cogs = k.category == "cogs"
        let outsideRisk = cogs ? ["Exposed to supplier events: price rises, failures, cut deliveries."] : []
        let dway = k.delivered ? IntercompanySupply.deliveryWay(co.type, data.balance) : nil
        let outsideRel = dway.map { "\(Int(saturating: (($0.options["rel"] ?? 1) * 100).rounded()))% of orders reach the customer" }
        var options: [SupplierOption] = []
        options.append(SupplierOption(id: "out", kind: .outside, name: "No supplier yet", subtitle: "Open market price", change: .outside, isCurrent: link == nil && acctLink == nil,
                                      priceFactor: 1, yearlyVsMarket: 0, yearlyVsCurrent: nil, discount: nil, relationship: nil, relationshipWord: nil, nextLevel: nil, reliability: outsideRel ?? "Dependable",
                                      terms: k.delivered ? "Market price per delivered order (\(supplierPct(k.buyers[co.type] ?? 0)) of the order value), paid as you deliver" : "Market price, paid as you buy",
                                      delivery: k.delivered ? "Orders that are not delivered bring no customers" : (k.local ? "Same city" : "Same country"), risks: outsideRisk, blocked: nil))
        var own: [Company] = IntercompanySupply.suppliers(state, for: co, kind: k)
        if let l = link, !own.contains(where: { (c: Company) -> Bool in c.id == l.supplierID }), let sp = state.company(l.supplierID) { own.append(sp) }
        for sp in own {
            for m in IntercompanySupply.modes {
                let pf = IntercompanySupply.priceFactor(mode: m.id, supplier: sp, data: data, perkCut: Ambitions.supplyCostCut(state, data))
                let isCur = link?.supplierID == sp.id && link?.mode == m.id
                var risks = ["If \(sp.name) is short of people or closes, you pay for emergency supply (+20%) and below 80% delivered your reputation suffers."]
                if !k.noCapacity { risks.append("\(sp.name) holds back part of its own capacity for you.") }
                if SupplyTerms.ownSupplierStrained(state, buyer: co.id, supplier: sp.id) {
                    risks.append("\(co.name) has left \(sp.name) unpaid for \(SupplyTerms.ownLateWeeks(state, buyer: co.id, supplier: sp.id)) weeks, so it delivers only part of what it could. Pay what is overdue.")
                }
                if m.id != "mkt" && pf >= 1 { risks.append("\(sp.name) runs at no margin today, so this mode gives no saving yet.") }
                let delivered: String? = isCur ? link.map { "\(Int(saturating: ($0.lastShare * 100).rounded()))% delivered last week" } : nil
                options.append(SupplierOption(id: "o:\(sp.id):\(m.id)", kind: .ownCompany, name: sp.name, subtitle: "Yours · \(m.name)", change: .ownCompany(sp.id, mode: m.id), isCurrent: isCur,
                                              priceFactor: pf, yearlyVsMarket: spend * (1 - pf), yearlyVsCurrent: nil, discount: nil, relationship: nil, relationshipWord: nil, nextLevel: nil,
                                              reliability: delivered ?? "Not measured until it delivers",
                                              terms: "\(m.name), settled weekly between the two companies' books; never above the usual price",
                                              delivery: k.local ? "Same city" : "Same country", risks: risks, blocked: nil))
            }
        }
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
        var none: String?
        if !options.contains(where: { $0.kind == .ownCompany }) {
            let names = k.suppliers.prefix(4).compactMap { data.catalog[$0]?.name.lowercased() }
            none = "None of your companies provides this yet. A " + (names.isEmpty ? "matching" : names.joined(separator: " or a ")) + " company of yours"
                + (k.local ? " in the same city" : " in the same country") + " could."
        }
        var what = "A service or input this trade buys; one of your own companies can provide it"
        if k.delivered {
            let on = co.value(CompanyKey.salesWays)["on"]["platform"].bool
            what = "Couriers that take delivery orders to customers. The delivery add-on only brings customers for the orders that get delivered, and you pay for each delivery. "
                + (on ? "The add-on is on." : "The add-on is off, so nothing is delivered and nothing is paid.")
        }
        return SupplierInput(id: k.id, title: k.name, what: what, yearlySpend: spend,
                             current: options.first { $0.isCurrent }, options: options, noOwnProvider: none)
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

    @discardableResult
    mutating func setSupplyPaymentTerms(companyID: Int, input: String, term: String?) -> Bool {
        var ok = false
        update { s, _, _ in ok = IntercompanySupply.setTerms(&s, buyer: companyID, kind: input, term: term) }
        return ok
    }

    func supplierInvoices(companyID: Int) -> [SupplyTerms.Invoice] { SupplyTerms.invoices(state, buyer: companyID) }
}
