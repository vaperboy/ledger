import XCTest
import Foundation
import GameCore
import Countries
import Finance
@testable import Businesses
import Employees
@testable import Simulation

enum Lever: String, CaseIterable {
    case price, quality, local, staffing, pay, marketing, tradeHours, ownerHours, location, equipment, manager

    static let core: [Lever] = [.price, .quality, .staffing, .location]
}

enum Verdict: String { case matters, weak, luck, dead }

struct Choices: Equatable {
    var price = 1.0
    var knob: Int? = nil
    var hoursKnob: Int? = nil
    var local = false
    var staffing = 1.0
    var pay = 1.0
    var marketing = 1
    var ownerHours = 40.0
    var location = 1
    var equipment = 1
    var manager: Bool? = nil
    var rivals: Int? = nil
    var rivalPrice = 1.0
}

struct Run {
    var profit = 0.0
    var revenue = 0.0
    var customers = 0.0
    var days: [Int] = []
}

struct LeverResult {
    var trade: String
    var lever: Lever
    var labels: [String]
    var profit: [[Double]]
    var customers: [[Double]]
    var revenue: Double

    static func mean(_ a: [Double]) -> Double { a.reduce(0, +) / Double(max(1, a.count)) }
    static func sd(_ a: [Double]) -> Double {
        let m = mean(a)
        return (a.reduce(0) { $0 + ($1 - m) * ($1 - m) } / Double(max(1, a.count - 1))).squareRoot()
    }

    var profitMeans: [Double] { profit.map(Self.mean) }
    var best: Int { profitMeans.indices.max { profitMeans[$0] < profitMeans[$1] } ?? 0 }
    var worst: Int { profitMeans.indices.min { profitMeans[$0] < profitMeans[$1] } ?? 0 }

    func separated(_ values: [[Double]], scale: Double) -> Verdict {
        let means = values.map(Self.mean)
        guard let hi = means.indices.max(by: { means[$0] < means[$1] }), let lo = means.indices.min(by: { means[$0] < means[$1] }) else { return .dead }
        let spread = means[hi] - means[lo]
        if spread <= 0.01 * max(1, scale) { return .dead }
        let paired = zip(values[hi], values[lo]).map { $0 - $1 }
        let t = Self.mean(paired) / max(1e-9, Self.sd(paired) / Double(paired.count).squareRoot())
        if t < 2 { return spread >= 0.03 * max(1, scale) ? .luck : .dead }
        return spread >= 0.03 * max(1, scale) && t >= 3 ? .matters : .weak
    }

    var verdict: Verdict {
        let money = separated(profit, scale: revenue)
        let people = separated(customers, scale: customers.map(Self.mean).max() ?? 1)
        for found in [Verdict.matters, .weak, .luck] where money == found || people == found { return found }
        return .dead
    }

    var winsEverySeed: Int? {
        let b = best
        for seed in profit[b].indices where profit.indices.contains(where: { $0 != b && profit[$0][seed] >= profit[b][seed] }) { return nil }
        return b
    }
}

enum DecisionsProbe {
    static let country = "UK"
    static let years = 2

    static var environment: [String: String] { ProcessInfo.processInfo.environment }

    static func catalog() throws -> TradeCatalog { try GameEngine.loadResources().0.catalog }

    static func trades() throws -> [Trade] {
        let data = try GameEngine.loadResources().0
        let banned = data.countries[country].map { c in Set(data.catalog.all.map(\.id).filter { CompanySetup.banReason($0, country: c) != nil }) } ?? []
        return data.catalog.all.filter { SpecialFamilies.isStartable($0) && !banned.contains($0.id) }.sorted { $0.id < $1.id }
    }

    static func hoursKnob(_ bd: Trade) -> Knob? { bd.knobs.first { $0.id == "hrs" && $0.options.count > 1 } }
    static func qualityKnob(_ bd: Trade) -> Knob? { bd.knobs.first { $0.id != "hrs" && !$0.isMulti && $0.options.count > 1 } }

    static func standing(_ o: KnobOption) -> Double {
        (o.effects["t"] ?? 1) * 10 + (o.effects["q"] ?? 0) * 0.1 + (o.effects["c"] ?? 0) + (o.effects["w"] ?? 0) * 1e-6
    }

    static func ladder(_ k: Knob) -> [Int] { k.options.indices.sorted { (standing(k.options[$0]), $0) < (standing(k.options[$1]), $1) } }

