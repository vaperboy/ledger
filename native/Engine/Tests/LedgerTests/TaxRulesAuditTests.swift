import XCTest
import GameCore
import Countries
import Employees
import Finance
import Businesses
@testable import Investments
@testable import Simulation

final class TaxRulesAuditTests: XCTestCase {
    private func book() throws -> CountryBook { try CountryBook.bundled() }

    func testIncomeBracketsNeverFallInAnyCountry() throws {
        for c in try book().countries {
            var last = -1.0, lastRate = -1.0
            for b in c.income.brackets {
                XCTAssertGreaterThan(b.from, last - 1e-9, "\(c.code) thresholds rise")
                XCTAssertGreaterThanOrEqual(b.rate, lastRate - 1e-12, "\(c.code) marginal rate falls at \(b.from)")
                last = b.from; lastRate = b.rate
            }
        }
        let br = try book().countries.first { $0.code == "BR" }!
        XCTAssertEqual(br.income.brackets.map { $0.rate }, [0, 0.075, 0.15, 0.225, 0.275])
        XCTAssertEqual(br.income.brackets[1].from, 60000 * br.fx, accuracy: 1e-6, "exempt up to BRL 5,000 a month")
    }

    func testCapitalGainsAndInterestHaveTheirOwnRates() throws {
        let b = try book()
        func c(_ code: String) -> Country { b.countries.first { $0.code == code }! }
        XCTAssertEqual(c("CH").capitalGainsTax, 0)
        XCTAssertEqual(c("SG").capitalGainsTax, 0)
        XCTAssertEqual(c("DE").capitalGainsTax, 0.26375, accuracy: 1e-12)
        XCTAssertEqual(c("DE").savingsInterestTax, 0.26375, accuracy: 1e-12)
        XCTAssertEqual(c("UK").capitalGainsTax, 0.24, accuracy: 1e-12)
        XCTAssertEqual(c("UK").dividendTax, 0.3575, accuracy: 1e-12)
        XCTAssertEqual(c("FR").capitalGainsTax, 0.314, accuracy: 1e-12)
        XCTAssertEqual(c("US").capitalGainsTax, 0.15, accuracy: 1e-12)
        XCTAssertEqual(c("IE").capitalGainsTax, 0.33, accuracy: 1e-12)
        XCTAssertEqual(c("NO").savingsInterestTax, 0.22, accuracy: 1e-12)
        XCTAssertNotEqual(c("UK").capitalGainsTax, c("UK").dividendTax)
        for code in ["CH", "UK", "US", "DE", "KR"] {
            var e = try GameEngine.newTestGame(countryCode: code, playerName: "T", seed: 5)
            e.update { s, data, ctx in
                let k = data.countries.resolve(code, orHome: code)
                s.tax = PersonalTaxYear(raw: ["ytd": 0, "paid": 0, "wage": 0, "div": 0, "ytdDiv": 0, "withheld": 0, "gain": 0, "int": 0, "shield": 0])
                s.tax.gains = 2_000_000; s.tax.interest = 100_000
                Ledger.move(&s, 100_000_000, why: "Test funds")
                let before = s.cash
                PersonalFinance.yearEnd(&s, context: ctx, netWorth: 0, ownedCompanyValue: 0)
                XCTAssertEqual(s.cash, before, code)
                XCTAssertEqual(TaxBills.owed(s), 2_000_000 * k.capitalGainsTax + 100_000 * k.savingsInterestTax, accuracy: 3, code)
            }
        }
    }

