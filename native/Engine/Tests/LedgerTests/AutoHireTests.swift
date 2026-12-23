import Employees
import XCTest
import GameCore
import Countries
import Finance
import Businesses
import Simulation

final class AutoHireTests: XCTestCase {
    private let weak = AutoHire.Hirer(reading: 0.05, push: 0.05, breadth: 0.1)
    private let strong = AutoHire.Hirer(reading: 0.95, push: 0.95, breadth: 0.95)

    private func shop(_ seed: Int, trade: String = "cafe") throws -> (GameEngine, Int) {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: seed)
        e.update { s, _, _ in Ledger.move(&s, 80_000_000, why: "Test funds") }
        guard case .success(let id) = e.startCompany(tradeID: trade, cityID: e.state.player.cityID) else { throw SetupFailure("start") }
        return (e, id)
    }

    func testABetterHirerPaysLessPerSkillAndGetsMoreTalent() throws {
        var costWeak = 0.0, costStrong = 0.0, skillWeak = 0.0, skillStrong = 0.0, hiredWeak = 0, hiredStrong = 0
        for seed in 1...80 {
            let (base, id) = try shop(seed)
            var pool: [Person] = []
            var b = base
            b.update { s, d, _ in pool = Hiring.search(role: "barista", company: s.company(id)!, mode: .network, state: &s, data: d) }
            for (hirer, isStrong) in [(weak, false), (strong, true)] {
                var e = b
                var got: Person?
                var wage = 0.0, market = 0.0
                e.update { s, d, _ in
                    market = Wages.market(role: "barista", company: s.company(id), state: s, data: d)
                    got = AutoHire.hireWorker(role: "barista", companyID: id, candidates: pool, hirer: hirer, state: &s, data: d)
                    wage = s.staff(ofBusiness: id).first { $0.id == got?.id }?.monthlyWage ?? 0
                }
                guard let p = got else { continue }
                let skill = e.state.people[p.id]!.skill
                XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
                if isStrong { costStrong += wage / market / (0.5 + skill / 100); skillStrong += skill; hiredStrong += 1 }
                else { costWeak += wage / market / (0.5 + skill / 100); skillWeak += skill; hiredWeak += 1 }
            }
        }
        XCTAssertGreaterThan(hiredWeak, 60); XCTAssertGreaterThan(hiredStrong, 60)
        let cw = costWeak / Double(hiredWeak), cs = costStrong / Double(hiredStrong)
        print("NEGO autohire cost per skill weak \(cw) strong \(cs); skill weak \(skillWeak / Double(hiredWeak)) strong \(skillStrong / Double(hiredStrong)); hired \(hiredWeak)/\(hiredStrong)")
        XCTAssertLessThan(cs, cw, "a better hirer pays less for each point of skill")
        XCTAssertGreaterThan(skillStrong / Double(hiredStrong), skillWeak / Double(hiredWeak), "and finds more talented people")
    }

    func testNeverPaysAboveTheWalkAwayValue() throws {
        for seed in 1...40 {
            let (base, id) = try shop(seed)
            var e = base
            e.update { s, d, _ in
                let pool = Hiring.search(role: "barista", company: s.company(id)!, mode: .ads, state: &s, data: d)
                guard let p = AutoHire.hireWorker(role: "barista", companyID: id, candidates: pool, hirer: self.strong, state: &s, data: d),
                      let m = s.staff(ofBusiness: id).first(where: { $0.id == p.id }) else { return }
                let market = Wages.market(role: "barista", company: s.company(id), state: s, data: d)
                let worth = market * 1.2 * (0.55 + max(p.skill, p.claimedSkill) / 110) * 1.25
                XCTAssertLessThanOrEqual(m.monthlyWage, max(worth, World(state: s, data: d).minimumWage(s.company(id)!)) + 100, "seed \(seed)")
            }
        }
    }

    func testManagersAreHiredByTheSameRule() throws {
        var better = 0.0, worse = 0.0, n = 0
        for seed in 1...40 {
            let (base, id) = try shop(seed)
            var found: [Person] = []
            var b = base
            b.update { s, d, _ in
                let co = s.company(id)!
                found = (0..<3).map { _ in ManagerModel.generateCandidate(company: co, type: d.catalog[co.type]!.managerType, state: &s, data: d) }
                found.append(ManagerModel.generateCandidate(company: co, type: "gen", state: &s, data: d))
            }
            var dw: AutoHire.Deal?, ds: AutoHire.Deal?
            var e1 = b, e2 = b
            e1.update { s, d, _ in dw = AutoHire.bestManagerDeal(candidates: found, companyID: id, hirer: self.weak, state: &s, data: d) }
            e2.update { s, d, _ in ds = AutoHire.bestManagerDeal(candidates: found, companyID: id, hirer: self.strong, state: &s, data: d) }
            guard let a = dw, let c = ds else { continue }
            worse += a.price / (0.5 + a.person.skill / 100); better += c.price / (0.5 + c.person.skill / 100); n += 1
            var e3 = b
            e3.update { s, d, _ in XCTAssertEqual(ManagerModel.hire(&s, personID: c.person.id, companyID: id, monthlyWage: c.price, data: d), .ok, "the agreed wage is accepted") }
        }
        XCTAssertGreaterThan(n, 30)
        print("NEGO manager deals: cost per skill weak \(worse / Double(n)) strong \(better / Double(n))")
        XCTAssertLessThan(better, worse)
    }

    func testEveryGapIsFilledOnceTheSearchHasRun() throws {
        var gaps = 0, filled = 0
        var unfilled: [String] = []
        for seed in 1...60 {
            var role = ""
            var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: seed)
            var id = 0
            e.update { s, data, ctx in
                Ledger.move(&s, 80_000_000, why: "Test funds")
                if case .success(let i) = CompanySetup.create(&s, tradeID: "grocery", cityID: s.player.cityID, data: data, context: ctx) { id = i }
                Payments.injectCash(&s, companyID: id, amount: 60_000_000)
                _ = CompanySetup.quickSetup(&s, companyID: id, data: data)
                let i = s.companyIndex(id)!
                s.companies[i].status = .open
                s.appointManager(personID: 0, ofBusiness: s.companies[i].id, monthlyWage: 0)
                ManagerModel.setAuthority(&s, companyID: id, authority: .fullTrust)
                if let m = s[staffAt: i].last {
                    role = m.role
                    s[staffAt: i].removeLast()
                    if var p = s.people[m.id] { p.employerID = 0; s.people[m.id] = p }
                }
            }
            let before = e.state.staff(ofBusiness: id).count
            let inRole = e.state.staff(ofBusiness: id).filter { $0.role == role }.count
            e.update { s, d, _ in for _ in 0..<6 { s.week += 1; StaffingPlan.weekly(&s, data: d) } }
            gaps += 1
            let after = e.state.staff(ofBusiness: id)
            if after.filter({ $0.role == role }).count > inRole, (before + 1...before + 2).contains(after.count) { filled += 1 } else { unfilled.append("seed \(seed): \(before) -> \(after.count)") }
            XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
        }
        XCTAssertEqual(filled, gaps, "every gap is filled; not: \(unfilled)")
    }

    private func wholeGame(trade: String, seed: Int) throws -> (hires: Int, line: String) {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: seed)
        var id = 0
        e.update { s, data, ctx in
            Ledger.move(&s, 80_000_000, why: "Test funds")
            if case .success(let i) = CompanySetup.create(&s, tradeID: trade, cityID: s.player.cityID, data: data, context: ctx) { id = i }
            let est = CompanySetup.estimate(tradeID: trade, cityID: s.player.cityID, size: 1, state: s, data: data)
            Payments.injectCash(&s, companyID: id, amount: (est?.total ?? 1_000_000) * 3)
            _ = CompanySetup.quickSetup(&s, companyID: id, data: data, faithfulHiring: false)
            if let i = s.companyIndex(id) { s.appointManager(personID: 0, ofBusiness: s.companies[i].id, monthlyWage: 0); s.companies[i].set("chose", 1); ManagerModel.setAuthority(&s, companyID: id, authority: .withinBudget) }
        }
        var seen = Set(e.state.staff(ofBusiness: id).map { $0.id })
        let startStaff: Int = seen.count
        var own: Int = 0
        for _ in 0..<(104 * 7) {
            e.nextDay()
            for m in e.state.staff(ofBusiness: id) where !seen.contains(m.id) { seen.insert(m.id); own += 1 }
        }
        return (own, "\(trade) \(seed): \(startStaff) staff, \(own) hires, \(e.state.staff(ofBusiness: id).count) at the end, \(e.state.company(id)?.status.rawValue ?? "-")")
    }

    func testHiringVolumesInAWholeGame() throws {
        let samples = 2
        let jobs = ["restaurant", "grocery"].flatMap { trade in (1...(5 * samples)).map { (trade: trade, seed: $0) } }
        var finished = [Result<(hires: Int, line: String), Error>?](repeating: nil, count: jobs.count)
        let lock = NSLock()
        DispatchQueue.concurrentPerform(iterations: jobs.count) { n in
            let result = Result { try wholeGame(trade: jobs[n].trade, seed: jobs[n].seed) }
            lock.lock(); finished[n] = result; lock.unlock()
        }
        let played = try finished.map { try XCTUnwrap($0).get() }
        let hires = played.reduce(0) { $0 + $1.hires }
        let games = played.map(\.line)
        print("NEGO volumes: \(hires) hires after setup")
        XCTAssertEqual(Double(hires) / Double(samples), 60, accuracy: 60 * 0.4, games.joined(separator: " | "))
    }
}
