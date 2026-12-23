import XCTest
import Foundation
import GameCore
import Countries
import Finance
@testable import Property
import Events
@testable import Businesses
@testable import Simulation

extension GameEngine {
    mutating func payOpenClaims() {
        update { s, _, _ in
            let week = s.week, day = s.day
            s.week += Claims.longestWait / 7
            Claims.runDay(&s)
            s.week = week
            s.day = day
        }
    }
}

final class InsuranceClaimsTests: XCTestCase {
    private func shop(seed: Int = 11) throws -> (GameEngine, Int) {
        var e = try GameEngine.newTestGame(countryCode: "US", playerName: "Claims", seed: seed)
        var id = 0
        e.update { s, data, ctx in
            Ledger.move(&s, 5_000_000, why: "Test funds")
            if case .success(let i) = CompanySetup.create(&s, tradeID: "cafe", cityID: s.player.cityID, data: data, context: ctx) { id = i }
            Payments.injectCash(&s, companyID: id, amount: 1_000_000)
            _ = CompanySetup.quickSetup(&s, companyID: id, data: data)
            if let i = s.companyIndex(id) { s.companies[i].status = .open; s.companies[i].inventory = 1_000_000 }
        }
        return (e, id)
    }

    private func settleStock(_ e: inout GameEngine, _ id: Int, _ amount: Double) {
        e.update { s, data, _ in StockInsurance.settle(&s, companyID: id, amount: amount, data: data) }
    }

    private func pass(_ e: inout GameEngine, days: Int) {
        for _ in 0..<days {
            e.update { s, _, _ in
                if s.day < 6 { s.day += 1 } else { s.week += 1; s.day = 0 }
                Claims.runDay(&s)
            }
        }
    }

