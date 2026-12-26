import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

enum GroupSection: String, CaseIterable, Hashable {
    case overview = "Overview", board = "Boardroom", owners = "Owners"
    var key: String {
        switch self {
        case .overview: return "overview"
        case .board: return "boardroom"
        case .owners: return "owners"
        }
    }

    static func from(key: String) -> GroupSection {
        switch key {
        case "boardroom", "board": return .board
        case "owners", "ownership", "money": return .owners
        default: return .overview
        }
    }
}

struct GroupEntity: Identifiable, Equatable {
    var id: String
    var companyID: Int
    var name: String
    var kind: String
    var value: Double
    var hasChange: Bool
    var changeAmount: Double
    var changeShare: Double?
    var members: [Int]
    var profit: Double = 0
    var trend: [Double] = []
    var yourValue: Double = 0
    var ownership: Double = 100
    var sales: Double = 0

    var ownsPart: Bool { ownership < 99.5 }
}

enum GroupEntities {
    static func change(_ e: GameEngine, ids: [Int], values: [Int: Double], days: Int, hist: DayHistory? = nil) -> (amount: Double, share: Double?)? {
        let h: DayHistory = hist ?? e.dayHistory
        var amount: Double = 0
        var earlier: Double = 0
        var any = false
        for id in ids {
            guard let c = DayHistory.change(h.perCompany[id] ?? [], days: days) else { continue }
            any = true
            amount += c.amount
            earlier += (values[id] ?? 0) - c.amount
        }
        if !any { return nil }
        return (amount, earlier > 1 ? amount / earlier : nil)
    }

    private static func make(_ e: GameEngine, id: String, companyID: Int, name: String, kind: String, ids: [Int], members: [Int], values: [Int: Double], days: Int, hist: DayHistory) -> GroupEntity {
        var total: Double = 0
        for i in ids { total += values[i] ?? 0 }
        let ch = change(e, ids: ids, values: values, days: days, hist: hist)
        var profit: Double = 0
        var sales: Double = 0
        var yours: Double = 0
        for i in ids {
            let month = e.businessResults(companyID: i)?.lastThirtyDays
            profit += month?.estimatedProfit ?? 0
            sales += month?.sales ?? 0
            yours += (values[i] ?? 0) * (e.state.company(i)?.ownership ?? 100) / 100
        }
        return GroupEntity(id: id, companyID: companyID, name: name, kind: kind, value: total,
                           hasChange: ch != nil, changeAmount: ch?.amount ?? 0, changeShare: ch?.share, members: members,
                           profit: profit, trend: series(hist, ids: ids), yourValue: yours,
                           ownership: e.state.company(companyID)?.ownership ?? 100, sales: sales)
    }

    static func series(_ h: DayHistory, ids: [Int]) -> [Double] {
        let all: [[Double]] = ids.compactMap { (i: Int) -> [Double]? in h.perCompany[i] }
        let n: Int = all.map { (s: [Double]) -> Int in s.count }.max() ?? 0
        guard n >= 2 else { return [] }
        var out: [Double] = Array(repeating: 0, count: n)
        for s in all {
            let off: Int = n - s.count
            for (k, v) in s.enumerated() { out[off + k] += v }
        }
        return out
    }

    static func build(_ e: GameEngine, days: Int = 30) -> [GroupEntity] {
        let st: GameState = e.state
        let hist: DayHistory = e.dayHistory
        let live: [Company] = st.companies.filter { (c: Company) -> Bool in c.status.isLive }
        var values: [Int: Double] = [:]
        for c in live { values[c.id] = Valuation.companyValue(c, state: st, trades: e.data.catalog) }
        var top: [GroupEntity] = []
        for c in live {
            let franchisee: Bool = LaterFeatures.offers(.franchise) && !c.value("franchise").isNull
            let places: Int = st.locationCount(ofBusiness: c.id)
            var kind: String = (franchisee ? "Franchise \u{00B7} " : "") + "\(e.tradeName(c)) \u{00B7} \(e.cityName(c))"
            if places > 1 { kind += " \u{00B7} \(places) locations" }
            top.append(make(e, id: "co\(c.id)", companyID: c.id, name: c.name, kind: kind, ids: [c.id], members: [c.id], values: values, days: days, hist: hist))
        }
        top.sort { (a: GroupEntity, b: GroupEntity) -> Bool in a.value > b.value }
        return top
    }

    @MainActor static func cached(_ store: GameStore, live: Bool = true) -> [GroupEntity]? {
        if !live, let held = store.keptSummaries["groupEntities"] as? [GroupEntity] { return held }
        let made: [GroupEntity]? = store.memo("groupEntities") { build($0) }
        if let made { store.keptSummaries["groupEntities"] = made }
        return made
    }

    static func find(_ list: [GroupEntity], companyID: Int) -> GroupEntity? {
        if let own = list.first(where: { (g: GroupEntity) -> Bool in g.companyID == companyID }) { return own }
        return list.first(where: { (g: GroupEntity) -> Bool in g.members.contains(companyID) })
    }
}
