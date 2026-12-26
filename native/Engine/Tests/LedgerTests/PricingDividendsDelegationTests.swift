import XCTest
import GameCore
import Countries
import Finance
import Businesses
import Simulation

final class PricingDividendsDelegationTests: XCTestCase {
    private func open(_ e: inout GameEngine, _ trade: String) throws -> Int {
        e.update { s, _, _ in Ledger.move(&s, 200_000_000, why: "Test funds") }
        guard case .success(let id) = e.startCompany(tradeID: trade, cityID: e.state.player.cityID) else { throw SetupFailure("no company") }
        e.update { s, _, _ in if let i = s.companyIndex(id) { s.companies[i].status = .open } }
        return id
    }

    func testAPriceCannotLeaveTheTradesOwnRange() throws {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 21)
        let id = try open(&e, "grocery")
        let limits = SalesItems.range(for: try XCTUnwrap(e.data.catalog["grocery"]))
        for _ in 0..<60 { e.update { s, d, _ in PriceMoves.step(&s, companyID: id, up: true, data: d) } }
        for row in SalesItems.rows(e.state, companyID: id, data: e.data) { XCTAssertLessThanOrEqual(row.price, row.marketPrice * limits.upperBound + 1e-6) }
        for _ in 0..<120 { e.update { s, d, _ in PriceMoves.step(&s, companyID: id, up: false, data: d) } }
        for row in SalesItems.rows(e.state, companyID: id, data: e.data) { XCTAssertGreaterThanOrEqual(row.price, row.marketPrice * limits.lowerBound - 1e-6) }
    }

    func testAnItemOfAnotherTradeCanBeBoughtOwnedAndSold() throws {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 22)
        let id = try open(&e, "cafe")
        let bd = try XCTUnwrap(e.data.catalog["cafe"])
        XCTAssertFalse(bd.foreignItems.isEmpty, "the catalogue carries the other trades' items")
        let mine = Set(bd.equipment.map { $0.id })
        let needs = e.equipmentNeeds(companyID: id)
        guard let foreign = needs.first(where: { !mine.contains($0.equipmentID) && !$0.isVehicle && !$0.isSoftware && $0.canUsed == false || (!mine.contains($0.equipmentID) && !$0.isVehicle && !$0.isSoftware) }) else { throw SetupFailure("no plain foreign item") }
        XCTAssertEqual(e.buyEquipmentItem(companyID: id, equipmentID: foreign.equipmentID), .ok)
        XCTAssertTrue(e.ownedEquipment(companyID: id).contains { $0.equipmentID == foreign.equipmentID }, "it shows in My items")
        XCTAssertEqual(e.equipmentNeeds(companyID: id).first { $0.equipmentID == foreign.equipmentID }?.have ?? 0, 1, "the store list is not stale after a purchase")
        XCTAssertNotNil(e.sellAllEquipment(companyID: id, equipmentID: foreign.equipmentID).listingID, "and it can be sold")
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty, "\(Ledger.gaps(e.state))")
    }

    func testDelegationLinesFollowWhoIsHired() throws {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 24)
        let id = try open(&e, "webdev")
        var line = try XCTUnwrap(e.delegationLines().first { $0.id == id })
        XCTAssertEqual(line.rehire, "You")
        e.update { s, _, _ in if let i = s.companyIndex(id) { s.appointManager(personID: 0, ofBusiness: s.companies[i].id, monthlyWage: 0) } }
        line = try XCTUnwrap(e.delegationLines().first { $0.id == id })
        XCTAssertEqual(line.rehire, "Manager")
        XCTAssertEqual(line.payroll, "Manager")
    }

    func testSeverityFollowsKindAndSizeAgainstNetWorth() throws {
        var m = Message(raw: [:])
        m.kind = "ask"; m.status = "open"; m.actionID = "x"; m.tone = "n"
        m.raw["opts"] = .array([.object(["t": "Spend", "fx": .object(["cash": -10_000])])])
        XCTAssertEqual(Delegation.level(of: m, netWorth: 10_000_000), 2, "10k at 10M is a manager's matter")
        XCTAssertEqual(Delegation.level(of: m, netWorth: 100_000), 5, "the same 10k at 100k is the owner's")
        var pay = m; pay.actionID = "pay29x"
        XCTAssertEqual(Delegation.level(of: pay, netWorth: 100_000), 1, "payroll is routine whatever its size")
    }

    func testAManagerTakesASmallDecisionAndTheOwnerKeepsTheRest() throws {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 26)
        let id = try open(&e, "webdev")
        func post() -> [Message] {
            e.update { s, _, _ in
                s.addMessage(kind: "decision", from: "Staff", title: "Fix the printer?", body: "It broke.", companyID: id, tone: "n", status: "open",
                             options: [.option("Fix it", "", effects: ["cash": -1000]), .option("Leave it", "", effects: [:])])
            }
            return e.state.messages.filter { $0.status == "open" && $0.title == "Fix the printer?" }
        }
        XCTAssertEqual(e.routeFreshDecisions(post()), 0)
        XCTAssertFalse(e.openDecisions.isEmpty)
        e.update { s, _, _ in
            Ledger.move(&s, 900_000_000, why: "Test funds")
            if let i = s.companyIndex(id) { s.appointManager(personID: 0, ofBusiness: s.companies[i].id, monthlyWage: 0) }
        }
        e.setManagerAuthority(companyID: id, authority: .withinBudget)
        let fresh = Array(post().suffix(1))
        XCTAssertEqual(e.routeFreshDecisions(fresh), 1)
        let done = try XCTUnwrap(e.state.messages.first { $0.id == fresh[0].id })
        XCTAssertEqual(done.status, "done")
        XCTAssertFalse(done.handledBy.isEmpty)
        XCTAssertEqual(done.int("pick"), 1, "the manager takes the option that costs nothing")
    }

    func testAtlasTakesEveryPolicyWithoutChoosingAnInsurerFirst() throws {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 27)
        let id = try open(&e, "webdev")
        e.update { s, _, _ in if let i = s.companyIndex(id) { s.companies[i].raw["insr"] = .null } }
        let cover = try XCTUnwrap(e.coverageOverview(companyID: id))
        let policy = try XCTUnwrap(cover.policies.first { !$0.isOn })
        let out = e.buyInsurance(companyID: id, product: policy.id, receiptCompanyID: id)
        XCTAssertEqual(out.result, .done)
        XCTAssertEqual(e.state.company(id)?.value("insr")["name"].string, "Atlas Insurance")
    }

    func testStartingACompanySendsOnlyTheFreePapersAndBuysNothing() throws {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 28)
        e.update { s, _, _ in Ledger.move(&s, 300_000_000, why: "Test funds") }
        guard case .success(let out) = e.startCompanyChoosingPremises(tradeID: "cafe", cityID: e.state.player.cityID, size: 1, name: nil, pick: nil) else { throw SetupFailure("no start") }
        let co = try XCTUnwrap(e.state.company(out.companyID))
        let docs = co.value("docs").object
        let bd = try XCTUnwrap(e.data.catalog[co.type])
        let w = World(state: e.state, data: e.data)
        let paid = docs.keys.filter { Documents.cost($0, company: co, bd, w) > 0 }
        XCTAssertTrue(paid.isEmpty, "no paid document is bought for the player: \(paid.sorted())")
        XCTAssertFalse(e.state.premises(of: co).hasPlace, "no place is rented by itself")
        XCTAssertTrue(e.state.staff(of: co).isEmpty)
    }

    func testABusinessHasAtMostOneManager() throws {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 28)
        let id = try open(&e, "webdev")
        var hired = 0
        e.update { s, d, _ in
            guard let co = s.company(id), let bd = d.catalog[co.type] else { return }
            for _ in 0..<3 {
                let c = ManagerModel.generateCandidate(company: co, type: bd.managerType, state: &s, data: d)
                if ManagerModel.hire(&s, personID: c.id, companyID: id, monthlyWage: c.askingMonthlyWage * 1.4, data: d) == .ok { hired += 1 }
            }
        }
        XCTAssertGreaterThanOrEqual(hired, 1)
        XCTAssertEqual(e.state.payrollMembers(ofBusiness: id).filter { $0.isManager }.count, 1)
        XCTAssertNotNil(e.state.managerContract(ofBusiness: id))
        XCTAssertNotNil(e.state.company(id)?.managerID)
        XCTAssertEqual(e.state.companies.filter { $0.id == id }.count, 1)
    }

    func testADecisionAboveTheManagersBudgetGoesToThePlayer() throws {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 29)
        let id = try open(&e, "webdev")
        e.update { s, _, _ in
            Ledger.move(&s, 900_000_000, why: "Test funds")
            if let i = s.companyIndex(id) { s.appointManager(personID: 0, ofBusiness: s.companies[i].id, monthlyWage: 0) }
        }
        e.setManagerAuthority(companyID: id, authority: .withinBudget)
        func post(_ title: String, cost: Double) -> [Message] {
            e.update { s, _, _ in
                s.addMessage(kind: "decision", from: "Staff", title: title, body: "Needs a call.", companyID: id, tone: "n", status: "open",
                             options: [.option("Do it", "", effects: ["cash": .number(-cost)]), .option("Leave it", "", effects: [:])])
            }
            return e.state.messages.filter { $0.status == "open" && $0.title == title }
        }
        let limit = ManagerModel.weeklyBudget(of: try XCTUnwrap(e.state.company(id)), e.state, data: e.data)
        let small = post("Small spend", cost: limit * 0.1)
        XCTAssertEqual(e.routeFreshDecisions(small), 1, "within the budget the manager decides")
        let big = post("Big spend", cost: limit * 20)
        XCTAssertEqual(e.routeFreshDecisions(big), 0, "above the budget the manager does not decide")
        XCTAssertTrue(e.ownerDecisions.contains { $0.title == "Big spend" }, "it waits in the player's inbox")
    }
}
