import XCTest
import GameCore
import Countries
import Finance
@testable import Businesses
@testable import Simulation

final class ManagerAuthorityTests: XCTestCase {
    private func gym(_ authority: Authority) throws -> (GameEngine, Int) {
        try ManagerOpeningTests.openedWithManager("gym", authority: authority)
    }

    private func cafe(_ authority: Authority, seed: Int = 5) throws -> (GameEngine, Int) {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: seed)
        e.update { s, _, _ in Ledger.move(&s, 90_000_000, why: "Test funds") }
        guard case .success(let id) = e.startCompany(tradeID: "cafe", cityID: e.state.player.cityID) else { throw SetupFailure("no company") }
        let cands = try XCTUnwrap(e.searchManagers(companyID: id))
        XCTAssertEqual(e.hireManager(personID: cands[0].id, companyID: id, monthlyWage: cands[0].askingMonthlyWage * 1.2), .ok)
        e.hireOpeningTeam(companyID: id)
        var days = 0
        while e.state.company(id)?.status != .open, days < 300 { _ = e.nextDay(); days += 1 }
        e.setManagerAuthority(companyID: id, authority: authority)
        return (e, id)
    }

    private func company(_ e: GameEngine, _ id: Int) throws -> Company { try XCTUnwrap(e.state.company(id)) }

    private func openAsks(_ e: GameEngine, _ id: Int, kind: String) -> [Message] {
        e.state.messages.filter { $0.companyID == id && $0.status == "open" && $0.actionID == "prop" && $0.value("data")["t"].string == kind }
    }

    func testTheThreeLevelsKeepTheStoredValuesOfTheOldBudgetStyles() throws {
        XCTAssertEqual(Authority.allCases.map(\.rawValue), [0, 1, 2])
        XCTAssertEqual(Authority.allCases.map(\.title), ["Asks first", "Within budget", "Full trust"])
        XCTAssertEqual(Authority.of(.object(["bud": 0])), .asksFirst)
        XCTAssertEqual(Authority.of(.object(["bud": 1])), .withinBudget)
        XCTAssertEqual(Authority.of(.object(["bud": 2])), .fullTrust)
        XCTAssertEqual(Authority.of(.object(["lvl": 1, "buy": 25000])), .withinBudget)
        XCTAssertEqual(Authority.of(.object(["lvl": 1, "buy": 0])), .asksFirst)
        XCTAssertEqual(Authority.of(.object(["lvl": 2, "buy": 1])), .fullTrust)
        XCTAssertEqual(Authority.of(.object([:])), .asksFirst)
        XCTAssertEqual(Authority.of(.object(["bud": 2, "lvl": 0])), .fullTrust, "a stored level wins over the old fields")
    }

    func testMigrationRewritesTheOldRecordAndIsRepeatable() throws {
        var (e, id) = try cafe(.withinBudget)
        e.update { s, _, _ in
            let i = s.companyIndex(id)!
            s.companies[i].set("auth", .object(["lvl": 2, "buy": 1000, "hire": 5, "ad": 2, "set22": true, "wb": 900]))
            s.companies[i].set("mgrLog", .array([.object(["w": 1, "t": "old line"])]))
            Authority.migrate(&s)
        }
        let a = try company(e, id).value("auth")
        XCTAssertEqual(a, .object(["bud": 2, "chosen": true, "wb": 900]), "only the level, the choice and the weekly budget are kept")
        XCTAssertTrue(try company(e, id).value("mgrLog").isNull)
        e.update { s, _, _ in Authority.migrate(&s) }
        XCTAssertEqual(try company(e, id).value("auth"), a)
    }

    func testTheTableOfPowersFollowsTheApprovedRules() throws {
        func texts(_ p: ManagerPower) -> [String] { Authority.allCases.map { p.rule($0).text } }
        XCTAssertEqual(texts(.hire), ["Asks you", "Within budget", "Yes"])
        XCTAssertEqual(texts(.equipment), ["Asks you", "Within budget", "Yes"])
        XCTAssertEqual(texts(.prices), ["Asks you", "Up to 10%", "Yes"])
        XCTAssertEqual(texts(.suppliers), ["Asks you", "Asks you", "Yes"])
        XCTAssertEqual(texts(.dismiss), ["Asks you", "Asks you", "Asks you"])
        XCTAssertEqual(ManagerPower.allCases.map(\.title), ["Hire to fill gaps", "Buy equipment", "Change prices", "Sign suppliers", "Let staff go"])
    }

    func testTheWeeklyBudgetStartsAtOneWeekOfCostsAndTheOwnerCanChangeIt() throws {
        var (e, id) = try cafe(.withinBudget)
        let co = try company(e, id)
        let cur = e.currency(for: co)
        let week = ManagerModel.weekCost(e.state, co, data: e.data)
        XCTAssertEqual(ManagerModel.weeklyBudget(of: co, e.state, data: e.data), cur.roundedStep(max(week, cur.scaledPrice(500)), about: 100), "one week of the business's costs, never below a base amount")
        e.setWeeklyBudget(companyID: id, amount: 1234)
        XCTAssertEqual(ManagerModel.weeklyBudget(of: try company(e, id), e.state, data: e.data), 1234)
        e.setManagerAuthority(companyID: id, authority: .fullTrust)
        XCTAssertEqual(ManagerModel.weeklyBudget(of: try company(e, id), e.state, data: e.data), 1234, "changing authority keeps the budget")
        e.setWeeklyBudget(companyID: id, amount: -5)
        XCTAssertEqual(ManagerModel.weeklyBudget(of: try company(e, id), e.state, data: e.data), 0)
    }

    func testWhatTheManagerSpendsIsCountedPerWeekAndLeavesLess() throws {
        var (e, id) = try cafe(.withinBudget)
        e.setWeeklyBudget(companyID: id, amount: 1000)
        let ci = try XCTUnwrap(e.state.companyIndex(id))
        e.update { s, _, _ in ManagerModel.recordAction(&s, companyIndex: ci, kind: "hire", title: "Hired", amount: 400, reason: "test") }
        e.update { s, _, _ in ManagerModel.recordAction(&s, companyIndex: ci, kind: "price", title: "Raised", amount: 0, reason: "test") }
        var co = try company(e, id)
        XCTAssertEqual(ManagerModel.spentThisWeek(co, week: e.state.week), 400)
        XCTAssertEqual(ManagerModel.budgetLeft(of: co, e.state, data: e.data), 600)
        XCTAssertEqual(ManagerModel.spentThisWeek(co, week: e.state.week + 1), 0, "a new week starts empty")
        e.update { s, _, _ in ManagerModel.recordAction(&s, companyIndex: ci, kind: "equipment", title: "Bought", amount: 900, reason: "test") }
        co = try company(e, id)
        XCTAssertEqual(ManagerModel.budgetLeft(of: co, e.state, data: e.data), 0)
    }

    func testTheGateAsksFirstOrActsWithinTheBudgetOrOnItsOwn() throws {
        var (e, id) = try cafe(.asksFirst)
        e.setWeeklyBudget(companyID: id, amount: 1000)
        func gate(_ power: ManagerPower, _ amount: Double = 0, change: Double = 0) throws -> SpendGate {
            ManagerModel.gate(e.state, try company(e, id), power: power, amount: amount, priceChange: change, data: e.data)
        }
        XCTAssertEqual(try gate(.hire, 1), .ask)
        XCTAssertEqual(try gate(.equipment, 1), .ask)
        XCTAssertEqual(try gate(.prices, change: 0.01), .ask)
        e.setManagerAuthority(companyID: id, authority: .withinBudget)
        XCTAssertEqual(try gate(.hire, 1000), .go)
        XCTAssertEqual(try gate(.hire, 1001), .ask, "above the weekly budget it asks")
        XCTAssertEqual(try gate(.equipment, 1001), .ask)
        XCTAssertEqual(try gate(.prices, change: 0.10), .go)
        XCTAssertEqual(try gate(.prices, change: 0.11), .ask)
        XCTAssertEqual(try gate(.suppliers), .ask)
        XCTAssertEqual(try gate(.dismiss), .ask)
        e.setManagerAuthority(companyID: id, authority: .fullTrust)
        XCTAssertEqual(try gate(.hire, 1001), .go, "full trust is not held by the weekly budget")
        XCTAssertEqual(try gate(.equipment, 1001), .go)
        XCTAssertEqual(try gate(.prices, change: 0.5), .go)
        XCTAssertEqual(try gate(.suppliers), .go)
        XCTAssertEqual(try gate(.dismiss), .ask, "letting staff go is always the owner's call")
    }

    func testTheCashGuardStopsSpendingEvenWhenTrustedOrWithinBudget() throws {
        var (e, id) = try cafe(.fullTrust)
        let reserve = GoodsFlow.committedCash(e.state, data: e.data, weeks: ManagerModel.guardWeeks)
        let co = try company(e, id)
        XCTAssertEqual(ManagerModel.gate(e.state, co, power: .hire, amount: e.state.cash - reserve - 1, data: e.data), .go)
        XCTAssertEqual(ManagerModel.gate(e.state, co, power: .hire, amount: e.state.cash - reserve + 1, data: e.data), .hold, "cash would drop below rent and wages for the coming weeks")
        e.setManagerAuthority(companyID: id, authority: .withinBudget)
        e.setWeeklyBudget(companyID: id, amount: e.state.cash * 2)
        XCTAssertEqual(ManagerModel.gate(e.state, try company(e, id), power: .equipment, amount: e.state.cash - reserve + 1, data: e.data), .hold)
    }

    func testRoutineRestockIsNotHeldByTheAuthorityLevel() throws {
        var (e, id) = try cafe(.asksFirst)
        let co = try company(e, id)
        let asks = GoodsFlow.restockBudget(e.state, co, data: e.data)
        e.setManagerAuthority(companyID: id, authority: .fullTrust)
        XCTAssertEqual(GoodsFlow.restockBudget(e.state, try company(e, id), data: e.data), asks)
        XCTAssertEqual(asks, max(0, e.state.cash - GoodsFlow.committedCash(e.state, data: e.data)), "stock follows the low-cash rule only")
    }

    func testAnOverBudgetHireBecomesAnAskAndApprovingHiresAndRecordsIt() throws {
        var (e, id) = try gym(.withinBudget)
        e.setWeeklyBudget(companyID: id, amount: 1)
        let staff0 = e.state.staff(ofBusiness: id).count
        for _ in 0..<3 { _ = e.nextDay() }
        let asks = openAsks(e, id, kind: "fill")
        XCTAssertFalse(asks.isEmpty, "the manager asks for the hire it may not make alone")
        XCTAssertEqual(e.state.staff(ofBusiness: id).count, staff0, "nobody is hired before the owner agrees")
        let ask = try XCTUnwrap(asks.first)
        XCTAssertEqual(ask.options.count, 2)
        XCTAssertEqual(ManagerModel.pendingAsks(e.state, companyID: id).map(\.id).contains(ask.id), true)
        e.answer(messageID: ask.id, option: 0)
        XCTAssertGreaterThan(e.state.staff(ofBusiness: id).count, staff0, "approving hires")
        let hire = try XCTUnwrap(ManagerModel.actions(try company(e, id)).first { $0.kind == "hire" })
        XCTAssertGreaterThan(hire.amount, 0)
        XCTAssertFalse(hire.reason.isEmpty)
        XCTAssertTrue(hire.title.hasPrefix("Hired "))
    }

    func testNotNowKeepsTheManagerQuietForWeeks() throws {
        var (e, id) = try gym(.asksFirst)
        for _ in 0..<2 { _ = e.nextDay() }
        let first = try XCTUnwrap(openAsks(e, id, kind: "fill").first)
        let staff0 = e.state.staff(ofBusiness: id).count
        e.answer(messageID: first.id, option: 1)
        for _ in 0..<5 { _ = e.nextDay() }
        XCTAssertEqual(e.state.staff(ofBusiness: id).count, staff0)
        XCTAssertTrue(openAsks(e, id, kind: "fill").filter { $0.value("data")["role"].string == first.value("data")["role"].string }.isEmpty, "no second ask for the same post inside the quiet weeks")
    }

    func testBothHiringEntrancesObeyTheOneRule() throws {
        var (e, id) = try gym(.fullTrust)
        let staff0 = e.state.staff(ofBusiness: id).count
        e.update { s, d, _ in _ = StaffingPlan.openingFill(&s, companyIndex: s.companyIndex(id)!, data: d) }
        XCTAssertEqual(e.state.staff(ofBusiness: id).count, staff0 + 1, "the opening entrance hires under full trust")
        e.update { s, _, _ in s.week += ManagerOpening.windowWeeks + 3 }
        e.setWeeklyBudget(companyID: id, amount: 1)
        e.setManagerAuthority(companyID: id, authority: .withinBudget)
        let before = e.state.staff(ofBusiness: id).count
        for _ in 0..<3 { e.update { s, d, _ in StaffingPlan.weekly(&s, data: d); s.week += 1 } }
        XCTAssertEqual(e.state.staff(ofBusiness: id).count, before, "the standing entrance holds back above the weekly budget exactly as the opening one does")
        XCTAssertFalse(openAsks(e, id, kind: "fill").isEmpty)
    }

    func testEquipmentAboveTheBudgetIsAnAskWithAQuantity() throws {
        var (e, id) = try gym(.withinBudget)
        let bd = try XCTUnwrap(e.data.catalog["gym"])
        e.update { s, _, _ in let i = s.companyIndex(id)!; var eq = s.equipmentRecords(of: s.companies[i].id); eq[bd.equipment[0].id]["n"] = 2; s.setEquipmentRecords(eq, for: s.companies[i].id) }
        e.setWeeklyBudget(companyID: id, amount: 1)
        e.update { s, d, _ in
            let ci = s.companyIndex(id)!
            let staffPlan = s.companies[ci].value(CompanyKey.staffingPlan)
            _ = staffPlan
            ManagerOpening.runDay(&s, data: d)
        }
        for _ in 0..<10 { _ = e.nextDay() }
        let co = try company(e, id)
        XCTAssertEqual(CapacityModel.equipmentCount(e.state, co, bd.equipment[0]), 2, "nothing bought above the budget")
        let ask = try XCTUnwrap(openAsks(e, id, kind: "eq").first { $0.value("data")["id"].string == bd.equipment[0].id })
        XCTAssertGreaterThan(ask.value("data")["cost"].double, 0)
        XCTAssertGreaterThanOrEqual(ask.value("data")["qty"].int, 1)
        let n0 = CapacityModel.equipmentCount(e.state, co, bd.equipment[0])
        e.answer(messageID: ask.id, option: 0)
        XCTAssertGreaterThan(CapacityModel.equipmentCount(e.state, try company(e, id), bd.equipment[0]), n0)
        XCTAssertTrue(ManagerModel.actions(try company(e, id)).contains { $0.kind == "equipment" && $0.amount > 0 })
    }

    func testPriceMovesAskUnderAsksFirstAndActWithinBudgetWithAReason() throws {
        var (e, id) = try cafe(.asksFirst, seed: 7)
        e.setDirection(companyID: id, direction: .quality)
        func ratios() -> [Double] {
            SalesItems.rows(e.state, companyID: id, data: e.data).filter { $0.marketPrice > 0 && SalesItems.refusal(e.state, companyID: id, itemID: $0.id, data: e.data) == nil }.map { $0.price / $0.marketPrice }
        }
        let before = ratios()
        e.update { s, d, _ in ManagerStore.pricing(&s, s.companyIndex(id)!, data: d) }
        XCTAssertEqual(ratios(), before, "asks first: no price moved")
        let ask = try XCTUnwrap(openAsks(e, id, kind: "price").first)
        e.answer(messageID: ask.id, option: 0)
        XCTAssertNotEqual(ratios(), before, "approving moves the prices")
        let moved = try XCTUnwrap(ManagerModel.actions(try company(e, id)).first { $0.kind == "price" })
        XCTAssertFalse(moved.reason.isEmpty)
        var (f, fid) = try cafe(.withinBudget, seed: 7)
        f.setDirection(companyID: fid, direction: .quality)
        let start = SalesItems.rows(f.state, companyID: fid, data: f.data).map { $0.price }
        f.update { s, d, _ in ManagerStore.pricing(&s, s.companyIndex(fid)!, data: d) }
        XCTAssertNotEqual(SalesItems.rows(f.state, companyID: fid, data: f.data).map { $0.price }, start, "within budget a one-step move (5%) needs no asking")
        XCTAssertTrue(openAsks(f, fid, kind: "price").isEmpty)
    }

    func testIdleStaffAreOnlyEverLetGoWithTheOwnersApproval() throws {
        var (e, id) = try cafe(.fullTrust, seed: 9)
        let ci = try XCTUnwrap(e.state.companyIndex(id))
        var pid = 0
        e.update { s, d, _ in
            var p = Hiring.generateCandidate(role: "barista", company: s.company(id), tier: "mid", state: &s, data: d)
            p.set("pers", "steady")
            s.people[p.id] = p; pid = p.id
        }
        XCTAssertEqual(e.hire(personID: pid, companyID: id, monthlyWage: e.state.people[pid]!.askingMonthlyWage * 1.5), .ok)
        let role = "barista"
        e.update { s, d, _ in StaffingPlan.setTarget(&s, companyID: id, role: role, target: 0, data: d) }
        let staff0 = e.state.staff(ofBusiness: id).count
        for _ in 0..<(StaffingPlan.idleWeeksBeforeTrim + 2) {
            e.update { s, d, _ in
                s.companies[ci].lastWeek = WeekResult(units: 1, revenue: 10, accountRevenue: 10, cogs: 1, demand: 10, capacity: 100, utilization: 0.1, bottleneck: nil)
                StaffingPlan.weekly(&s, data: d)
            }
        }
        XCTAssertEqual(e.state.staff(ofBusiness: id).count, staff0, "full trust still does not let anyone go alone")
        let ask = try XCTUnwrap(openAsks(e, id, kind: "letgo").first)
        e.answer(messageID: ask.id, option: 0)
        XCTAssertTrue(ManagerModel.actions(try company(e, id)).contains { $0.kind == "letgo" })
    }

    func testTheDeskShowsTargetsBudgetAndWhatTheManagerDid() throws {
        var (e, id) = try cafe(.withinBudget)
        e.setWeeklyBudget(companyID: id, amount: 1000)
        e.setProfitTarget(companyID: id, amount: 750)
        e.setRatingTarget(companyID: id, rating: 4.3)
        let ci = try XCTUnwrap(e.state.companyIndex(id))
        e.update { s, _, _ in ManagerModel.recordAction(&s, companyIndex: ci, kind: "equipment", title: "Bought a second espresso machine", amount: 1200, reason: "24 customers left the lunch queue on Tuesday") }
        let desk = try XCTUnwrap(e.managerDesk(companyID: id))
        XCTAssertEqual(desk.authority, .withinBudget)
        XCTAssertEqual(desk.weeklyBudget, 1000)
        XCTAssertEqual(desk.spent, 1200)
        XCTAssertEqual(desk.left, 0)
        XCTAssertFalse(desk.budgetOnTrack, "spending above the budget (possible after the owner approves) shows as off track")
        XCTAssertFalse(desk.onTrack)
        XCTAssertEqual(desk.targets.map(\.id), ["profit", "team", "rating"])
        XCTAssertEqual(desk.targets[0].target, 750)
        XCTAssertEqual(desk.targets[2].target, 4.3, accuracy: 1e-9)
        XCTAssertEqual(desk.powers.map(\.text), ["Within budget", "Within budget", "Up to 10%", "Asks you", "Asks you"])
        XCTAssertEqual(desk.powers.map(\.allowed), [true, true, true, false, false])
        XCTAssertEqual(desk.actions.first?.reason, "24 customers left the lunch queue on Tuesday")
        XCTAssertEqual(desk.actions.first?.amount, 1200)
        XCTAssertFalse(desk.managerLine.isEmpty)
        XCTAssertEqual(desk.directionLine, ManagerModel.directionLine(nil))
        e.setDirection(companyID: id, direction: .lean)
        XCTAssertEqual(try XCTUnwrap(e.managerDesk(companyID: id)).directionLine, ManagerModel.Direction.lean.text)
    }

    func testTheDigestListsWhatWasDoneOnceWithItsReason() throws {
        var (e, id) = try cafe(.fullTrust)
        let ci = try XCTUnwrap(e.state.companyIndex(id))
        e.update { s, _, _ in ManagerModel.recordAction(&s, companyIndex: ci, kind: "price", title: "Raised the price of Latte", reason: "one step to match the quality you asked for") }
        e.update { s, d, _ in
            let n = s.people[s.companies[ci].managerID!]!
            ManagerVoice.digestWeek(&s, companyIndex: ci, manager: n, bd: d.catalog["cafe"]!, utilisation: 0.7)
            ManagerVoice.digestWeek(&s, companyIndex: ci, manager: n, bd: d.catalog["cafe"]!, utilisation: 0.7)
        }
        let reports = e.state.messages.filter { $0.companyID == id && $0.title.hasSuffix(": what I did") }
        XCTAssertEqual(reports.count, 1, "the same action is never reported twice")
        XCTAssertTrue(reports[0].body.contains("Raised the price of Latte: one step to match the quality you asked for"))
        XCTAssertTrue(ManagerModel.actions(try company(e, id)).allSatisfy { $0.digested })
    }
}
