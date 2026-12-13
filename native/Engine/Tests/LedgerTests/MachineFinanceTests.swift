import XCTest
import GameCore
import Finance
import PlayerMarket
@testable import Simulation

final class MachineFinanceTests: XCTestCase {
    private func setup() throws -> (GameEngine, Listing) {
        var e = try MarketTestSupport.engine(country: "UK", seed: 7)
        e.update { s, _, _ in Ledger.move(&s, 50_000_000, why: "Test funds"); s.credit = 90 }
        let offer = try XCTUnwrap(e.state.marketWorld.market.listings.filter { $0.kind == .equipmentOrVehicle && $0.countryCode == "UK" && $0.unitPrice > 20_000 }.min { $0.unitPrice < $1.unitPrice })
        return (e, offer)
    }

    private func labels(_ e: GameEngine) -> [String] { e.state.statement.map(\.label) }

    func testFinancingPaysTheDownPaymentAndSecuresTheLoanOnTheMachine() throws {
        var (e, offer) = try setup()
        let quote = try XCTUnwrap(e.machineQuote(listingID: offer.id))
        XCTAssertNil(quote.financeRefusal)
        let cash = e.state.cash
        let loansBefore = e.state.loans.count
        XCTAssertFalse(e.buyMachineFromMarket(listingID: offer.id, payment: .finance).isRefused)
        XCTAssertEqual(e.state.loans.count, loansBefore + 1)
        let loan = try XCTUnwrap(e.state.loans.last)
        let ref = try XCTUnwrap(offer.assets.first)
        XCTAssertEqual(loan.security, ref)
        XCTAssertEqual(loan.balance, quote.loanAmount, accuracy: 0.5)
        XCTAssertEqual(e.state.holdings.record(ref)?.owner, e.state.playerOwner)
        XCTAssertEqual(cash - e.state.cash, quote.downPayment, accuracy: 1)
        XCTAssertTrue(labels(e).contains { $0.hasPrefix("Machine finance drawn") })
        XCTAssertTrue(e.state.statement.allSatisfy { !$0.label.isEmpty })
    }

    func testAFinancedMachineCannotBeSoldUntilTheLoanIsRepaid() throws {
        var (e, offer) = try setup()
        XCTAssertFalse(e.buyMachineFromMarket(listingID: offer.id, payment: .finance).isRefused)
        let ref = try XCTUnwrap(offer.assets.first)
        e.nextDay()
        XCTAssertTrue(e.listMachineForSale(asset: ref, unitPrice: offer.unitPrice).isRefused)
    }

    func testFinancingIsRefusedWhenTheBankWillNotLend() throws {
        var (e, offer) = try setup()
        e.update { s, _, _ in s.credit = 10 }
        let cash = e.state.cash
        let loans = e.state.loans.count
        XCTAssertTrue(e.buyMachineFromMarket(listingID: offer.id, payment: .finance).isRefused)
        XCTAssertEqual(e.state.cash, cash)
        XCTAssertEqual(e.state.loans.count, loans)
        XCTAssertNotEqual(e.state.holdings.record(try XCTUnwrap(offer.assets.first))?.owner, e.state.playerOwner)
    }

    func testAFailedFinancedBuyLeavesNoLoanBehind() throws {
        var (e, offer) = try setup()
        e.update { s, _, _ in
            let target: Double = offer.unitPrice * 0.2
            Ledger.moveRaw(&s, target - s.cash)
            s.overdraftLimit = 0
        }
        let loans = e.state.loans.count
        let cash = e.state.cash
        XCTAssertTrue(e.buyMachineFromMarket(listingID: offer.id, payment: .finance).isRefused)
        XCTAssertEqual(e.state.loans.count, loans)
        XCTAssertEqual(e.state.cash, cash, accuracy: 0.01)
    }

