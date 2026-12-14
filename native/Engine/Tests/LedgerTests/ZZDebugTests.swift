import XCTest
import GameCore
import Finance
@testable import Businesses
@testable import Simulation

final class ZZDebugTests: XCTestCase {
    func testDebug() throws {
        var e = try GameEngine.newTestGame(countryCode: "NO", playerName: "T", seed: 1, story: .fresh, tradeID: "cafe", companyName: "Test Cafe", tutorial: true)
        e.update { s, d, _ in
            let id = s.companies[0].id
            guard let bd = d.catalog[s.companies[0].type] else { return }
            var c = ManagerModel.generateCandidate(company: s.company(id), type: bd.managerType, state: &s, data: d)
            c.set("stats", .object(["ops": .number(15), "people": .number(15), "sales": .number(15), "fin": .number(15), "risk": .number(15)]))
            s.people[c.id] = c
            print("DBG hire", ManagerModel.hire(&s, personID: c.id, companyID: id, monthlyWage: c.askingMonthlyWage * 1.5, data: d))
            OwnerAttention.stamp(&s, companyID: id)
            Ledger.move(&s, c.askingMonthlyWage * 60, why: "x")
        }
        for w in 0..<24 { for _ in 0..<7 { e.nextDay() }
            let co = e.state.companies[0]; let bd = e.data.catalog[co.type]!
            let world = World(state: e.state, data: e.data)
            if w == 18 || w == 19 || w == 20 { let r = DemandModel.compute(co, bd, world); print("DBG parts", w, r.parts.map { "\($0.name)=\(String(format: "%.3f", $0.value))" }.joined(separator: " ")) }
            print("DBG w\(w) status \(co.status) cust \(DemandModel.compute(co, bd, world).customers) idle \(OwnerAttention.idleWeeks(co, week: e.state.week)) q \(ManagerModel.quality(co, bd, people: e.state.people)) rate \(OwnerAttention.weeklyLossRate(co, bd, people: e.state.people)) factor \(OwnerAttention.factor(co, bd, world)) mgr \(String(describing: co.managerID)) last \(co.value("lastAct"))")
        }
    }
}
