import Foundation
import GameCore
import Countries

public enum Authority: Int, CaseIterable, Comparable, Sendable {
    case asksFirst = 0, withinBudget, fullTrust

    public static func < (a: Authority, b: Authority) -> Bool { a.rawValue < b.rawValue }

    public var title: String {
        switch self { case .asksFirst: return "Asks first"; case .withinBudget: return "Within budget"; case .fullTrust: return "Full trust" }
    }

    public var text: String {
        switch self { case .asksFirst: return "asks you first"; case .withinBudget: return "decides within the weekly budget"; case .fullTrust: return "decides on their own" }
    }

    public var actsAlone: Bool { self != .asksFirst }

    public static func of(_ rec: JSONValue) -> Authority {
        if !rec["bud"].isNull { return Authority(rawValue: min(2, max(0, rec["bud"].int))) ?? .withinBudget }
        return nearest(level: rec["lvl"].int, buy: rec["buy"].double)
    }

    static func isChosen(_ rec: JSONValue) -> Bool { rec["chosen"].bool || rec["set22"].bool }

    public static func nearest(level: Int, buy: Double) -> Authority {
        if level >= 2 { return .fullTrust }
        if level == 1 { return buy > 0 ? .withinBudget : .asksFirst }
        return .asksFirst
    }

    static let retiredKeys: Set<String> = ["lvl", "buy", "hire", "ad", "set22"]

    public static func write(_ a: Authority, into rec: inout JSONValue) {
        var o = rec.object.filter { !retiredKeys.contains($0.key) }
        o["bud"] = .number(Double(a.rawValue))
        rec = .object(o)
    }

    static func record(_ a: Authority, chosen: Bool, keeping old: JSONValue) -> JSONValue {
        var o: [String: JSONValue] = [:]
        if !old["wb"].isNull { o["wb"] = old["wb"] }
        if !old["svc"].isNull { o["svc"] = old["svc"] }
        o["bud"] = .number(Double(a.rawValue))
        o["chosen"] = .bool(chosen)
        return .object(o)
    }

    static var initialAuth: JSONValue { record(.asksFirst, chosen: false, keeping: .null) }

    public static func migrate(_ s: inout GameState) {
        ManagerModel.retireLegacyProposals(&s)
        for i in s.companies.indices {
            let a = s.companies[i].value(CompanyKey.authority)
            if !a.isNull {
                let rewritten = record(of(a), chosen: isChosen(a), keeping: a)
                if rewritten != a { s.companies[i].set(CompanyKey.authority, rewritten) }
            }
            if !s.companies[i].value("mgrLog").isNull { s.companies[i].set("mgrLog", .null) }
        }
    }
}

public extension ManagerModel {
    static func authority(of co: Company) -> Authority { Authority.of(co.value(CompanyKey.authority)) }

    static func setAuthority(_ s: inout GameState, companyID: Int, authority: Authority) {
        guard let ci = s.companyIndex(companyID) else { return }
        s.companies[ci].set(CompanyKey.authority, Authority.record(authority, chosen: true, keeping: s.companies[ci].value(CompanyKey.authority)))
    }
}