    func testAnInsuredLossBecomesAClaimThatMovesThroughItsStagesAndThenPays() throws {
        var (e, id) = try shop()
        XCTAssertEqual(e.toggleInsurancePolicy(companyID: id, product: StockInsurance.product), .done)
        let cash = e.state.cash
        settleStock(&e, id, 200_000)
        XCTAssertEqual(e.state.cash, cash, accuracy: 0.01)
        let claim = try XCTUnwrap(e.insuranceClaims().first)
        XCTAssertEqual(claim.damage, 200_000, accuracy: 0.01)
        XCTAssertEqual(claim.damage - claim.approved, claim.yourPart, accuracy: 0.01)
        XCTAssertGreaterThan(claim.yourPart, 0)
        XCTAssertEqual(claim.stage(on: e.today), .reported)
        let wait = claim.due - claim.filed
        XCTAssertGreaterThanOrEqual(wait, 7)
        XCTAssertLessThanOrEqual(wait, 14)
        pass(&e, days: claim.checkedDay - claim.filed)
        XCTAssertEqual(e.insuranceClaims()[0].stage(on: e.today), .checked)
        pass(&e, days: claim.approvedDay - claim.checkedDay)
        XCTAssertEqual(e.insuranceClaims()[0].stage(on: e.today), .approved)
        XCTAssertEqual(e.state.cash, cash, accuracy: 0.01)
        pass(&e, days: claim.due - claim.approvedDay)
        XCTAssertEqual(e.insuranceClaims()[0].stage(on: e.today), .paid)
        XCTAssertEqual(e.state.cash, cash + claim.approved, accuracy: 0.51)
        pass(&e, days: 30)
        XCTAssertEqual(e.state.cash, cash + claim.approved, accuracy: 0.51)
        XCTAssertEqual(e.claimsPaidThisYear(), claim.approved, accuracy: 0.51)
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty, "\(Ledger.gaps(e.state))")
    }

    func testABetterInsurerIsFaster() {
        XCTAssertEqual(Claims.waitDays(reliability: 0.99), 7)
        XCTAssertEqual(Claims.waitDays(reliability: 0.7), 14)
        XCTAssertLessThan(Claims.waitDays(reliability: 0.95), Claims.waitDays(reliability: 0.8))
    }

    func testAPayoutNeverExceedsTheInsuredAmount() throws {
        var (e, id) = try shop()
        e.update { s, _, _ in
            _ = Claims.file(&s, ClaimDraft(companyID: id, product: "prop", title: "Fire", place: "Test", damage: 900_000, approved: 850_000, insured: 500_000, reliability: 0.95))
        }
        XCTAssertEqual(e.insuranceClaims()[0].approved, 500_000, accuracy: 0.01)
    }

    func testEveryPolicyHasAnInsuredAmountFromRealValues() throws {
        var (e, id) = try shop()
        let rows = try XCTUnwrap(e.coverageOverview(companyID: id)).policies
        XCTAssertTrue(rows.allSatisfy { $0.insuredAmount > 0 })
        XCTAssertEqual(try XCTUnwrap(rows.first { $0.id == StockInsurance.product }).insuredAmount, 1_000_000, accuracy: 0.01)
        e.update { s, _, _ in s.companies[s.companyIndex(id)!].inventory = 2_000_000 }
        let after = try XCTUnwrap(e.coverageOverview(companyID: id)).policies
        XCTAssertEqual(try XCTUnwrap(after.first { $0.id == StockInsurance.product }).insuredAmount, 2_000_000, accuracy: 0.01)
    }

    func testInForceSinceIsTheDayItWasBoughtNotToday() throws {
        var (e, id) = try shop()
        XCTAssertEqual(e.toggleInsurancePolicy(companyID: id, product: "liab"), .done)
        let bought = e.today
        e.update { s, _, _ in s.week += 9 }
        let row = try XCTUnwrap(e.coverageOverview(companyID: id)?.policies.first { $0.id == "liab" })
        XCTAssertEqual(row.sinceDay, bought)
        XCTAssertEqual(row.renewalDay, bought + 364)
    }

    func testAnOldSavePolicyHasNoStartDateAndGetsARenewalDate() throws {
        var (e, id) = try shop()
        e.update { s, _, _ in s.companies[s.companyIndex(id)!].set(CompanyKey.insurance, .object(["liab": 1])) }
        e.settlePolicyDates()
        let row = try XCTUnwrap(e.coverageOverview(companyID: id)?.policies.first { $0.id == "liab" })
        XCTAssertNil(row.sinceDay)
        XCTAssertEqual(row.renewalDay, e.today + 364)
    }

    func testRenewalSendsOneNoteOnlyWhenThePriceMovedNoticeably() throws {
        var (e, id) = try shop()
        XCTAssertEqual(e.toggleInsurancePolicy(companyID: id, product: StockInsurance.product), .done)
        e.settlePolicyDates()
        func notes() -> Int { e.state.messages.filter { $0.title.contains("renewed") }.count }
        e.update { s, _, _ in s.week += 52 }
        e.settlePolicyDates()
        XCTAssertEqual(notes(), 0)
        e.update { s, _, _ in s.week += 52; s.companies[s.companyIndex(id)!].inventory = 2_000_000 }
        e.settlePolicyDates()
        e.settlePolicyDates()
        XCTAssertEqual(notes(), 1)
        let row = try XCTUnwrap(e.coverageOverview(companyID: id)?.policies.first { $0.id == StockInsurance.product })
        XCTAssertGreaterThan(try XCTUnwrap(row.renewalDay), e.today)
    }

    func testTheInsurerPaysEarlyWhenTheWaitWouldLeaveTheAccountBelowZero() throws {
        var (e, id) = try shop()
        XCTAssertEqual(e.toggleInsurancePolicy(companyID: id, product: StockInsurance.product), .done)
        settleStock(&e, id, 300_000)
        let approved = e.insuranceClaims()[0].approved
        e.update { s, _, _ in Ledger.move(&s, -(s.cash + 40_000), why: "Test spend") }
        pass(&e, days: 1)
        XCTAssertEqual(e.state.cash, 0, accuracy: 1)
        XCTAssertEqual(e.insuranceClaims()[0].advanced, 40_000, accuracy: 1)
        pass(&e, days: 20)
        XCTAssertEqual(e.state.cash, approved - 40_000, accuracy: 1)
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
    }

    func testAStormOnASmallShopWithNoSpareCashDoesNotStartItsDebtClock() throws {
        var (e, id) = try shop()
        XCTAssertEqual(e.toggleInsurancePolicy(companyID: id, product: "prop"), .done)
        e.update { s, data, _ in
            Ledger.move(&s, -(s.cash - 60_000), why: "Test spend")
            WeatherEvents.loss(&s, companyID: id, amount: 60_000, data: data)
        }
        XCTAssertEqual(e.insuranceClaims().count, 1)
        for _ in 0..<15 {
            _ = e.nextDay()
            XCTAssertFalse(e.state.isGameOver)
        }
        XCTAssertEqual(e.insuranceClaims()[0].stage(on: e.today), .paid)
    }

    func testAnInsuredBuildingFiresAClaimInsteadOfPayingAtOnce() throws {
        var (e, _) = try shop()
        let plot = Plot(id: 1, country: "US", city: "x", district: "Harbour", sizeM2: 600, price: 200_000)
        let hotel = Building(id: 4, owner: .player("me"), kind: .hotel, plot: plot, floors: 4, buildCost: 2_000_000, insured: true)
        let cash = e.state.cash
        let books = e.state.books.week["oth"] ?? 0
        e.update { s, _, _ in
            let (_, effects) = PropertyInsurance.apply(PropertyDamage(kind: .fire, share: 0.3), to: hotel, value: 2_000_000)
            BuildEffects.apply(effects, to: &s, name: "the hotel in Harbour", building: hotel, value: 2_000_000)
        }
        XCTAssertEqual(cash - e.state.cash, 600_000, accuracy: 1)
        let claim = try XCTUnwrap(e.insuranceClaims().first)
        XCTAssertEqual(claim.approved, 500_000, accuracy: 1)
        pass(&e, days: 14)
        XCTAssertEqual(cash - e.state.cash, 100_000, accuracy: 1)
        XCTAssertEqual((e.state.books.week["oth"] ?? 0) - books, 100_000, accuracy: 1)
    }

    func testClaimsSurviveASave() throws {
        var (e, id) = try shop()
        XCTAssertEqual(e.toggleInsurancePolicy(companyID: id, product: StockInsurance.product), .done)
        settleStock(&e, id, 200_000)
        let data = try JSONEncoder().encode(e.state)
        let back = try JSONDecoder().decode(GameState.self, from: data)
        XCTAssertEqual(Claims.all(back), e.insuranceClaims())
    }
}
