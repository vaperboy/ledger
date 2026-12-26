import XCTest
import GameCore
import Finance
import Property
import Simulation
@testable import Ledger

@MainActor
final class PaymentContractFlowTests: XCTestCase {

    private func engine(cash: Double = 50_000_000) throws -> GameEngine {
        var e = try GameEngine.newGame(countryCode: "UK", playerName: "Tester", seed: 4242)
        e.update { s, _, _ in
            if cash > s.cash {
                Payments.playerReceives(&s, cash - s.cash, label: "Test funds")
            } else {
                Payments.playerPays(&s, s.cash - cash, label: "Test spend")
            }
        }
        return e
    }

    private func plot(_ e: GameEngine) -> ContractPurchase {
        .plot(city: e.homeBuildCityID, district: "Outskirts", kind: .house)
    }

    func testTheSignatureNeedsARealStroke() {
        XCTAssertFalse(SignatureInk().isReal)
        XCTAssertFalse(SignatureInk(strokes: [[CGPoint(x: 0.5, y: 0.5)]]).isReal)
        XCTAssertFalse(SignatureInk(strokes: [[CGPoint(x: 0.5, y: 0.5), CGPoint(x: 0.55, y: 0.5)]]).isReal)
        XCTAssertTrue(SignatureInk(strokes: [[CGPoint(x: 0.1, y: 0.5), CGPoint(x: 0.9, y: 0.5)]]).isReal)
        XCTAssertTrue(SignatureInk.spoken.isReal)
    }

    func testASwipeToScrollDoesNotSign() {
        XCTAssertFalse(SignatureInk(strokes: [[CGPoint(x: 0.5, y: 0.95), CGPoint(x: 0.56, y: 0.05)]]).isReal)
    }

    func testTheSignatureSurvivesSaving() {
        let ink = SignatureInk(strokes: [[CGPoint(x: 0.1, y: 0.25), CGPoint(x: 0.9, y: 0.75)], [CGPoint(x: 0.5, y: 0.5)]])
        XCTAssertEqual(SignatureInk(encoded: ink.encoded), ink)
    }

    func testSigningRunsOnce() {
        var signing = ContractSigning()
        var runs = 0
        XCTAssertNil(signing.sign { () -> Int? in runs += 1; return 1 })
        signing.ink = .spoken
        XCTAssertEqual(signing.sign { () -> Int? in runs += 1; return 1 }, 1)
        XCTAssertNil(signing.sign { () -> Int? in runs += 1; return 1 })
        XCTAssertEqual(runs, 1)
        XCTAssertFalse(signing.canSign)
    }

    func testARefusedSignatureCanBeTriedAgain() {
        var signing = ContractSigning()
        signing.ink = .spoken
        XCTAssertNil(signing.sign { () -> Int? in nil })
        XCTAssertTrue(signing.canSign)
    }

    func testAPlotOffersContractAndCash() throws {
        let e = try engine()
        let s = ContractDealSummary.make(e, purchase: plot(e), pay: .contract)
        XCTAssertEqual(s.title, "Build a house")
        XCTAssertEqual(s.lines.map(\.label), ["Plot", "Legal and permits", "Site preparation"])
        XCTAssertEqual(s.pays.map(\.title), ["Over 130 days", "All at once"])
        XCTAssertEqual(s.actionTitle, "Go to signing")
        XCTAssertEqual(s.action, .sign)
        XCTAssertTrue(s.canContinue)
        XCTAssertEqual(s.paper.heading, "Contract of sale")
        XCTAssertEqual(s.paper.rows.map(\.label), ["Price if paid at once", "Paying over time adds 4%", "Contract price"])
        XCTAssertEqual(s.paper.signRows.map(\.label), ["You pay today", "Then each day", "For", "Money left after today"])
        XCTAssertEqual(s.paper.clauses.map(\.lead), ["Today", "Then", "You may build", "If you pay late,"])
    }

    func testCashBuysWithoutASignature() throws {
        let e = try engine()
        let s = ContractDealSummary.make(e, purchase: plot(e), pay: .cash)
        XCTAssertEqual(s.action, .buyNow)
        XCTAssertTrue(s.actionTitle.hasPrefix("Buy for "))
    }

    func testAChoiceThatCannotWorkSaysWhy() throws {
        let e = try engine(cash: 0)
        let s = ContractDealSummary.make(e, purchase: plot(e), pay: .contract)
        XCTAssertFalse(s.canContinue)
        XCTAssertEqual(s.blocked, ContractRefusal.notEnoughCash.message)
        XCTAssertTrue(s.pays.allSatisfy { $0.blocked != nil })
    }

