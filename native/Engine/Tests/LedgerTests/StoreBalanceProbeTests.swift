import XCTest
import GameCore
import Countries
import Finance
@testable import Businesses
import Simulation

final class StoreBalanceProbeTests: XCTestCase {
    private func settled(_ trade: String, seed: Int) throws -> (GameEngine, Int, Double) {
        var e = try ScenarioTests.engine(seed: seed)
        let id = ScenarioTests.start(&e, trade)
        e.update { s, _, _ in PlayerLevel.award(&s, PlayerLevel.threshold(LevelGates.level(.chain))) }
        let bd = try XCTUnwrap(e.data.catalog[trade])
        let size = e.state.company(id)?.size ?? 1
        for spec in bd.standardStaff {
            let have = e.state.staff(ofBusiness: id).filter { $0.role == spec.role }.count
            for _ in have..<max(have, Int(max(1, (spec.count * size).rounded()))) { ScenarioTests.hire(&e, id, role: spec.role) }
        }
        var economy = 1.0
        weeks(&e, 8, economy: economy, staff: [:])
        let full = try XCTUnwrap(e.state.company(id)).lastWeek.capacity
        let team = roles(e, id)
        let k = World(state: e.state, data: e.data).balance.economySensitivity[bd.family] ?? 0.8
        for _ in 0..<12 {
            let ratio = try busy(&e, id, economy: economy, staff: team, full: full, weeks: 8)
            if abs(ratio - 0.8) < 0.04 { break }
            let factor = max(0.02, 1 + (economy - 1) * k) * pow(0.8 / max(0.05, ratio), 0.7)
            economy = 1 + (factor - 1) / k
        }
        var year = e
        print("BASE settled \(trade) seed=\(seed) full=\(Int(full)) economy=\(economy) loadOverAYear=\(try busy(&year, id, economy: economy, staff: team, full: full, weeks: 52))")
        return (e, id, economy)
    }

    private func busy(_ e: inout GameEngine, _ id: Int, economy: Double, staff: [String: Int], full: Double, weeks n: Int) throws -> Double {
        var demand = 0.0, capacity = 0.0
        for _ in 0..<n {
            weeks(&e, 1, economy: economy, staff: staff, company: id)
            let week = try XCTUnwrap(e.state.company(id)).lastWeek
            demand += week.demand
            capacity += max(week.capacity, full * 0.65)
        }
        return capacity > 0 ? demand / capacity : 9
    }

    private func load(_ e: GameEngine, _ id: Int) -> Double {
        guard let week = e.state.company(id)?.lastWeek, week.capacity > 0 else { return 0 }
        return week.demand / week.capacity
    }

    private func roles(_ e: GameEngine, _ id: Int) -> [String: Int] {
        e.state.staff(ofBusiness: id).reduce(into: [:]) { $0[$1.role, default: 0] += 1 }
    }

    private func weeks(_ e: inout GameEngine, _ n: Int, economy: Double, staff: [String: Int], company: Int = 0) {
        for _ in 0..<n {
            let have = staff.isEmpty ? [:] : roles(e, company)
            for (role, want) in staff.sorted(by: { $0.key < $1.key }) where have[role, default: 0] < want {
                for _ in have[role, default: 0]..<want { ScenarioTests.hire(&e, company, role: role) }
            }
            e.update { s, _, _ in
                s.economy.demand = economy
                for i in s.companies.indices {
                    s.companies[i].awareness = 60
                    s.companies[i].reputation = 70
                    if s.companies[i].openedWeek != nil { s.companies[i].openedWeek = s.week - 200 }
                    OwnerAttention.stamp(&s, companyID: s.companies[i].id)
                }
            }
            ScenarioTests.play(&e, days: 7)
        }
    }

    private static let span = 156

