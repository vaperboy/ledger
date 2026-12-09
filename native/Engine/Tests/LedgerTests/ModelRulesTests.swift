import XCTest
import GameCore
import Countries
import Finance
@testable import Businesses
@testable import Simulation

final class ModelRulesTests: XCTestCase {
    private func cafe(seed: Int = 11) throws -> (GameEngine, Int) {
        var e = try GameEngine.newGame(countryCode: "UK", playerName: "Tester", seed: seed)
        e.update { s, _, _ in Ledger.move(&s, 80_000_000, why: "Test funds") }
        guard case .success(let id) = e.startCompany(tradeID: "cafe", cityID: e.state.player.cityID) else { XCTFail("start"); throw CocoaError(.fileReadUnknown) }
        return (e, id)
    }

    func testPerksCarryEmployerOnCost() throws {
        var (e, id) = try cafe()
        var pid = 0
        e.update { s, d, _ in pid = Hiring.generateCandidate(role: "barista", company: s.company(id), tier: "mid", state: &s, data: d).id }
        XCTAssertEqual(e.hire(personID: pid, companyID: id, monthlyWage: 300_000, terms: Hiring.Terms()), .ok)
        e.update { s, d, _ in
            let i = s.companyIndex(id)!
            s.companies[i].status = .open
            let perk = StaffPerks.all.first { $0.id != "car" && $0.monthlyCost > 0 && !$0.groups.isEmpty }!
            _ = StaffPerks.toggle(&s, companyID: id, perk: perk.id)
            let w = World(state: s, data: d), co = s.companies[i], k = w.country(co)
            let monthly = StaffPerks.onPerks(co).filter { $0.id != "car" }.reduce(0) { $0 + StaffPerks.monthlyCost(co, $1, currency: w.currency(co), state: w.state) }
            let cash = s.cash
            StaffPerks.weekly(&s, data: d)
            let paid = cash - s.cash
            XCTAssertGreaterThan(monthly, 0)
            XCTAssertEqual(paid, (monthly * 12 / 52 * (1 + k.employerOnCost(monthlyWage: k.medianMonthlyWage))).rounded(), accuracy: 1)
        }
    }

    func testInflationIndexGrowsByTheWeeksRate() throws {
        var e = try GameEngine.newGame(countryCode: "UK", playerName: "T", seed: 3)
        XCTAssertEqual(e.state.economy.inflationIndex, 1, "the reference economy starts at 1")
        e.update { s, d, _ in
            for _ in 0..<5 {
                let before = s.economy.inflationIndex
                WorldWeek.economy(&s, data: d)
                XCTAssertEqual(s.economy.inflationIndex, before * pow(1 + s.economy.inflation, 1.0 / 52), accuracy: 1e-12)
            }
            XCTAssertEqual(World(state: s, data: d).inflationIndex, s.economy.inflationIndex)
        }
    }

    func testSalmonSmoltIsStockUntilHarvest() throws {
        var e = try SpecialTradesTests.engine("NO", seed: 5)
        let id = SpecialTradesTests.start(&e, "salmon", extra: 200_000_000)
        for _ in 0..<(7 * 80) where (e.state.company(id)?.value("fm")["coh"].array.isEmpty ?? true) { e.nextDay() }
        for _ in 0..<7 { e.nextDay() }
        let co = e.state.company(id)!
        let cohorts = co.value("fm")["coh"].array
        XCTAssertFalse(cohorts.isEmpty)
        let carried = cohorts.reduce(0) { $0 + $1["cost"].double }
        XCTAssertGreaterThan(carried, 0)
        XCTAssertEqual(co.inventory, carried, accuracy: 5, "the cohorts' cost is the company's stock")
        XCTAssertEqual(co.activity.year["cogs"] ?? 0, 0, accuracy: 1, "nothing is expensed before the harvest")
        XCTAssertGreaterThan(co.inventory, 0)
    }

    func testClubSaleWritesOffTheSoldPlayersBookValueOnce() throws {
        var e = try SpecialTradesTests.engine("NO", seed: 11)
        guard case .ok(let id) = e.foundClub(countryCode: "NO", allowRetired: true) else { return XCTFail("club") }
        e.update { s, _, _ in
            let i = s.companyIndex(id)!
            var fm = s.companies[i].value("fm")
            fm["sq"] = 10; fm["book"] = 300; fm["amort"] = .array([.object(["a": 10, "left": 30])])
            s.companies[i].set("fm", fm)
            s.addMessage(kind: "ask", from: "Club", title: "Bid", body: "", companyID: id, tone: "n", status: "open", options: [.option("Sell"), .option("Keep")],
                         action: "club24", data: .object(["who": "A", "to": "B", "fee": 500, "pts": 5, "xw": 0.01]), expiresWeek: s.week + 2)
            s.companies[i].activity.week = [:]
            FootballModel.answerBid(&s, message: s.inbox.last!, option: 0)
            let fm2 = s.companies[i].value("fm")
            XCTAssertEqual(fm2["book"].double, 150, accuracy: 1e-9)
            XCTAssertEqual(fm2["amort"][0]["a"].double, 5, accuracy: 1e-9)
            XCTAssertEqual(s.companies[i].activity.week["rev"] ?? 0, 350, accuracy: 1e-9, "fee less the written-off book value, booked once")
        }
    }

