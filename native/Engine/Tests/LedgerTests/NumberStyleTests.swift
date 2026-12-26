import XCTest
import GameCore
import Countries

final class NumberStyleTests: XCTestCase {
    private func currency(_ code: String) throws -> Currency {
        let country: Country = try XCTUnwrap(try CountryBook.bundled().countries.first { $0.code == code })
        return Currency(country: country, rates: ExchangeRates())
    }

    override func setUp() { NumberStyle.home = .english }

    func testGroupingKeepsTheMinusSign() {
        XCTAssertEqual(NumberStyle.english.grouped(-23), "\u{2212}23")
        XCTAssertEqual(NumberStyle.english.grouped(-0.2), "0")
        XCTAssertEqual(NumberStyle.english.grouped(1234), "1,234")
    }

    func testAmountUsesTheSymbolAndGroupsWithNoCurrencyCode() throws {
        let c: Currency = try currency("UK")
        let text: String = c.amount(1240 * c.rate)
        XCTAssertEqual(text, c.country.currencySymbol + "1,240")
        XCTAssertFalse(text.contains("GBP"))
        XCTAssertEqual(c.amount(-1240 * c.rate), "\u{2212}" + c.country.currencySymbol + "1,240")
    }

    func testSignAppearsOnlyOnTheChangeVariants() throws {
        let c: Currency = try currency("UK")
        let up: Double = 1240 * c.rate
        XCTAssertFalse(c.amount(up).contains("+"))
        XCTAssertFalse(c.compact(up).contains("+"))
        XCTAssertEqual(c.change(up), "+" + c.country.currencySymbol + "1,240")
        XCTAssertEqual(c.change(-up), "\u{2212}" + c.country.currencySymbol + "1,240")
        XCTAssertEqual(c.change(0), c.country.currencySymbol + "0")
        XCTAssertEqual(c.change(up, compact: true), "+" + c.country.currencySymbol + "1.2k")
        XCTAssertFalse(Figures.percent(0.12).contains("+"))
        XCTAssertEqual(Figures.percentChange(0.12), "+12%")
        XCTAssertEqual(Figures.percentChange(-0.12), "\u{2212}12%")
        XCTAssertEqual(Figures.percentChange(0), "0%")
    }

    func testCompactOnlyShortensFromOneThousand() throws {
        let c: Currency = try currency("UK")
        let sy: String = c.country.currencySymbol
        func local(_ v: Double) -> Double { v * c.rate }
        XCTAssertEqual(c.compact(local(999)), sy + "999")
        XCTAssertEqual(c.compact(local(0)), sy + "0")
        XCTAssertEqual(c.compact(local(1000)), sy + "1k")
        XCTAssertEqual(c.compact(local(1240)), sy + "1.2k")
        XCTAssertEqual(c.compact(local(12_400)), sy + "12.4k")
        XCTAssertEqual(c.compact(local(1_240_000)), sy + "1.2M")
        XCTAssertEqual(c.compact(local(2_500_000_000)), sy + "2.5bn")
        XCTAssertEqual(c.amount(local(1240)), sy + "1,240")
    }

    func testTheSameValueFormatsTheSameWayOnEveryVariant() throws {
        let c: Currency = try currency("UK")
        for v in [5.0, 99, 1240, 56_000, 1_500_000] {
            let local: Double = v * c.rate
            XCTAssertEqual(String(c.change(local).dropFirst()), c.amount(local))
            XCTAssertEqual(c.compact(local), c.change(local, compact: true).replacingOccurrences(of: "+", with: ""))
            XCTAssertEqual(c.amount(local), c.amount(local))
        }
    }

    func testPercentNeverSpellsOutTheWordAndTrimsZeros() {
        XCTAssertEqual(Figures.percent(0.12), "12%")
        XCTAssertEqual(Figures.percent(0.12, decimals: 0), "12%")
        XCTAssertEqual(Figures.percent(0.125, decimals: 1), "12.5%")
        XCTAssertEqual(Figures.percent(0.05, decimals: 1), "5%")
        XCTAssertEqual(Figures.percent(0.0035), "0.35%")
        XCTAssertEqual(Figures.percentPoints(12), "12%")
        for f in [0.0, 0.004, 0.12, 0.5, 1.0, 2.5] {
            XCTAssertFalse(Figures.percent(f).lowercased().contains("percent"))
            XCTAssertFalse(Figures.percentChange(f).lowercased().contains("percent"))
        }
    }

    func testContinentalHomeUsesItsDecimalAndGap() {
        NumberStyle.home = .continental
        XCTAssertEqual(Figures.percent(0.125, decimals: 1), "12,5\u{00A0}%")
        XCTAssertEqual(Figures.percentChange(0.125, decimals: 1), "+12,5\u{00A0}%")
    }
}