    private func path(_ start: GameEngine, _ id: Int, economy: Double, site: StorePlans.Site?) -> [Double]? {
        var e = start
        if let site, e.openStore(companyID: id, site: site, choices: StorePlans.Choices()) != .ok { return nil }
        let team = roles(e, id)
        var cash: [Double] = []
        for _ in 0..<Self.span {
            weeks(&e, 1, economy: economy, staff: team, company: id)
            cash.append(e.state.cash)
        }
        return cash
    }

    private func median(_ xs: [Double]) -> Double {
        let s = xs.sorted()
        return s.isEmpty ? .nan : (s[(s.count - 1) / 2] + s[s.count / 2]) / 2
    }

    private func ranked(_ e: GameEngine, _ id: Int) -> [StorePlans.Site] {
        guard let co = e.state.company(id), let bd = e.data.catalog[co.type] else { return [] }
        let w = World(state: e.state, data: e.data)
        return e.storeSites(companyID: id).compactMap { site -> (StorePlans.Site, Double)? in
            guard let prep = e.storePreparation(companyID: id, site: site, pace: .standard) else { return nil }
            let sales = min(site.customersPerDay * 7, Stores.unit(co, bd, w, squareMetres: site.listing.squareMetres))
            return (site, sales * 52 * prep.marginPerSale - 12 * (site.terms.monthlyRent + prep.monthlyWages + prep.monthlyOverhead))
        }.sorted { ($0.1, $0.0.id) < ($1.1, $1.0.id) }.map(\.0)
    }

    func testSecondStorePaysBack() throws {
        let env = ProcessInfo.processInfo.environment
        guard let trade = env["STORE_TRADE"] else { throw XCTSkip("set STORE_TRADE") }
        let seeds = Int(env["STORE_SEEDS"] ?? "") ?? 12
        var months: [String: [Double]] = [:], gain12: [String: [Double]] = [:], gain36: [String: [Double]] = [:]
        for seed in 1...seeds {
            let (e, id, economy) = try settled(trade, seed: seed)
            let sites = ranked(e, id)
            guard let base = path(e, id, economy: economy, site: nil), !sites.isEmpty else { continue }
            let co = try XCTUnwrap(e.state.company(id))
            let week = co.lastWeek
            print("BASE \(trade) seed=\(seed) load=\(load(e, id)) economy=\(economy) units=\(Int(week.units)) cap=\(Int(week.capacity)) revenue=\(Int(week.revenue)) cogs=\(Int(week.cogs)) wages=\(Int(co.lastWages)) premises=\(e.state.premises(of: co).squareMetres) size=\(co.size) staff=\(roles(e, id)) weeklyCash=\(Int((base[51] - e.state.cash) / 52))")
            for (name, site) in [("good", sites[sites.count - 1]), ("average", sites[sites.count / 2]), ("bad", sites[0])] {
                guard let run = path(e, id, economy: economy, site: site), let prep = e.storePreparation(companyID: id, site: site, pace: .standard) else { print("REFUSED \(trade) \(name)"); continue }
                let diff = zip(run, base).map { $0 - $1 }
                let back = diff.firstIndex { $0 >= 0 }.map { Double($0 + 1) / (52.0 / 12) } ?? 99
                months[name, default: []].append(back)
                gain12[name, default: []].append(diff[51])
                gain36[name, default: []].append(diff[Self.span - 1])
                print("RUN \(trade) seed=\(seed) \(name) city=\(site.cityID) people=\(prep.people) rm2=\(Int(site.terms.rentPerM2Year)) reach=\(Int(site.customersPerDay)) m2=\(Int(site.listing.squareMetres)) upfront=\(Int(prep.deposit + prep.fitOutCost + prep.machineCost)) rent=\(Int(site.terms.monthlyRent)) wages=\(Int(prep.monthlyWages)) back=\(back) m12=\(Int(diff[51])) m36=\(Int(diff[Self.span - 1]))")
            }
        }
        for name in ["good", "average", "bad"] {
            print("MEDIAN \(trade) \(name) n=\(months[name]?.count ?? 0) back=\(median(months[name] ?? [])) m12=\(median(gain12[name] ?? [])) m36=\(median(gain36[name] ?? []))")
        }
    }
}