    static func settings(_ lever: Lever, _ bd: Trade) -> [(label: String, choices: Choices)] {
        func with(_ change: (inout Choices) -> Void) -> Choices { var c = Choices(); change(&c); return c }
        switch lever {
        case .price: return [("low", with { $0.price = 0.8 }), ("fair", Choices()), ("high", with { $0.price = 1.25 })]
        case .quality:
            guard let k = qualityKnob(bd) else { return [] }
            return ladder(k).map { i in (k.options[i].id, with { $0.knob = i }) }
        case .local:
            guard CompanyWeek.sellsByDemand(bd), LocalGoods.plan(Company(raw: ["type": .string(bd.id)]), bd) != nil else { return [] }
            return [("imported", Choices()), ("local", with { $0.local = true })]
        case .staffing:
            guard !bd.hasTrait("noStaff"), bd.family != "rent", !bd.standardStaff.isEmpty else { return [] }
            let lean = hiredHeads(bd) > 0 ? [("lean", with { $0.staffing = 0.5 })] : []
            return lean + [("standard", Choices()), ("heavy", with { $0.staffing = 1.6 })]
        case .pay:
            guard !bd.hasTrait("noStaff"), bd.family != "rent", hiredHeads(bd) > 0 else { return [] }
            return [("under", with { $0.pay = 0.85 }), ("market", Choices()), ("over", with { $0.pay = 1.2 })]
        case .marketing: return [("none", with { $0.marketing = 0 }), ("cheap", Choices()), ("medium", with { $0.marketing = 2 }), ("heavy", with { $0.marketing = 3 })]
        case .tradeHours:
            guard let k = hoursKnob(bd) else { return [] }
            return k.options.indices.map { i in (k.options[i].id, with { $0.hoursKnob = i }) }
        case .ownerHours:
            guard bd.ownerFTE > 0 else { return [] }
            return [("h20", with { $0.ownerHours = 20; $0.manager = false }), ("h40", with { $0.manager = false }), ("h60", with { $0.ownerHours = 60; $0.manager = false })]
        case .location: return [("poor", with { $0.location = 0 }), ("average", Choices()), ("prime", with { $0.location = 2 })]
        case .equipment:
            guard bd.equipment.contains(where: { $0.cost > 0 }) else { return [] }
            return [("bare", with { $0.equipment = 0 }), ("standard", Choices()), ("extra", with { $0.equipment = 2 })]
        case .manager:
            guard !bd.hasTrait("noStaff") else { return [] }
            return [("owner", with { $0.manager = false }), ("manager", with { $0.manager = true })]
        }
    }

    static func hiredHeads(_ bd: Trade) -> Int {
        Int(bd.standardStaff.reduce(0) { $0 + $1.count }) - (bd.ownerFillsFirstPost ? 1 : 0)
    }

    static func walkIn(_ bd: Trade) -> Bool { bd.premisesKind.map(Competition.isFootTraffic) ?? false }

    static func city(_ bd: Trade, _ c: Choices, _ s: GameState, _ data: GameData) -> String {
        guard bd.premisesKind == nil || bd.premisesKind == "home" || bd.premisesKind == "none", let cities = data.countries[country]?.cities else { return s.player.cityID }
        let ranked = cities.sorted { ($0.demand, $0.id) < ($1.demand, $1.id) }
        guard !ranked.isEmpty else { return s.player.cityID }
        return ranked[[0, ranked.count / 2, ranked.count - 1][c.location]].id
    }