    func testSigningAPlotMakesTheAgreement() throws {
        var e = try engine()
        let outcome = try plot(e).sign(&e, pay: .contract).get()
        e.storeContractSignature(SignatureInk.spoken.encoded, contractID: outcome.contractID)
        let s = ContractAgreementSummary.make(e, contractID: outcome.contractID)
        XCTAssertTrue(s.found)
        XCTAssertEqual(s.title, "Land contract")
        XCTAssertEqual(s.headCaption, "Left to pay")
        XCTAssertEqual(s.headNote, "On time")
        XCTAssertEqual(s.tiles.map(\.label), ["Days left", "Paid", "Each day"])
        XCTAssertEqual(s.facts.map(\.label), ["Signed", "Contract price", "Deposit", "Seller"])
        XCTAssertFalse(s.signature.isEmpty)
        XCTAssertEqual(ContractListSummary.running(e).rows.map(\.id), [outcome.contractID])
    }

    func testPayExtraStaysInsideItsLimits() {
        let limits = ContractPayExtra.extra(daily: 640, remaining: 57_600, daysLeft: 90)
        XCTAssertEqual(limits.range, 640...57_600)
        XCTAssertEqual(limits.clamped(1), 640)
        XCTAssertEqual(limits.clamped(1_000_000), 57_600)
        XCTAssertEqual(limits.finishes(6_400), "Finishes in 80 days instead of 90.")
        XCTAssertEqual(limits.finishes(57_600), "Pays the contract off today.")
        let last = ContractPayExtra.extra(daily: 640, remaining: 100, daysLeft: 1)
        XCTAssertEqual(last.range, 100...100)
    }

    func testTheDailyAmountCannotGoBelowTheMinimum() {
        let limits = ContractPayExtra.daily(minimum: 640, remaining: 57_600, current: 900, daysLeft: 64)
        XCTAssertEqual(limits.lower, 640)
        XCTAssertEqual(limits.clamped(1), 640)
    }

    func testBuyingWhileFoundingSignsBeforeThereIsACompany() throws {
        var e = try engine()
        let city = e.state.player.cityID
        let plan = try XCTUnwrap(e.newCompanyPlan(tradeID: "cafe", cityID: city, size: 1))
        let option = try XCTUnwrap(plan.options.first)
        let purchase: ContractPurchase = .founding(FoundingOrder(tradeID: "cafe", cityID: city, size: 1, name: "Corner",
                                                                  pick: .init(listingIndex: option.index, buy: true)))
        let companies = e.state.companies.count
        let s = ContractDealSummary.make(e, purchase: purchase, pay: .contract)
        XCTAssertEqual(s.pays.map(\.title), ["Seller contract", "Bank mortgage"])
        XCTAssertTrue(s.canContinue)
        XCTAssertEqual(e.state.companies.count, companies)
        let outcome = try purchase.sign(&e, pay: .contract).get()
        XCTAssertEqual(e.state.companies.count, companies + 1)
        XCTAssertEqual(e.state.paymentContract(outcome.contractID)?.companyID, outcome.companyID)
    }

    func testALateContractShowsWhatIsFrozen() throws {
        var e = try engine()
        let outcome = try plot(e).sign(&e, pay: .contract).get()
        e.update { s, _, _ in
            guard var c = s.paymentContract(outcome.contractID) else { return }
            c.state = .late
            c.overdue = 4_480
            c.lateFees = 45
            c.missedSince = s.contractDay - 7
            s.storeContract(c)
        }
        let s = ContractAgreementSummary.make(e, contractID: outcome.contractID)
        XCTAssertTrue(s.isLate)
        XCTAssertEqual(s.headCaption, "Late by 7 days")
        XCTAssertEqual(s.owed, 4_525)
        XCTAssertEqual(s.lateRows.map(\.label), ["Missed payments", "Late fee"])
        XCTAssertEqual(s.frozen.count, 4)
        XCTAssertEqual(s.keeps, "The plot stays yours.")
        XCTAssertTrue(s.canCatchUp)
        XCTAssertFalse(ContractDealSummary.make(e, purchase: plot(e), pay: .contract).pays.first?.blocked == nil)
    }

    func testOneHomeIsSingular() {
        XCTAssertEqual(ContractWords.unit("homes", count: 1), "home")
        XCTAssertEqual(ContractWords.unit("homes", count: 2), "homes")
        XCTAssertEqual(ContractWords.unit("squareMetres", count: 1), "m\u{00B2}")
    }
}