    func testRetentionIsHeldAsAReceivableUntilCompletionPlusDefectPeriod() throws {
        var (e, id) = try cafe()
        e.update { s, d, _ in
            let i = s.companyIndex(id)!
            let bd = d.catalog["construction"]!
            XCTAssertEqual(bd.trait("retention"), 0.05)
            XCTAssertEqual(d.catalog["plumber"]!.trait("retention") ?? 0, 0)
            let share = 1 - bd.businessShare
            s.bills.setReceivables([], of: id)
            var ctx = CompanyWeek.WeekContext(units: 1, rev: 1000, cogs: 0, D: 1, cap: 1, util: 0.5, price: 1000, paidDuringWeek: 950 * share)
            ctx.retentionHeld = [77: 50]
            let cash = s.cash
            CompanyWeek.book(&s, i, bd, ctx, data: d)
            XCTAssertEqual(s.cash - cash, 0, accuracy: 2, "the held-back share is not received")
            let held = s.bills.receivables(of: id).first { $0.flag("held") }
            XCTAssertNotNil(held)
            XCTAssertEqual(held?.amount ?? 0, 50, accuracy: 1.5)
            var done = CompanyWeek.WeekContext(units: 0, rev: 0, cogs: 0, D: 1, cap: 1, util: 0.5, price: 1, paidDuringWeek: 0)
            done.retentionReleased = [77]
            CompanyWeek.book(&s, i, bd, done, data: d)
            let r = s.bills.receivables(of: id).first { $0.int("pj") == 77 }!
            XCTAssertFalse(r.flag("held"))
            XCTAssertEqual(r.dueWeek, s.week + 26)
        }
    }

    func testLeasesRunWhileClosedAndEndWithTheCompany() throws {
        var (e, id) = try cafe()
        e.update { s, d, ctx in
            let i = s.companyIndex(id)!
            let bd = d.catalog["cafe"]!
            s.setEquipmentLeaseMonthly(.object(["oven": .number(433)]), for: s.companies[i].id)
            s.setLeasedEquipment(.object(["oven": .number(1)]), for: s.companies[i].id)
            s.setVehicles([.object(["mode": "lease", "lease": 520]), .object(["mode": "own"])], for: s.companies[i].id)
            var shut = s
            shut.companies[i].status = .closed
            shut.companies[i].set("closeW", .number(4)); shut.companies[i].set("closeTot", .number(4))
            var shutNoLease = shut
            shutNoLease.setEquipmentLeaseMonthly(.object([:]), for: shutNoLease.companies[i].id); shutNoLease.setVehicles([], for: shutNoLease.companies[i].id)
            CompanyWeek.closedWeek(&shut, i, bd, d)
            CompanyWeek.closedWeek(&shutNoLease, i, bd, d)
            let instalments = 433 / 4.33 + 520.0 * 12 / 52
            XCTAssertGreaterThan(shutNoLease.cash - shut.cash, instalments * 0.99, "equipment and vehicle instalments are still charged")
            Failure.bankrupt(&s, companyIndex: i, reason: "cash", data: d, context: ctx)
            XCTAssertTrue(s.equipmentLeaseMonthly(of: s.companies[i].id).object.isEmpty)
            XCTAssertTrue(s.leasedEquipment(of: s.companies[i].id).object.isEmpty)
            XCTAssertTrue(s.holdings.used(by: s.companies[i].id).isEmpty, "the creditors take the owned vehicle; nothing stays held by the failed business")
        }
    }

    func testRetentionIsWithheldAndReleasedOnARealJob() throws {
        var (_, e, id) = try ProjectTradeTests.play("construction", seed: 7, years: 1)
        var rate = 0.0
        e.update { _, d, _ in rate = d.catalog["construction"]?.trait("retention") ?? 0 }
        XCTAssertGreaterThan(rate, 0)
        var held: [Int: Double] = [:]
        var released: [Int: Int] = [:]
        var paidOut: Set<Int> = []
        for r in e.state.bills.receivables(of: id) where r.int("pj") > 0 && !r.flag("held") { released[r.int("pj")] = r.dueWeek }
        for _ in 0..<(26 * 7 * 3) {
            e.nextDay()
            for m in e.openDecisions { e.answer(messageID: m.id, option: 0) }
            guard let co = e.state.company(id) else { break }
            for r in e.state.bills.receivables(of: id) where r.int("pj") > 0 {
                let job = r.int("pj")
                if r.flag("held") { held[job] = r.amount }
                else if released[job] == nil {
                    released[job] = r.dueWeek
                    XCTAssertGreaterThan(r.dueWeek, e.state.week, "due after the defect period, not at once")
                    XCTAssertLessThanOrEqual(r.dueWeek, e.state.week + CompanyWeek.defectWeeks)
                }
            }
            for job in released.keys where held[job] != nil && !paidOut.contains(job) && !e.state.bills.receivables(of: id).contains(where: { $0.int("pj") == job }) { paidOut.insert(job) }
            if !paidOut.isEmpty { break }
        }
        XCTAssertFalse(held.isEmpty, "retention was withheld on a real job")
        XCTAssertTrue(held.values.allSatisfy { $0 > 0 })
        XCTAssertFalse(released.isEmpty, "a completed job releases its retention")
        XCTAssertFalse(paidOut.isEmpty, "and the money arrives after the defect period")
    }
}