    static func found(_ e: inout GameEngine, _ bd: Trade, _ c: Choices) -> Int {
        var id = 0
        e.update { s, data, ctx in
            Ledger.move(&s, 20_000_000_000, why: "Test funds")
            let cityID = city(bd, c, s, data)
            let size = data.countries[country]?.city(s.player.cityID).map { CompanySetup.recommendedSize(bd, city: $0) }
            guard case .success(let i) = CompanySetup.create(&s, tradeID: bd.id, cityID: cityID, size: size, data: data, context: ctx) else { return }
            id = i
            let estimate = CompanySetup.estimate(tradeID: bd.id, cityID: cityID, size: size ?? 1, state: s, data: data)
            Payments.injectCash(&s, companyID: id, amount: (estimate?.total ?? 1_000_000) * 2)
            applyKnobs(&s, id, bd, c)
            if let kind = bd.premisesKind, kind != "none", kind != "home", let ci = s.companyIndex(id) {
                let offered = CompanySetup.listings(for: s.companies[ci], bd, World(state: s, data: data))
                if !offered.isEmpty { _ = CompanySetup.setPremises(&s, companyID: id, listing: offered[min(offered.count - 1, c.location * 2)], data: data) }
            }
            var options = CompanySetup.SetupOptions()
            options.optionalEquipment = c.equipment > 0
            _ = CompanySetup.quickSetupReport(&s, companyID: id, data: data, options: options)
            if c.equipment == 2 {
                for spec in bd.equipment where spec.cost > 0 && spec.id != "fit" && spec.standardCount > 0 {
                    let size = s.company(id)?.size ?? 1
                    let extra = max(1, jsRound(spec.standardCount * size * 0.5))
                    _ = CompanySetup.buyEquipment(&s, companyID: id, equipmentID: spec.id, quantity: extra, data: data)
                }
            }
            if let ci = s.companyIndex(id) {
                for item in SalesItems.choices(s.companies[ci], bd).dropFirst().filter({ ProductNeeds.refusal(s, companyID: id, itemName: $0.name, isCore: false, data: data) == nil }).prefix(2) {
                    SalesItems.setOffered(&s, companyID: id, itemID: item.id, on: true)
                }
                s.companies[ci].set("chose", 1)
                s.companies[ci].ownerHours = c.ownerHours
                s.rest["ownHrsFixed"] = true
            }
            let large = bd.ownerFTE == 0 || bd.standardStaff.reduce(0) { $0 + $1.count } >= 4
            if c.manager ?? large, !bd.hasTrait("noStaff"), let co = s.company(id), co.managerID == nil {
                for _ in 0..<6 {
                    let candidate = ManagerModel.generateCandidate(company: s.company(id), type: bd.managerType, state: &s, data: data)
                    if ManagerModel.hire(&s, personID: candidate.id, companyID: id, monthlyWage: candidate.askingMonthlyWage * 1.2, data: data) == .ok { break }
                }
            }
        }
        return id
    }

    static func applyKnobs(_ s: inout GameState, _ id: Int, _ bd: Trade, _ c: Choices) {
        guard let i = s.companyIndex(id) else { return }
        var selected = s.companies[i].value(CompanyKey.knobs).object
        if let option = c.knob, let k = qualityKnob(bd) { selected[k.id] = .number(Double(option)) }
        if let option = c.hoursKnob, let k = hoursKnob(bd) { selected[k.id] = .number(Double(option)) }
        s.companies[i].set(CompanyKey.knobs, .object(selected))
    }

    static let campaigns: [[String: Int]] = [[:], ["flyer": 1, "mail": 1], ["google": 1, "meta": 1, "seo": 1], ["google": 3, "meta": 3, "seo": 3]]

    static func marketing(_ e: inout GameEngine, _ id: Int, level: Int) {
        for (key, option) in campaigns[level].sorted(by: { $0.key < $1.key }) {
            guard let options = e.marketing.channels[key]?.budgetOptions, !options.isEmpty else { continue }
            _ = e.setCampaign(companyID: id, channel: key, weeklyBudget: options[min(option, options.count - 1)])
        }
    }

    static func targets(_ bd: Trade, _ co: Company, factor: Double) -> [(role: String, count: Int)] {
        var team = CompanySetup.openingStaff(bd, co, size: co.size)
        if CompanySetup.ownerFillsPost(co, bd), !team.isEmpty { team[0].count = max(0, team[0].count - 1) }
        return team.map { need in
            let n = Double(need.count)
            var wanted = need.count
            if factor < 1 { wanted = Int((n * factor).rounded(.down)) }
            if factor > 1 { wanted = max(need.count + 1, Int((n * factor).rounded(.up))) }
            return (role: need.role, count: wanted)
        }
    }

    static func staff(_ s: inout GameState, _ id: Int, _ bd: Trade, _ c: Choices, data: GameData) {
        guard !bd.hasTrait("noStaff"), bd.family != "rent", let ci = s.companyIndex(id) else { return }
        for need in targets(bd, s.companies[ci], factor: c.staffing) {
            var have = s[staffAt: ci].filter { $0.role == need.role }
            if have.count < need.count { _ = CompanySetup.hireTeam(&s, companyID: id, needs: [(role: need.role, count: need.count - have.count)], data: data) }
            have = s[staffAt: ci].filter { $0.role == need.role }
            if have.count > need.count {
                let extra = Set(have.suffix(have.count - need.count).map(\.id))
                s[staffAt: ci] = s[staffAt: ci].filter { !extra.contains($0.id) }
            }
        }
        guard c.pay != 1 else { return }
        var team = s[staffAt: ci]
        for k in team.indices where !team[k].isManager && !team[k].value("probePay").bool {
            team[k].monthlyWage *= c.pay
            team[k].set("probePay", true)
        }
        s[staffAt: ci] = team
    }

    static func prices(_ s: inout GameState, _ id: Int, _ bd: Trade, _ c: Choices, data: GameData) {
        SalesItems.setPricesTakenBack(&s, companyID: id, true)
        let limits = SalesItems.range(for: bd)
        SalesItems.mutate(&s, companyID: id, data: data) { list in
            for k in list.indices { list[k].priceMultiplier = clamp(c.price, limits.lowerBound, limits.upperBound) }
        }
    }

