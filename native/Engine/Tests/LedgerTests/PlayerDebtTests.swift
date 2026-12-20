import XCTest
import GameCore
import Countries
import Finance
import Businesses
@testable import Simulation

final class PlayerDebtTests: XCTestCase {
    private func player() throws -> GameEngine {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: 5)
        e.update { s, _, _ in
            s.week = 60
            s.loans.removeAll()
            Ledger.set(&s, to: 0)
        }
        return e
    }

    private func cafe(_ e: inout GameEngine, status: CompanyStatus = .open) throws -> Int {
        e.update { s, _, _ in Ledger.move(&s, 600_000_000, why: "Test funds") }
        guard case .success(let id) = e.startCompany(tradeID: "cafe", cityID: e.state.player.cityID) else { XCTFail("start"); throw SetupFailure("none") }
        _ = e.quickSetup(companyID: id); _ = e.openCompany(companyID: id)
        var days = 0
        while e.state.company(id)?.status != .open && days < 70 { _ = e.nextDay(); _ = e.openCompany(companyID: id); days += 1 }
        e.update { s, _, _ in
            s.week = 60
            s.loans.removeAll()
            s.companies[s.companyIndex(id)!].status = status
            Ledger.set(&s, to: 0)
        }
        return id
    }

    @discardableResult
    private func addIdleStock(_ s: inout GameState, value: Double) -> AssetRef {
        s.addHolding(.stockLot, owner: s.playerOwner, detail: ["quantity": .number(100), "unitCost": .number(value / 100)])
    }

    @discardableResult
    private func addIdleMachine(_ s: inout GameState, value: Double) -> AssetRef {
        s.addHolding(.equipment, owner: s.playerOwner, detail: ["mbv": .number(value)])
    }

    @discardableResult
    private func addEmptyBuilding(_ s: inout GameState, value: Double) -> AssetRef {
        s.addHolding(.building, owner: s.playerOwner, detail: ["value": .number(value)])
    }

    private func sinkBelowLimit(_ s: inout GameState, by extra: Double = 1_000) {
        Ledger.set(&s, to: -s.overdraftLimit - extra)
    }

    private func expireGrace(_ s: inout GameState) {
        var flags = s.rest[StateKey.flags] ?? .object([:])
        flags["graceW"] = .number(Double(s.week - 1))
        s.rest[StateKey.flags] = flags
    }

    func testGraceStartsWhenTheAccountIsBelowTheLimit() throws {
        var e = try player()
        e.update { s, _, _ in sinkBelowLimit(&s) }
        XCTAssertTrue(PlayerDebt.cannotPay(e.state))
        e.runFailureChecks()
        XCTAssertEqual(Banking.graceUntil(e.state), e.state.week + Banking.graceWeeks)
        XCTAssertTrue(e.state.messages.contains { $0.title == PlayerDebt.graceTitle })
        XCTAssertEqual(e.debtStanding.phase, .grace(weeksLeft: 4, until: e.state.week + 4))
        XCTAssertNotNil(e.debtStanding.warning)
        XCTAssertTrue(e.debtStanding.holdsLoansAndBigPurchases)
    }

    func testNoGraceWhileTheAccountIsInsideTheLimit() throws {
        var e = try player()
        e.update { s, _, _ in Ledger.set(&s, to: -s.overdraftLimit + 1_000) }
        e.runFailureChecks()
        XCTAssertNil(Banking.graceUntil(e.state))
        XCTAssertEqual(e.debtStanding.phase, .fine)
    }

    func testGraceBlocksNewLoans() throws {
        var e = try player()
        e.update { s, _, _ in s.credit = 90 }
        XCTAssertGreaterThan(e.loanOffer(kind: "cons", amount: 1).maximum, 0)
        e.update { s, _, _ in sinkBelowLimit(&s) }
        e.runFailureChecks()
        XCTAssertEqual(e.loanOffer(kind: "cons", amount: 1).maximum, 0)
        XCTAssertTrue(e.loanAssessment(kind: "cons").refusal?.contains("grace period") ?? false)
    }

    func testGraceBlocksBigPurchasesButNotSmallOnes() throws {
        var e = try player()
        e.update { s, _, _ in Ledger.set(&s, to: 100_000_000); sinkBelowLimit(&s) }
        e.runFailureChecks()
        e.update { s, _, _ in Ledger.set(&s, to: 100_000_000) }
        let big = Luxury.categories.flatMap(\.items).min { $0.price < $1.price }!
        XCTAssertTrue(GraceRules.isBig(big.price, state: e.state, context: e.context))
        XCTAssertFalse(GraceRules.isBig(500, state: e.state, context: e.context))
        let before = e.state.cash
        XCTAssertEqual(e.buyLuxury(itemID: big.id), .notPossible)
        XCTAssertEqual(e.state.cash, before, "nothing was paid")
        let small = e.holdingBigPurchaseDuringGrace(refused: false) { engine in
            engine.update { s, _, _ in Payments.playerPays(&s, 500, label: "Small purchase") }
            return true
        }
        XCTAssertTrue(small)
        XCTAssertEqual(e.state.cash, before - 500, accuracy: 0.5)
    }

    func testBigPurchasesAreOpenOutsideGrace() throws {
        var e = try player()
        e.update { s, _, _ in Ledger.set(&s, to: 100_000_000) }
        let cheapest = Luxury.categories.flatMap(\.items).min { $0.price < $1.price }!
        XCTAssertEqual(e.buyLuxury(itemID: cheapest.id), .ok)
    }

    func testNothingHappensToThingsDuringGrace() throws {
        var e = try player()
        var stock = AssetRef(kind: .stockLot, id: 0)
        e.update { s, _, _ in stock = addIdleStock(&s, value: 100_000); sinkBelowLimit(&s) }
        e.runFailureChecks()
        e.update { s, _, _ in s.week += 3 }
        e.runFailureChecks()
        XCTAssertTrue(e.state.holdings.contains(stock))
        XCTAssertTrue(e.state.messages.contains { $0.title == PlayerDebt.finalWarningTitle })
    }

    func testAfterGraceTheBankSellsTheIdleStockFirstAndStopsWhenTheDebtIsPaid() throws {
        var e = try player()
        var stock = AssetRef(kind: .stockLot, id: 0), machine = stock, building = stock
        e.update { s, _, _ in
            stock = addIdleStock(&s, value: 100_000_000)
            machine = addIdleMachine(&s, value: 50_000)
            building = addEmptyBuilding(&s, value: 50_000)
            sinkBelowLimit(&s)
        }
        e.runFailureChecks()
        e.update { s, _, _ in expireGrace(&s) }
        e.runFailureChecks()
        XCTAssertFalse(e.state.holdings.contains(stock), "the idle stock is sold first")
        XCTAssertTrue(e.state.holdings.contains(machine), "nothing else is sold once the debt is paid")
        XCTAssertTrue(e.state.holdings.contains(building))
        XCTAssertGreaterThanOrEqual(e.state.cash, 0)
        XCTAssertFalse(Banking.graceStarted(e.state), "the debt is cleared and the grace is over")
        XCTAssertTrue(e.state.messages.contains { $0.title == PlayerDebt.forcedSaleTitle && $0.body.contains("covered what you owed") })
    }

    func testTheBankPaysSeventyFivePercentOfTheValue() throws {
        var e = try player()
        e.update { s, _, _ in
            addIdleStock(&s, value: 40_000_000)
            Ledger.set(&s, to: -1_000)
            var flags = s.rest[StateKey.flags] ?? .object([:])
            flags["graceW"] = .number(Double(s.week - 1))
            s.rest[StateKey.flags] = flags
        }
        e.update { s, _, _ in
            let raised = ForcedSale.run(&s).raised
            XCTAssertEqual(ForcedSale.priceShare, 0.75)
            XCTAssertEqual(raised, 30_000_000, accuracy: 1)
            XCTAssertEqual(s.cash, 30_000_000 - 1_000, accuracy: 1)
        }
    }

    func testTheSaleOrderIsStockThenMachinesThenBuildingsThenRunningBusinesses() throws {
        var e = try player()
        let running = try cafe(&e)
        let closed = try cafe(&e, status: .closed)
        e.update { s, _, _ in
            s.companies[s.companyIndex(running)!].status = .open
            s.companies[s.companyIndex(closed)!].inventory = 5_000
            addEmptyBuilding(&s, value: 80_000)
            addIdleMachine(&s, value: 60_000)
            addIdleStock(&s, value: 20_000)
        }
        let candidates = ForcedSaleCandidates.all(e.state)
        XCTAssertEqual(candidates.map(\.tier), candidates.map(\.tier).sorted())
        XCTAssertEqual(Set(candidates.map(\.tier)), Set(ForcedSaleTier.allCases))
        XCTAssertEqual(candidates.last?.item, .runningBusiness(running), "a running business is sold last")
        XCTAssertEqual(candidates.first?.tier, .idleStock)
    }

    func testRunningBusinessesAreSoldOnlyWhenIdleThingsAreNotEnough() throws {
        var e = try player()
        let id = try cafe(&e)
        var machine = AssetRef(kind: .equipment, id: 0)
        e.update { s, _, _ in
            machine = addIdleMachine(&s, value: 20_000)
            Ledger.set(&s, to: -1_000_000_000)
        }
        e.update { s, _, _ in
            _ = ForcedSale.run(&s)
        }
        XCTAssertFalse(e.state.holdings.contains(machine))
        XCTAssertEqual(e.state.company(id)?.status, .sold, "idle things did not cover the debt, so the business went too")
        XCTAssertEqual(e.state.holdings.used(by: id).count, 0)
    }

    func testAClosedBusinessIsSoldPieceByPieceBeforeARunningOne() throws {
        var e = try player()
        let running = try cafe(&e)
        let closed = try cafe(&e, status: .closed)
        e.update { s, _, _ in
            s.companies[s.companyIndex(running)!].status = .open
            s.companies[s.companyIndex(closed)!].inventory = 100_000_000
            Ledger.set(&s, to: -1_000)
        }
        e.update { s, _, _ in _ = ForcedSale.run(&s) }
        XCTAssertEqual(e.state.company(closed)?.inventory, 0, "the idle stock went first")
        XCTAssertEqual(e.state.company(running)?.status, .open)
        XCTAssertEqual(e.state.company(closed)?.status, .closed)
    }

    func testALoanSecuredOnASoldMachineIsPaidFromTheProceeds() throws {
        var e = try player()
        var loanID = 0
        e.update { s, _, _ in
            let machine = addIdleMachine(&s, value: 40_000)
            var l = Loan(raw: [:])
            l.id = s.makeID(); loanID = l.id
            l.kind = "secured"; l.name = "Machine loan"; l.balance = 10_000; l.originalAmount = 10_000; l.security = machine
            s.loans.append(l)
            Ledger.set(&s, to: -1_000)
            _ = ForcedSale.run(&s)
            XCTAssertFalse(s.loans.contains { $0.id == loanID }, "the loan on the machine is paid off")
            XCTAssertEqual(s.cash, -1_000 + 30_000 - 10_000, accuracy: 1)
        }
    }

    func testGameOverWhenNothingIsLeftToSellAndTheDebtRemains() throws {
        var e = try player()
        let id = try cafe(&e)
        e.update { s, _, _ in
            let i = s.companyIndex(id)!
            s.releaseEquipmentAndVehicles(of: id)
            s.companies[i].inventory = 0
            s.removeOwnedBuildings(of: id)
            s.endLeasedBuildings(of: id)
            s.bills.receivables.removeAll()
            sinkBelowLimit(&s, by: 5_000_000)
        }
        XCTAssertTrue(ForcedSale.nothingLeftToSell(e.state))
        e.runFailureChecks()
        XCTAssertFalse(e.state.isGameOver, "grace comes first")
        e.update { s, _, _ in expireGrace(&s) }
        e.runFailureChecks()
        XCTAssertEqual(e.state.gameOver["reason"].string, "insolvent")
        XCTAssertTrue(e.state.isGameOver)
    }

    func testBeingBackAboveTheLimitEndsTheGrace() throws {
        var e = try player()
        e.update { s, _, _ in sinkBelowLimit(&s) }
        e.runFailureChecks()
        XCTAssertNotNil(Banking.graceUntil(e.state))
        e.update { s, _, _ in Ledger.set(&s, to: 1_000) }
        e.runFailureChecks()
        XCTAssertNil(Banking.graceUntil(e.state))
        XCTAssertFalse(Banking.graceStarted(e.state))
        XCTAssertTrue(e.state.messages.contains { $0.title == PlayerDebt.backOnTrackTitle })
    }

    func testABusinessNeverGoesBustOnItsOwn() throws {
        var e = try player()
        let id = try cafe(&e)
        for _ in 0..<(12 * 7) {
            e.update { s, _, _ in Ledger.moveRaw(&s, -s.cash - 1_000, businessID: id) }
            e.nextDay()
        }
        XCTAssertNotEqual(e.state.company(id)?.status, .bust)
    }

    func testTheSaleNoticesUsePlainWords() throws {
        var e = try player()
        e.update { s, _, _ in
            addIdleStock(&s, value: 100_000_000)
            sinkBelowLimit(&s)
        }
        e.runFailureChecks()
        e.update { s, _, _ in expireGrace(&s) }
        e.runFailureChecks()
        let notice = try XCTUnwrap(e.state.messages.first { $0.title == PlayerDebt.forcedSaleTitle })
        XCTAssertTrue(notice.body.contains("75%"))
        XCTAssertTrue(notice.body.contains("unused stock"))
        XCTAssertFalse(notice.body.lowercased().contains("bankrupt"))
        XCTAssertFalse(notice.body.lowercased().contains("creditor"))
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty, "\(Ledger.gaps(e.state))")
    }
}
