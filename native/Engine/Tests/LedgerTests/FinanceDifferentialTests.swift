import XCTest
import GameCore
import Countries
import Finance
import Businesses
import Employees

final class FinanceDifferentialTests: XCTestCase {
    private func setup(_ name: String) throws -> (GameState, FinanceContext, TradeCatalog) {
        let url = try XCTUnwrap(Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Golden"))
        var s = try JSONDecoder().decode(GameState.self, from: Data(contentsOf: url))
        Golden.seedBills(&s, fromOldCompanies: try Golden.load(name)["cos"].array)
        s.adoptingGoldenEquipment()
        s.adoptingGoldenStaff()
        s.adoptingGoldenPremises()
        let cat = try TradeCatalog.bundled()
        return (s, FinanceContext(countries: try CountryBook.bundled(), trades: cat), cat)
    }

    func testNetWorthAndCompanyFiguresMatchOriginal() throws {
        for w in [3, 15] {
            let (s, ctx, cat) = try setup("save_cafe_week\(w)")
            let g = try Golden.load("nw_cafe_week\(w)")
            let coCash = try Golden.load("save_cafe_week\(w)")["cos"][0]["cash"].double
            XCTAssertGreaterThan(coCash, 0)
            let nw = Valuation.netWorth(s, trades: cat)
            XCTAssertEqual(nw.total, g["nw"]["total"].double - coCash, accuracy: 1, "week \(w) net worth: the old company's own cash is gone, nothing else changes")
            assertClose(nw.personal, g["nw"]["personal"].double, tol: 1e-9, "the account is the player's own money")
            XCTAssertEqual(nw.total, s.cash + nw.crypto + nw.funds + nw.companies + nw.luxury + nw.exchange + nw.heldInBids - nw.debt - nw.pendingTax, accuracy: 1e-6, "net worth is the one account plus assets minus debts")
            XCTAssertEqual(nw.personal, s.cash, accuracy: 1e-9, "the single account is the only cash")
            XCTAssertEqual(nw.companies, g["nw"]["cos"].double - coCash, accuracy: 1, "companies")
            assertClose(nw.debt, g["nw"]["debt"].double, tol: 1e-9)
            let co = s.companies[0]
            XCTAssertEqual(Valuation.companyValue(co, state: s, trades: cat), g["cv"].double - coCash, accuracy: 1, "company value")
            assertClose(CompanyFigures.assets(co, in: s), g["assets"].double - coCash, tol: 1e-9, "assets")
            assertClose(CompanyFigures.debts(co, bills: s.bills), g["debts"].double, tol: 1e-9, "debts")
            assertClose(CompanyFigures.assets(co, in: s), g["assets"].double - coCash, tol: 1e-9, "assets")
            assertClose(CompanyFigures.debts(co, bills: s.bills), g["debts"].double, tol: 1e-9, "debts")
            XCTAssertEqual(CompanyFigures.yearlyProfitEstimate(co, currentWeek: s.week), 0, accuracy: 1e-9, "profit figures start empty: an old company's books are not carried over")
            assertClose(CompanyFigures.fixedAssets(co, in: s), g["coAssets"].double, tol: 1e-9, "fixed assets")
            assertClose(CompanyFigures.equipmentBookValue(co, in: s), g["eqBook"].double, tol: 1e-9, "equipment")
            let country = ctx.country(of: co, s)
            let cover = LabourRules(country: country).leaveWeeks / 52 * 0.3
            let leaveCover = s.staff(of: co).filter { !$0.isOffSeason }.reduce(0.0) { $0 + $1.monthlyWage * 12 / 52 * country.payrollFactor(monthlyWage: $1.monthlyWage) * cover }
            XCTAssertGreaterThan(leaveCover, 0)
            assertClose(ctx.weeklyCost(co, s), g["weekCost"].double + leaveCover, tol: 1e-9, "week cost")
            assertClose(ctx.overdraftRoom(co, s), max(0, s.overdraftLimit), tol: 1e-9, "the only overdraft is the one on the account")
        }
    }

    func testLoanOffersAndRatesMatchOriginal() throws {
        for w in [3, 15] {
            let (s, ctx, cat) = try setup("save_cafe_week\(w)")
            let g = try Golden.load("nw_cafe_week\(w)")
            let nw = Valuation.netWorth(s, trades: cat).total
            let o = Banking.offer(kind: "cons", amount: 10000, state: s, netWorth: nw, context: ctx)
            let e = g["offer"]["cons"]
            let owed = s.loans.filter { $0.security == nil && $0.kind != "lomb" }.reduce(0) { $0 + $1.balance }
            let limit = max(0, Banking.yearlyIncome(s, context: ctx) * Banking.incomeMultiple - owed)
            assertClose(o.maximum, (limit / 1000).rounded(.down) * 1000, tol: 1e-12, "week \(w) unsecured limit is five times the yearly income")
            assertClose(o.margin, e["margin"].double, tol: 1e-12, "week \(w) cons margin")
            XCTAssertEqual(o.creditBand, e["band"].string)
            XCTAssertEqual(Banking.offer(kind: "mort", amount: 10000, state: s, netWorth: nw, context: ctx).maximum, 0, "the old mortgage kind is gone")
            assertClose(Banking.rate(of: s.loans[0], state: s), g["rate"].double, tol: 1e-12, "loan rate")
            assertClose(PersonalFinance.breakdown(s, context: ctx, netWorth: 0, ownedCompanyValue: 0).total, g["tax"].double, tol: 1e-9, "tax estimate")
        }
    }
}