    func testLossLimitsAndExpiry() throws {
        let b = try book()
        func c(_ code: String) -> Country { b.countries.first { $0.code == code }! }
        let de = c("DE"), us = c("US"), fr = c("FR"), no = c("NO")
        let m = 1_000_000 * de.fx
        XCTAssertEqual(Taxes.lossOffsetLimit(profit: 10 * m, in: de), m + 0.6 * 9 * m, accuracy: 1e-6, "DE: 1M + 60% above")
        XCTAssertEqual(Taxes.lossOffsetLimit(profit: 0.5 * m, in: de), 0.5 * m, accuracy: 1e-6)
        XCTAssertEqual(Taxes.lossOffsetLimit(profit: 10 * m, in: fr), m + 0.5 * 9 * m, accuracy: 1e-6, "FR: 1M + 50% above")
        XCTAssertEqual(Taxes.lossOffsetLimit(profit: 10_000_000, in: us), 8_000_000, accuracy: 1e-6, "US: 80% of taxable income")
        XCTAssertEqual(Taxes.lossOffsetLimit(profit: 10_000_000, in: no), 10_000_000, "NO: no cap")
        XCTAssertEqual(c("JP").lossYears, 10); XCTAssertEqual(c("MX").lossYears, 10); XCTAssertEqual(c("CA").lossYears, 20)
        XCTAssertEqual(no.lossYears, 0)

        let jp = c("JP")
        var early = LossCarry(lots: [.init(year: 1, amount: 100), .init(year: 5, amount: 200)])
        early.roll(used: 0, newLoss: 0, year: 10, in: jp)
        XCTAssertEqual(early.total, 300, accuracy: 1e-9, "the year-1 loss can still be used in year 10")
        early.roll(used: 0, newLoss: 0, year: 11, in: jp)
        XCTAssertEqual(early.total, 200, accuracy: 1e-9, "the year-1 loss lapsed after ten years")
        var kept = LossCarry(lots: [.init(year: 1, amount: 300)])
        kept.roll(used: 0, newLoss: 0, year: 40, in: no)
        XCTAssertEqual(kept.total, 300, accuracy: 1e-9, "NO: losses never lapse")
        var grown = LossCarry(lots: [.init(year: 1, amount: 300)])
        grown.roll(used: 0, newLoss: 50, year: 3, in: no)
        XCTAssertEqual(grown.total, 350, accuracy: 1e-9)
        XCTAssertEqual(grown.lots.count, 2)
        var used = LossCarry(lots: [.init(year: 2, amount: 100), .init(year: 1, amount: 100)])
        used.roll(used: 150, newLoss: 0, year: 3, in: no)
        XCTAssertEqual(used.lots, [.init(year: 2, amount: 50)], "the oldest loss is used first")
        XCTAssertEqual(LossCarry(json: used.json), used)
    }

    func testStatutorySickPayByCountry() throws {
        func rules(_ code: String) -> LabourRules { LabourRules(code: code) }
        let w = 10_000.0
        XCTAssertEqual(rules("DE").employerSickPay(weeklyWage: w), w, accuracy: 1e-9, "DE: six weeks at 100% by the employer")
        XCTAssertEqual(rules("US").employerSickPay(weeklyWage: w), 0, "US: no federal sick pay")
        XCTAssertEqual(rules("JP").employerSickPay(weeklyWage: w), 0, "JP: health insurance, not the employer")
        XCTAssertEqual(rules("FR").employerSickPay(weeklyWage: w), w * 0.4 * 2 / 5, accuracy: 1e-9, "FR: three waiting days, then the employer's top-up")
        XCTAssertEqual(rules("SE").employerSickPay(weeklyWage: w), w * 0.8 * 4 / 5, accuracy: 1e-9, "SE: 80% after the qualifying day")
        XCTAssertEqual(rules("ES").employerSickPay(weeklyWage: w), w * 0.6 * 2 / 5, accuracy: 1e-9, "ES: nothing for three days, then 60%")
        XCTAssertEqual(rules("LT").employerSickPay(weeklyWage: w), w * 0.6206 * 2 / 5, accuracy: 1e-9, "LT: the employer pays the first two days")
        XCTAssertEqual(rules("UK").employerSickPay(weeklyWage: w, rate: 1), 123.25, accuracy: 1e-9, "UK: SSP flat weekly rate from 6 April 2026")
        XCTAssertEqual(rules("UK").employerSickPay(weeklyWage: 100, rate: 1), 80, accuracy: 1e-9, "UK: 80% of earnings when that is lower")
        XCTAssertEqual(rules("IE").employerSickPay(weeklyWage: w, rate: 1), 550, accuracy: 1e-9, "IE: 70% up to EUR 110 a day")
        XCTAssertEqual(rules("NL").employerSickPay(weeklyWage: w), w * 0.7, accuracy: 1e-9)
    }