    static func rivals(_ s: inout GameState, _ id: Int, _ c: Choices) {
        guard let count = c.rivals, let co = s.company(id), var markets = s.rest[StateKey.cityMarkets] else { return }
        let key = co.type + "|" + co.cityID
        guard !markets[key].isNull else { return }
        markets[key]["n"] = .number(Double(count))
        markets[key]["str"] = .number(count == 0 ? 0 : 1)
        markets[key]["pi"] = .number(c.rivalPrice)
        markets[key]["dis"] = JSONValue.null
        s.rest[StateKey.cityMarkets] = markets
    }

    static func play(_ bd: Trade, seed: Int, _ c: Choices, days total: Int = 52 * 7 * years) throws -> Run {
        var e = try GameEngine.newTestGame(countryCode: country, playerName: "T", seed: seed)
        let id = found(&e, bd, c)
        var run = Run()
        guard id != 0 else { return run }
        marketing(&e, id, level: c.marketing)
        for day in 0..<total {
            drained {
                if day % 7 == 0 {
                    e.markOwnerAction(id)
                    e.update { s, data, _ in
                        guard let co = s.company(id), co.status.isLive else { return }
                        staff(&s, id, bd, c, data: data)
                        prices(&s, id, bd, c, data: data)
                        if c.local { for item in SalesItems.items(s.company(id)!, bd) where !item.isLocal { LocalGoods.setLocal(&s, companyID: id, itemID: item.id, true, data: data) } }
                        rivals(&s, id, c)
                        if let i = s.companyIndex(id), s.companies[i].managerID == nil { s.companies[i].ownerHours = c.ownerHours }
                    }
                }
                e.nextDay()
                e.payTaxBillIfAffordable()
                for m in e.openDecisions where m.actionID.hasPrefix("pay29") { e.answer(messageID: m.id, option: 0) }
                if let co = e.state.company(id), co.status.isLive, e.state.cash < -50_000 {
                    let top = -e.state.cash + 100_000
                    e.update { s, _, _ in Payments.injectCash(&s, companyID: id, amount: top) }
                }
                guard let co = e.state.company(id) else { return }
                run.days.append(Int((e.state.cash + e.state.companies.reduce(0) { $0 + $1.lastWeekRevenue }).rounded()))
                if day % 7 == 6, day >= total / 2 { run.customers += co.lastWeek.units; run.revenue += co.lastWeekRevenue }
            }
        }
        if let co = e.state.company(id) { run.profit = co.activityHistory.suffix(12).reduce(0) { $0 + $1.profit } }
        return run
    }

    static func drained(_ body: () -> Void) {
        #if canImport(ObjectiveC)
        autoreleasepool(invoking: body)
        #else
        body()
        #endif
    }

    static func measure(_ bd: Trade, lever: Lever, seeds: [Int], cache: inout [String: Run]) throws -> LeverResult? {
        let options = settings(lever, bd)
        guard options.count > 1 else { return nil }
        var result = LeverResult(trade: bd.id, lever: lever, labels: options.map(\.label), profit: [], customers: [], revenue: 0)
        for (index, option) in options.enumerated() {
            var profit: [Double] = [], customers: [Double] = [], revenue: [Double] = []
            for seed in seeds {
                let key = "\(seed):\(option.choices)"
                let run = try cache[key] ?? play(bd, seed: seed, option.choices)
                cache[key] = run
                profit.append(run.profit); customers.append(run.customers); revenue.append(run.revenue)
            }
            result.profit.append(profit); result.customers.append(customers)
            if index == 0 || LeverResult.mean(revenue) > result.revenue { result.revenue = LeverResult.mean(revenue) }
        }
        if lever == .pay, result.profit.allSatisfy({ $0 == result.profit[0] }) { return nil }
        return result
    }

    static func line(_ r: LeverResult) -> String {
        let cells = r.labels.indices.map { "\(r.labels[$0])=\(Int(LeverResult.mean(r.profit[$0])))/\(Int(LeverResult.mean(r.customers[$0])))" }
        return "DM|\(r.trade)|\(r.lever.rawValue)|\(r.verdict.rawValue)|\(r.labels[r.best])|\(r.winsEverySeed.map { r.labels[$0] } ?? "-")|\(Int(r.revenue))|\(cells.joined(separator: " "))|\(r.profit.map { $0.map { String(Int($0 / 1000)) }.joined(separator: ",") }.joined(separator: " "))"
    }
}