    func testLeasingKeepsTheCashAndChargesTheFirstMonth() throws {
        var (e, offer) = try setup()
        let quote = try XCTUnwrap(e.machineQuote(listingID: offer.id))
        let cash = e.state.cash
        XCTAssertFalse(e.buyMachineFromMarket(listingID: offer.id, payment: .lease).isRefused)
        let ref = try XCTUnwrap(offer.assets.first)
        let record = try XCTUnwrap(e.state.holdings.record(ref))
        XCTAssertTrue(record.isLeased)
        XCTAssertEqual(record.leaseMonthly, quote.leaseMonthly, accuracy: 0.01)
        XCTAssertEqual(cash - e.state.cash, quote.leaseMonthly, accuracy: 1)
        XCTAssertTrue(labels(e).contains { $0.hasPrefix("Machine lease, first month") })
        XCTAssertTrue(labels(e).contains { $0.hasPrefix("Lessor pays the seller") })
        XCTAssertEqual(e.state.securedBalance(on: ref), 0)
        XCTAssertEqual(e.state.lendableRoom(on: ref), 0)
    }

    func testALeasedMachineCannotBeListed() throws {
        var (e, offer) = try setup()
        XCTAssertFalse(e.buyMachineFromMarket(listingID: offer.id, payment: .lease).isRefused)
        let ref = try XCTUnwrap(offer.assets.first)
        e.nextDay()
        XCTAssertTrue(e.listMachineForSale(asset: ref, unitPrice: offer.unitPrice).isRefused)
    }

    func testMonthlyLeasePaymentsRunUntilTheTermEndsThenTheMachineGoesBack() throws {
        var (e, offer) = try setup()
        XCTAssertFalse(e.buyMachineFromMarket(listingID: offer.id, payment: .lease).isRefused)
        let ref = try XCTUnwrap(offer.assets.first)
        let monthly = try XCTUnwrap(e.state.holdings.record(ref)).leaseMonthly
        var cash = e.state.cash
        e.update { s, _, _ in MachineLeases.collectMonthly(&s) }
        XCTAssertEqual(cash - e.state.cash, monthly, accuracy: 1)
        XCTAssertTrue(labels(e).contains { $0.hasPrefix("Machine lease: ") })
        e.update { s, _, _ in s.week = s.holdings.record(ref)!.leaseEndWeek }
        cash = e.state.cash
        e.update { s, _, _ in MachineLeases.collectMonthly(&s) }
        XCTAssertNil(e.state.holdings.record(ref))
        XCTAssertEqual(e.state.cash, cash, accuracy: 0.01)
    }

    func testBuyingOutALeaseMakesTheMachineYoursForTheResidual() throws {
        var (e, offer) = try setup()
        XCTAssertFalse(e.buyMachineFromMarket(listingID: offer.id, payment: .lease).isRefused)
        let ref = try XCTUnwrap(offer.assets.first)
        let price = MachineLeases.buyoutPrice(of: try XCTUnwrap(e.state.holdings.record(ref)))
        let cash = e.state.cash
        XCTAssertTrue(e.buyOutLeasedMachine(ref))
        XCTAssertEqual(cash - e.state.cash, price, accuracy: 1)
        XCTAssertFalse(try XCTUnwrap(e.state.holdings.record(ref)).isLeased)
        XCTAssertTrue(labels(e).contains { $0.hasPrefix("Lease bought out") })
    }

    func testGivingALeaseBackEarlyCostsThreeMonthsAndRemovesTheMachine() throws {
        var (e, offer) = try setup()
        XCTAssertFalse(e.buyMachineFromMarket(listingID: offer.id, payment: .lease).isRefused)
        let ref = try XCTUnwrap(offer.assets.first)
        let fee = MachineLeases.earlyReturnFee(of: try XCTUnwrap(e.state.holdings.record(ref)))
        let cash = e.state.cash
        XCTAssertTrue(e.giveBackLeasedMachine(ref))
        XCTAssertEqual(cash - e.state.cash, fee, accuracy: 1)
        XCTAssertNil(e.state.holdings.record(ref))
    }
}
