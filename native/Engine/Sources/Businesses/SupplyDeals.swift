import Foundation
import GameCore
import Countries
import Finance

public enum SupplierSwitch: Equatable, Sendable {
    case outside
    case businessCustomer(Int)
}

public enum SupplierSwitchResult: Equatable, Sendable { case ok, notAllowed, notKnownWell, unknown, governed }

public enum SupplyDeals {

    public static func perform(_ s: inout GameState, _ d: GameData, companyID: Int, input: String, to change: SupplierSwitch) -> SupplierSwitchResult {
        guard let co = s.company(companyID), co.status.isLive else { return .unknown }
        switch change {
        case .outside:
            guard SupplyKinds.kind(input) != nil else { return .notAllowed }
            AccountSupply.clear(&s, buyer: companyID, kind: input); return .ok
        case .businessCustomer(let aid):
            guard SupplyKinds.kind(input) != nil else { return .notAllowed }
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
            return AccountSupply.link(s, buyer: co.id, kind: input) == nil
        case .businessCustomer(let aid):
            return AccountSupply.link(s, buyer: co.id, kind: input)?.accountID == aid
        }
    }

    static func encode(_ c: SupplierSwitch) -> JSONValue {
        switch c {
        case .outside: return .object(["t": "out"])
        case .businessCustomer(let id): return .object(["t": "acct", "n": .number(Double(id))])
        }
    }
    static func decode(_ j: JSONValue) -> SupplierSwitch? {
        switch j["t"].string {
        case "out": return .outside
        case "acct": return .businessCustomer(j["n"].int)
        default: return nil
        }
    }

    public static func governedBy(_ s: GameState, _ co: Company, input: String) -> String? {
        let f = co.value(CompanyKey.franchisee)
        if f["fran"].bool, franchiseStandard(co, input: input) != nil {
            return "Your franchise agreement with \(f["brandName"].isNull ? "the franchisor" : f["brandName"].string) requires its approved supplier for this."
        }
        return nil
    }

    public static func franchiseStandard(_ co: Company, input: String) -> SupplierSwitch? {
        let f = co.value(CompanyKey.franchisee)
        guard f["fran"].bool, !f["supStd"][input].isNull else { return nil }
        return decode(f["supStd"][input])
    }

    static func problem(_ s: GameState, _ d: GameData, store co: Company, input: String, _ change: SupplierSwitch) -> String? {
        switch change {
        case .outside:
            return SupplyKinds.kind(input) != nil && SupplyKinds.kindsFor(co).contains(where: { $0.id == input }) ? nil : "This business does not buy that input."
        case .businessCustomer(let aid):
            guard SupplyKinds.kindsFor(co).contains(where: { $0.id == input }) else { return "This business does not buy that input." }
            guard let c = AccountSupply.candidates(s, buyer: co.id, kind: input, data: d).first(where: { $0.accountID == aid }) else { return "That business customer is not available." }
            return c.canBuy ? nil : "They do not know this business well enough yet."
        }
    }

    public static func inputTitle(_ input: String) -> String { SupplyKinds.kind(input)?.name.lowercased() ?? input }
}
