import XCTest
import GameCore
import Countries
import Finance
import Businesses
@testable import Simulation

final class IncomeTaxOnProfitTests: XCTestCase {
    func testProfitIsTaxedAtTheHomeRateAfterLossCarryInEveryCountry() throws {
        let codes = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 1).data.countries.countries.map { $0.code }
        XCTAssertEqual(codes.count, 23)
        for code in codes {
            var e = try GameEngine.newTestGame(countryCode: code, playerName: "T", seed: 11)
            let profit = 12_000_000.0, carry = 3_000_000.0
            e.update { s, _, ctx in
                Ledger.move(&s, 900_000_000, why: "Test funds")
                let home = ctx.homeCountry(s)
                XCTAssertGreaterThan(home.profitTax, 0.05, code); XCTAssertLessThan(home.profitTax, 0.5, code)
                s.rest[StateKey.taxLossLots] = LossCarry(lots: [.init(year: GameCalendar.year(week: s.week) - 1, amount: carry)]).json
                let used = min(carry, Taxes.lossOffsetLimit(profit: profit, in: home))
                let expected = (profit - used) * home.profitTax
                let cash0 = s.cash, paid0 = s.stats.taxPaid
                for _ in 0..<12 {
                    s.books.add("rev", profit / 12)
                    ProfitTax.withholdMonthly(&s, context: ctx)
                }
                XCTAssertEqual(ProfitTax.assess(s, context: ctx).tax, expected, accuracy: 1, "\(code) assessment")
                XCTAssertEqual(TaxBills.owed(s), expected, accuracy: 2, "\(code) tax added up during the year")
                XCTAssertEqual(s.cash, cash0, "\(code) nothing is taken by itself")
                XCTAssertEqual(s.stats.taxPaid, paid0, "\(code) not paid until the player pays")
                XCTAssertEqual(s.tax.withheld, expected, accuracy: 2, "\(code) withheld")
                XCTAssertTrue(s.bills.owed("tax", by: 0) == 0)
                let before = s.cash
                PersonalFinance.yearEnd(&s, context: ctx, netWorth: 0, ownedCompanyValue: 0)
                XCTAssertEqual(s.cash, before, accuracy: 2, "\(code) nothing more to settle")
                XCTAssertEqual(ProfitTax.carry(s).total, carry - used, accuracy: 1e-6, "\(code) loss used")
                XCTAssertEqual(s.tax.withheld, 0, "\(code) a new tax year starts clean")
            }
            XCTAssertTrue(Ledger.gaps(e.state).isEmpty, "\(code) ledger gaps")
        }
    }

    func testTaxPaidOnProfitSoFarIsRefundedWhenTheYearTurnsToALoss() throws {
        var e = try GameEngine.newTestGame(countryCode: "US", playerName: "T", seed: 12)
        e.update { s, _, ctx in
            Ledger.move(&s, 900_000_000, why: "Test funds")
            let cash0 = s.cash
            for m in 0..<12 {
                if m < 6 { s.books.add("rev", 2_000_000) } else { s.books.add("oth", 4_000_000) }
                ProfitTax.withholdMonthly(&s, context: ctx)
                if m == 5 {
                    XCTAssertGreaterThan(TaxBills.owed(s), 0, "tax is owed on the profit so far")
                    XCTAssertEqual(TaxBills.pay(&s, amount: TaxBills.owed(s)), .paid(cash0 - s.cash))
                    XCTAssertLessThan(s.cash, cash0)
                }
            }
            XCTAssertEqual(ProfitTax.assess(s, context: ctx).tax, 0, accuracy: 0.001)
            PersonalFinance.yearEnd(&s, context: ctx, netWorth: 0, ownedCompanyValue: 0)
            XCTAssertEqual(s.cash, cash0, accuracy: 2, "everything paid came back")
            XCTAssertEqual(ProfitTax.carry(s).total, 12_000_000, accuracy: 1, "the year's loss is carried forward")
        }
    }

    func testALossInOneBusinessIsSetAgainstTheProfitOfAnother() throws {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 13)
        e.update { s, _, ctx in
            Ledger.move(&s, 900_000_000, why: "Test funds")
            s.books.add("rev", 10_000_000)
            s.books.add("oth", 4_000_000)
            let rate = ctx.homeCountry(s).profitTax
            XCTAssertEqual(ProfitTax.assess(s, context: ctx).tax, 6_000_000 * rate, accuracy: 1, "the player is taxed on the net profit")
        }
    }
}
