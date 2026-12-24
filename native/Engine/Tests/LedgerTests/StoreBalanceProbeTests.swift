import XCTest
import GameCore
import Countries
import Finance
import Businesses
import Simulation

final class StoreBalanceProbeTests: XCTestCase {
    private struct Site { var city: String; var listing: CompanySetup.Listing; var pull: Double }

    private func sites(_ e: GameEngine, _ id: Int) -> [Site] {
        e.homeCountry.cities.flatMap { city in
            e.locationListings(companyID: id, cityID: city.id).map { Site(city: city.id, listing: $0, pull: city.demand * $0.location) }
        }.sorted { ($0.pull, $0.listing.index) < ($1.pull, $1.listing.index) }
    }

    private func settled(_ trade: String) throws -> (GameEngine, Int) {
        var e = try ScenarioTests.engine()
        let id = ScenarioTests.start(&e, trade)
        e.update { s, _, _ in PlayerLevel.award(&s, PlayerLevel.threshold(LevelGates.level(.chain))) }
        if let bd = e.data.catalog[trade] {
            for spec in bd.standardStaff { for _ in e.state.staff(ofBusiness: id).filter({ $0.role == spec.role }).count..<Int(max(1, spec.count.rounded())) { ScenarioTests.hire(&e, id, role: spec.role) } }
        }
        if trade == "gym" { _ = e.setAllPrices(companyID: id, multiplier: 1.5) }
        weeks(&e, 12)
        return (e, id)
    }

    private func weeks(_ e: inout GameEngine, _ n: Int) {
        for _ in 0..<n {
            e.update { s, _, _ in for i in s.companies.indices { s.companies[i].awareness = 60; s.companies[i].reputation = 70; if s.companies[i].openedWeek != nil { s.companies[i].openedWeek = s.week - 200 }; OwnerAttention.stamp(&s, companyID: s.companies[i].id) } }
            ScenarioTests.play(&e, days: 7)
        }
    }

    private func staffAndEquip(_ e: inout GameEngine, _ id: Int, squareMetres: Double) {
        guard let co = e.state.company(id), let bd = e.data.catalog[co.type] else { return }
        let size = min(3, max(0.3, squareMetres / bd.premisesM2))
        for (i, spec) in bd.standardStaff.enumerated() {
            let n = Int(((spec.count + (i == 0 ? bd.ownerFTE : 0)) * size).rounded())
            for _ in 0..<max(i == 0 ? 1 : 0, n) { ScenarioTests.hire(&e, id, role: spec.role) }
        }
        for item in bd.equipment where item.vehicleModels == nil && (item.isRequired || item.limitsCapacity) {
            let n = item.standardCount > 0 ? Int(max(1, (item.standardCount * size).rounded())) : 1
            _ = e.buyEquipmentItem(companyID: id, equipmentID: item.id, quantity: n)
        }
    }

    private func path(_ start: GameEngine, _ id: Int, site: Site?, team: Bool) -> (cash: [Double], revenue: Double, outlay: Double) {
        var e = start
        let before = e.state.cash
        var outlay = 0.0
        if let site {
            guard e.openLocation(companyID: id, cityID: site.city, listing: site.listing) == .ok else { return ([], 0, 0) }
            if team { staffAndEquip(&e, id, squareMetres: site.listing.squareMetres) }
            outlay = before - e.state.cash
        }
        var cash: [Double] = []
        var revenue = 0.0
        for _ in 0..<78 {
            weeks(&e, 1)
            cash.append(e.state.cash)
            revenue += e.state.company(id)?.lastWeek.revenue ?? 0
        }
        return (cash, revenue / 78, outlay)
    }

    func testSecondStorePaysBack() throws {
        for trade in ["cafe", "boutique", "gym"] {
            let (e, id) = try settled(trade)
            let all = sites(e, id)
            guard let bad = all.first, let good = all.last, let bd = e.data.catalog[trade] else { print("STORE \(trade) no sites"); continue }
            let base = path(e, id, site: nil, team: false)
            print("STORE \(trade) alone weeklyCash=\(Int((base.cash[51] - e.state.cash) / 52)) staff=\(e.state.staff(ofBusiness: id).count) demand=\(Int(e.state.company(id)?.lastWeek.demand ?? 0)) capacity=\(Int(e.state.company(id)?.lastWeek.capacity ?? 0)) weeklyRevenue=\(Int(base.revenue)) m2Standard=\(Int(bd.premisesM2))")
            for (name, site) in [("good", good), ("bad", bad)] {
                for team in [false, true] {
                    let run = path(e, id, site: site, team: team)
                    guard run.cash.count == base.cash.count else { print("STORE \(trade) \(name) team=\(team) refused"); continue }
                    let diff = zip(run.cash, base.cash).map { $0 - $1 }
                    let payback = diff.firstIndex { $0 >= 0 }.map { String($0 + 1) } ?? "never"
                    print("STORE \(trade) \(name) team=\(team) city=\(site.city) m2=\(Int(site.listing.squareMetres)) foot=\(site.listing.location) rent=\(site.listing.rentFactor) outlay=\(Int(run.outlay)) month3=\(Int(diff[12])) month12=\(Int(diff[51])) month18=\(Int(diff[77])) lastWeekGain=\(Int(diff[77] - diff[76])) paybackWeek=\(payback) weeklyRevenue=\(Int(run.revenue))")
                }
            }
        }
    }
}
