import Foundation
import GameCore
import Countries
import Finance

enum ManagerStore {
    static let reviewWeeks = 4
    static let priceStep = 0.05
    static let steadyKnownEnough = 26.0
    static let knownEnoughGrowing = 70.0
    static let steadyAdBudget = 1500.0

    static func awarenessGoal(_ co: Company) -> Double { ManagerModel.direction(of: co) == .grow ? knownEnoughGrowing : steadyKnownEnough }

    static func week(_ s: inout GameState, _ ci: Int, manager n: Person, quality q: Double, _ bd: Trade, utilisation util: Double, data: GameData, tables: MarketingTables? = nil) {
        guard s.companies[ci].status == .open else { return }
        let co = s.companies[ci]
        guard (s.week + co.id) % reviewWeeks == 0 else { return }
        pricing(&s, ci, data: data)
        guard ManagerModel.authority(of: co).actsAlone else { return }
        marketing(&s, ci, bd, utilisation: util, data: data, tables: tables)
    }

    static func pricing(_ s: inout GameState, _ ci: Int, data: GameData, approved: Bool = false) {
        let co = s.companies[ci]
        guard case .manager = SalesItems.priceSetter(s, co) else { return }
        let dir = ManagerModel.direction(of: co)
        let target = 1 + Double(dir?.priceSteps ?? 0) * priceStep
        var moves: [(id: String, name: String, price: Double, up: Bool)] = []
        for row in SalesItems.rows(s, companyID: co.id, data: data) where row.marketPrice > 0 && row.discountPercent == 0 {
            guard SalesItems.refusal(s, companyID: co.id, itemID: row.id, data: data) == nil else { continue }
            let now = row.price / row.marketPrice
            guard abs(now - target) > 0.01 else { continue }
            let next = now < target ? min(target, now + priceStep) : max(target, now - priceStep)
            moves.append((row.id, row.name, row.marketPrice * next, next > now))
        }
        guard !moves.isEmpty else { return }
        let why = dir?.priceReason ?? "to stay at the market price"
        let raised = moves.filter { $0.up }.map { $0.name }, lowered = moves.filter { !$0.up }.map { $0.name }
        if !approved {
            switch ManagerModel.gate(s, co, power: .prices, priceChange: priceStep, data: data) {
            case .go: break
            case .ask:
                let names = list(moves.map { $0.name })
                ManagerModel.askOwner(&s, companyIndex: ci, kind: "price", cost: 0, title: "Change prices at \(co.name)", reason: "one step on \(names) \(why)", data: data)
                return
            case .hold: return
            }
        }
        func apply(up: Bool) -> Double? {
            let before = s
            for m in moves where m.up == up { SalesItems.setPrice(&s, companyID: co.id, itemID: m.id, price: m.price, data: data) }
            return WeekEstimate.gain(from: before, to: s, companyID: co.id, data: data)
        }
        let raisedGain = raised.isEmpty ? nil : apply(up: true)
        let loweredGain = lowered.isEmpty ? nil : apply(up: false)
        if !raised.isEmpty { ManagerModel.recordAction(&s, companyIndex: ci, kind: "price", title: "Raised the price of \(list(raised))", reason: "one step \(why)", gain: raisedGain) }
        if !lowered.isEmpty { ManagerModel.recordAction(&s, companyIndex: ci, kind: "price", title: "Lowered the price of \(list(lowered))", reason: "one step \(why)", gain: loweredGain) }
    }

    static func list(_ names: [String]) -> String {
        names.count <= 2 ? names.joined(separator: " and ") : "\(names[0]), \(names[1]) and \(names.count - 2) more"
    }

    static func weeklyCeiling(_ co: Company) -> Double {
        ManagerModel.recentMonthlyRevenue(co) * marketingShare(co) * 12 / 52
    }
    static func marketingShare(_ co: Company) -> Double { ManagerModel.direction(of: co)?.marketingShare ?? ManagerModel.Direction.steadyMarketingShare }