    func testSickWeekCostsWhatTheLawSaysInThePayroll() throws {
        for code in ["UK", "DE", "FR", "US", "JP", "SE"] {
            var e = try GameEngine.newTestGame(countryCode: code, playerName: "T", seed: 6)
            e.update { s, _, _ in Ledger.move(&s, 900_000_000, why: "Test funds") }
            guard case .success(let id) = e.startCompany(tradeID: "cafe", cityID: e.state.player.cityID) else { XCTFail(code); continue }
            e.update { s, data, _ in
                let i = s.companyIndex(id)!
                s.companies[i].status = .open
                s[staffAt: i] = [StaffMember(raw: ["id": 9001, "role": "waiter", "wage": 1_000_000, "w0": 0])]
                s.clearManager(ofBusiness: s.companies[i].id)
                let bd = data.catalog[s.companies[i].type]!
                let country = data.countries.resolve(code, orHome: code)
                let labour = LabourRules(country: country)
                let weekly = 1_000_000.0 * 12 / 52
                _ = CompanyCosts.wages(&s, companyIndex: i, bd, data: data)
                let healthy = s.companies[i].lastWages
                XCTAssertEqual(healthy, weekly * (1 + labour.leaveWeeks / 52 * 0.3) * country.employerCostFactor, accuracy: 1e-6, "\(code) healthy week")
                s[staffAt: i][0].sickUntilWeek = s.week
                _ = CompanyCosts.wages(&s, companyIndex: i, bd, data: data)
                let sick = s.companies[i].lastWages
                let paid = labour.employerSickPay(weeklyWage: weekly, rate: country.fx, capScale: World(state: s, data: data).inflationIndex)
                XCTAssertEqual(sick, paid * country.employerCostFactor, accuracy: 1e-6, "\(code) sick week")
                switch code {
                case "DE": XCTAssertEqual(sick, weekly * country.employerCostFactor, accuracy: 1e-6)
                case "US", "JP": XCTAssertEqual(sick, 0)
                case "UK": XCTAssertEqual(paid, 123.25 * country.fx * World(state: s, data: data).inflationIndex, accuracy: 1e-6)
                default: XCTAssertLessThan(sick, healthy)
                }
            }
        }
    }

    func testBrokerMinimumsScaleWithThePriceLevel() throws {
        let b = try book()
        let ch = b.countries.first { $0.code == "CH" }!, ke = b.countries.first { $0.code == "MX" }!
        for c in [ch, ke] {
            let cur = Currency(country: c, rates: ExchangeRates())
            XCTAssertEqual(Brokerage.minimumPurchase(cur), cur.scaledPrice(100))
            XCTAssertEqual(Brokerage.brokerFee(1, currency: cur), cur.scaledPrice(29))
        }
        XCTAssertNotEqual(Brokerage.minimumPurchase(Currency(country: ch, rates: ExchangeRates())), Brokerage.minimumPurchase(Currency(country: ke, rates: ExchangeRates())))
        XCTAssertEqual(Brokerage.minimumPurchase(nil), 100)
        XCTAssertEqual(Brokerage.brokerFee(1), 29)
        var e = try GameEngine.newTestGame(countryCode: "CH", playerName: "T", seed: 8)
        e.update { s, _, _ in
            let cur = Currency(country: ch, rates: ExchangeRates(drift: s.exchangeRates.values))
            let min = Brokerage.minimumPurchase(cur)
            XCTAssertEqual(Brokerage.buy(&s, .fund, "idx", amount: min - 1, currency: cur), .tooSmall)
        }
    }
}
