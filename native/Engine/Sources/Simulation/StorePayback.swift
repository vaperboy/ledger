import Foundation
import GameCore
import Businesses
import Finance
import Countries

public struct StorePayback: Equatable, Sendable {
    public var cost: Double
    public var earned: Double
    public var percent: Int
    public var monthsLeft: Int?
    public var text: String
    public var monthly: Double? = nil

    public var isPaying: Bool { earned < cost }

    static let key = "payback"
    static let paceDays = 56
    static let fewestPaceDays = 7
    static let mostMonths = 600
    static let freshWeeks = 1

    static func id(_ companyID: Int, _ building: Int) -> String { "\(companyID)|\(building)" }

    static func store(_ s: GameState) -> [String: JSONValue] { (s.rest[key] ?? .object([:])).object }

    static func open(_ s: inout GameState, companyID: Int, building: Int, cost: Double) {
        guard cost > 0 else { return }
        var all = store(s)
        all[id(companyID, building)] = .object(["c": .number(cost), "e": 0, "d": .array([])])
        s.rest[key] = .object(all)
    }

    static func openingCost(_ s: GameState, companyID: Int) -> Double {
        -AccountingLedger.rows(s, businessID: companyID)
            .filter { $0.amount < 0 && $0.category != "cogs" && $0.category != "tax" }
            .reduce(0) { $0 + $1.amount }
    }

    static func day(_ s: inout GameState, data: GameData) {
        for co in s.companies where co.status.isLive {
            guard let facts = s.transient.dayFacts[co.id] else { continue }
            let home = s.premises(of: co).building?.id ?? 0
            if let opened = co.openedWeek, co.status == .open, opened >= s.week - freshWeeks, store(s)[id(co.id, home)] == nil {
                open(&s, companyID: co.id, building: home, cost: openingCost(s, companyID: co.id))
            }
            var all = store(s)
            let mine = all.keys.filter { $0.hasPrefix("\(co.id)|") }
            guard !mine.isEmpty else { continue }
            var shares = PlaceFigures.day(s, companyID: co.id, made: facts.made, data: data)
            if shares.isEmpty { shares = [(building: home, profit: facts.made)] }
            let standing = Set(shares.map { id(co.id, $0.building) })
            for gone in mine where !standing.contains(gone) { all[gone] = nil }
            for share in shares {
                let key = id(co.id, share.building)
                guard var record = all[key]?.object else { continue }
                record["e"] = .number((record["e"]?.double ?? 0) + share.profit)
                record["d"] = .array(Array(((record["d"]?.array ?? []) + [.number(share.profit)]).suffix(paceDays)))
                all[key] = .object(record)
            }
            s.rest[self.key] = .object(all)
        }
    }

    static func make(cost: Double, earned: Double, days: [Double], currency: Currency) -> StorePayback {
        var out = StorePayback(cost: cost, earned: earned, percent: 0, monthsLeft: nil, text: "")
        let recent = days.suffix(Int(PlaceFigures.daysPerMonth))
        if recent.count >= fewestPaceDays { out.monthly = recent.reduce(0, +) / Double(recent.count) * PlaceFigures.daysPerMonth }
        if earned >= cost {
            out.percent = 100
            out.text = "Paid back in full. It has earned \(currency.change(earned))."
            return out
        }
        if earned <= 0 {
            out.text = "Not paying back yet: \(currency.change(earned)) so far."
            return out
        }
        out.percent = Int(saturating: (earned / cost * 100).rounded(.down))
        let head = "Paid back \(out.percent)%"
        guard days.count >= fewestPaceDays else {
            out.text = head + ", too soon to say how long."
            return out
        }
        let month = out.monthly ?? 0
        guard month > 0 else {
            out.text = head + ". It is losing money right now."
            return out
        }
        let months = Int(saturating: ((cost - earned) / month).rounded(.up))
        if months > mostMonths {
            out.text = head + ", more than 50 years left."
            return out
        }
        out.monthsLeft = max(1, months)
        out.text = head + ", about \(max(1, months)) \(months <= 1 ? "month" : "months") left."
        return out
    }
}

public extension GameEngine {
    private func payback(_ records: [JSONValue], companyID: Int) -> StorePayback? {
        guard !records.isEmpty, let co = state.company(companyID) else { return nil }
        let days = records.map { $0["d"].array.map { $0.double } }
        let longest = days.map(\.count).max() ?? 0
        let together: [Double] = (0..<longest).map { back in days.reduce(0) { $0 + ($1.count > back ? $1[$1.count - 1 - back] : 0) } }
        return StorePayback.make(cost: records.reduce(0) { $0 + $1["c"].double }, earned: records.reduce(0) { $0 + $1["e"].double },
                                 days: together, currency: currency(for: co))
    }

    func storePayback(companyID: Int, building: Int) -> StorePayback? {
        payback(StorePayback.store(state)[StorePayback.id(companyID, building)].map { [$0] } ?? [], companyID: companyID)
    }

    func companyPayback(companyID: Int) -> StorePayback? {
        let records = StorePayback.store(state).filter { $0.key.hasPrefix("\(companyID)|") }.sorted { $0.key < $1.key }.map(\.value)
        return payback(records.filter { $0["e"].double < $0["c"].double }, companyID: companyID)
    }

    func companyStorePaybacks(companyID: Int) -> [(building: Int, payback: StorePayback)] {
        StorePayback.store(state).keys.filter { $0.hasPrefix("\(companyID)|") }.sorted().compactMap { key in
            guard let building = Int(key.drop { $0 != "|" }.dropFirst()), let p = storePayback(companyID: companyID, building: building) else { return nil }
            return (building: building, payback: p)
        }
    }
}