    static func marketing(_ s: inout GameState, _ ci: Int, _ bd: Trade, utilisation util: Double, data: GameData, tables: MarketingTables? = nil, approved: Bool = false) {
        let co = s.companies[ci]
        if !approved && ManagerModel.asksFirst(co, kind: "ads") {
            var trial = s
            marketing(&trial, ci, bd, utilisation: util, data: data, tables: tables, approved: true)
            if trial.companies[ci].value(CompanyKey.marketing) != co.value(CompanyKey.marketing), let planned = ManagerModel.actions(trial.companies[ci]).last {
                ManagerModel.askOwner(&s, companyIndex: ci, kind: "ads", cost: 0, title: "Change the ads at \(co.name)", reason: planned.reason, data: data)
            }
            return
        }
        let start = s
        func gain(_ channel: String, from old: Double, to new: Double) -> Double? {
            guard let tables, let a = Marketing.estimate(co, channel: channel, weeklyBudget: old, state: start, data: data, tables: tables),
                  let b = Marketing.estimate(co, channel: channel, weeklyBudget: new, state: start, data: data, tables: tables) else { return nil }
            return b.netPerWeek - a.netPerWeek
        }
        let ch = bd.audience > 0.5 ? "google" : "meta"
        guard FranchiseStandards.campaignRefusal(co, channel: ch) == nil else { return }
        let cur = World(state: s, data: data).currency(co)
        var mkt = co.value(CompanyKey.marketing)
        let others = mkt.object.filter { $0.key != ch }.sorted(by: { $0.key < $1.key }).reduce(0.0) { $0 + $1.value["b"].double }
        let room = weeklyCeiling(co) - others
        let now = mkt[ch]["b"].double
        let steps = ManagerModel.marketingSteps(ch, cur)
        let name = ch == "google" ? "search" : "social"
        let share = Int(saturating: jsRound(marketingShare(co) * 100))
        if now > 0 && now > room {
            guard Double(s.week) >= (mkt[ch]["lock"].isNull ? 0 : mkt[ch]["lock"].double) else { return }
            if let lower = steps.last(where: { $0 <= room }) {
                mkt[ch]["b"] = .number(lower)
                ManagerModel.recordAction(&s, companyIndex: ci, kind: "ads", title: "Cut \(name) ads to \(cur.amount(lower)) a week", weekly: now - lower, reason: "to stay under \(Figures.percentPoints(Double(share), decimals: 0)) of revenue", gain: gain(ch, from: now, to: lower))
            } else {
                mkt = Marketing.removing(mkt, ch)
                ManagerModel.recordAction(&s, companyIndex: ci, kind: "ads", title: "Stopped the \(name) ads", weekly: now, reason: "to stay under \(Figures.percentPoints(Double(share), decimals: 0)) of revenue", gain: gain(ch, from: now, to: 0))
            }
            s.companies[ci].set(CompanyKey.marketing, mkt)
            return
        }
        let top = ManagerModel.direction(of: co) == .grow ? Double.infinity : cur.scaledPrice(steadyAdBudget)
        guard co.awareness < awarenessGoal(co), util < 0.95, s.cash > ManagerModel.weekCost(s, co, data: data) * 6, let next = steps.first(where: { $0 > now }), next <= room, next <= top else { return }
        if mkt[ch].isNull { mkt[ch] = .object(["b": .number(next), "since": .number(Double(s.week)), "lock": .number(Double(s.week + 4)), "by": .string(Marketing.managerMark)]) } else { mkt[ch]["b"] = .number(next) }
        s.companies[ci].set(CompanyKey.marketing, mkt)
        ManagerModel.recordAction(&s, companyIndex: ci, kind: "ads", title: "\(now > 0 ? "Raised" : "Started") \(name) ads\(now > 0 ? " to" : " at") \(cur.amount(next)) a week", weekly: now - next, reason: "only \(Figures.percentPoints(co.awareness, decimals: 0)) of people know us and the ceiling is \(Figures.percentPoints(Double(share), decimals: 0)) of revenue", gain: gain(ch, from: now, to: next))
    }
}
