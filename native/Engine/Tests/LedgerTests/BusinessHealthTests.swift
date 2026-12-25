import XCTest
import GameCore
@testable import Businesses
@testable import Simulation

final class BusinessHealthTests: XCTestCase {
    private func shop(months: Int, profit: Double, status: CompanyStatus = .open) throws -> (GameEngine, Int) {
        var e = try ScenarioTests.engine("UK", seed: 21)
        let id = ScenarioTests.start(&e, "cafe")
        e.update { s, _, _ in
            guard let i = s.companyIndex(id) else { return }
            s.companies[i].status = status
            s.companies[i].activityHistory = (0..<months).map { ActivityMonth(monthIndex: $0, revenue: 60_000, profit: profit) }
        }
        return (e, id)
    }

    private func node(_ e: GameEngine, _ id: Int) throws -> StructureNode {
        try XCTUnwrap(e.structureTree().first { $0.companyID == id })
    }

    func testANewBusinessThatLosesMoneyIsNeverShownGreen() throws {
        let (e, id) = try shop(months: 1, profit: -9_000)
        let green: [BusinessHealth] = [.thriving, .healthy, .fresh]
        XCTAssertFalse(green.contains(try node(e, id).health))
    }

    func testANewBusinessThatMakesMoneyIsShownNew() throws {
        let (e, id) = try shop(months: 1, profit: 9_000)
        XCTAssertEqual(try node(e, id).health, .fresh)
    }

    private func trade(_ e: inout GameEngine, _ plans: [Int: [(sales: Double, cost: Double, other: Double)]], cash: Double) {
        let data = e.data
        e.update { s, _, _ in
            for id in plans.keys {
                guard let i = s.companyIndex(id) else { continue }
                s.companies[i].status = .open
                s.companies[i].activityHistory = (0..<6).map { ActivityMonth(monthIndex: $0, revenue: 60_000, profit: 9_000) }
            }
            s.rest["cashwatch"] = nil
            CashWatch.weekly(&s, data: data)
            for week in 0..<8 {
                for (id, weeks) in plans.sorted(by: { $0.key < $1.key }) {
                    guard let i = s.companyIndex(id) else { continue }
                    var books = s.companies[i].activity
                    books.add("rev", weeks[week].sales)
                    books.add("cogs", weeks[week].cost)
                    books.add("oth", weeks[week].other)
                    s.companies[i].activity = books
                }
                s.week += 1
                CashWatch.weekly(&s, data: data)
            }
            s.cash = cash
        }
    }

    private func word(after weeks: [(sales: Double, cost: Double, other: Double)], cash: Double = 50_000_000) throws -> BusinessHealth {
        var (e, id) = try shop(months: 6, profit: 9_000)
        trade(&e, [id: weeks], cash: cash)
        return try node(e, id).health
    }

    private func steady(_ sales: Double, _ cost: Double, other: Double = 0) -> [(sales: Double, cost: Double, other: Double)] {
        Array(repeating: (sales, cost, other), count: 8)
    }

    func testAProfitableBusinessStaysHealthyWhenTheSharedAccountIsNearlyEmpty() throws {
        XCTAssertEqual(try word(after: steady(10_000, 8_000), cash: 1), .healthy)
        XCTAssertEqual(try word(after: steady(10_000, 8_000), cash: -5_000), .healthy)
    }

    func testTwoBusinessesOnOneAccountGetTheirOwnWords() throws {
        var (e, first) = try shop(months: 6, profit: 9_000)
        let second = ScenarioTests.start(&e, "cafe")
        trade(&e, [first: steady(10_000, 8_000), second: steady(10_000, 13_000)], cash: 1)
        XCTAssertEqual(try node(e, first).health, .healthy)
        XCTAssertEqual(try node(e, second).health, .struggling)
        let losing = e.companyHealth(try XCTUnwrap(e.state.company(second)))
        XCTAssertEqual(losing.healthReason, "It is losing money.")
    }

    func testANewBusinessStaysNewOrSettingUpWithoutCash() throws {
        var (e, id) = try shop(months: 1, profit: 9_000)
        e.update { s, _, _ in s.cash = 1 }
        XCTAssertEqual(try node(e, id).health, .fresh)
        let (waiting, other) = try shop(months: 0, profit: 0, status: .setup)
        XCTAssertEqual(try node(waiting, other).health, .setup)
    }

    func testLosingAndBreakingEvenAreNeverGreen() throws {
        XCTAssertEqual(try word(after: steady(10_000, 13_000)), .struggling)
        XCTAssertEqual(try word(after: steady(10_000, 10_500)), .tight)
        XCTAssertEqual(try word(after: steady(10_000, 10_000)), .tight)
        XCTAssertEqual(try word(after: steady(0, 2_000)), .struggling)
    }

    func testImprovingResultsReadBetter() throws {
        let recovering = Array(repeating: (sales: 10_000.0, cost: 14_000.0, other: 0.0), count: 4)
            + Array(repeating: (sales: 10_000.0, cost: 11_000.0, other: 0.0), count: 4)
        XCTAssertEqual(try word(after: recovering), .tight)
        let rising = Array(repeating: (sales: 10_000.0, cost: 8_500.0, other: 0.0), count: 4)
            + Array(repeating: (sales: 12_000.0, cost: 9_000.0, other: 0.0), count: 4)
        XCTAssertEqual(try word(after: rising), .thriving)
    }

    func testAOneOffPurchaseDoesNotChangeTheWordWhileThirtyDaysStayInProfit() throws {
        var weeks = steady(10_000, 8_000, other: 500)
        weeks[6].other = 9_000
        XCTAssertEqual(try word(after: weeks, cash: 1), .healthy)
    }

    func testAOneOffLargeEnoughToLoseTheThirtyDaysReadsTight() throws {
        var weeks = steady(10_000, 8_000, other: 500)
        weeks[6].other = 90_000
        XCTAssertEqual(try word(after: weeks, cash: 1), .tight)
    }

    private func monthWithAPurchase(profit: Double, spent: Double) throws -> BusinessHealth {
        var (e, id) = try shop(months: 6, profit: 9_000)
        e.update { s, _, _ in
            guard let i = s.companyIndex(id) else { return }
            var months = s.companies[i].activityHistory
            months[5].profit = profit
            months[5].categories = ["oth": spent]
            s.companies[i].activityHistory = months
            s.cash = 1
        }
        return try node(e, id).health
    }

    func testAOneOffPurchaseInTheMonthlyFiguresDoesNotChangeTheWordInProfit() throws {
        XCTAssertEqual(try monthWithAPurchase(profit: 1_000, spent: 8_000), .healthy)
    }

    private func reading(year: [(sales: Double, profit: Double)], recent: [(sales: Double, cost: Double, other: Double)]) throws -> CompanyHealth {
        var (e, id) = try shop(months: 6, profit: 9_000)
        trade(&e, [id: recent], cash: 1)
        e.update { s, _, _ in
            guard let i = s.companyIndex(id) else { return }
            s.companies[i].activityHistory = year.enumerated().map { ActivityMonth(monthIndex: $0.offset, revenue: $0.element.sales, profit: $0.element.profit) }
        }
        return e.companyHealth(try XCTUnwrap(e.state.company(id)))
    }

    private func lumpyYear(saleProfit: Double) -> [(sales: Double, profit: Double)] {
        (0..<12).map { $0 == 2 || $0 == 7 ? (sales: 400_000, profit: saleProfit) : (sales: 0, profit: -8_000) }
    }

    func testABusinessWithFewLargeSalesAndAProfitableYearIsAtWorstTight() throws {
        let developer = try reading(year: lumpyYear(saleProfit: 150_000), recent: steady(0, 2_000))
        XCTAssertEqual(developer.health, .tight)
        XCTAssertEqual(developer.healthReason, "No recent sales, but its year is profitable.")
    }

    func testASteadyBusinessThatTurnedLossMakingDoesNotHideBehindItsYear() throws {
        let year = Array(repeating: (sales: 60_000.0, profit: 20_000.0), count: 10)
            + Array(repeating: (sales: 40_000.0, profit: -10_000.0), count: 2)
        XCTAssertEqual(try reading(year: year, recent: steady(10_000, 14_000)).health, .struggling)
        XCTAssertEqual(try reading(year: year, recent: steady(0, 2_000)).health, .struggling)
    }

    func testFewLargeSalesWithALosingYearStaysStruggling() throws {
        XCTAssertEqual(try reading(year: lumpyYear(saleProfit: 20_000), recent: steady(0, 2_000)).health, .struggling)
    }

    func testTheLongViewNeedsSixMonths() throws {
        let short: [(sales: Double, profit: Double)] = [(500_000, 200_000), (0, -8_000), (0, -8_000), (0, -8_000), (0, -8_000)]
        XCTAssertEqual(try reading(year: short, recent: steady(0, 2_000)).health, .struggling)
        XCTAssertEqual(try reading(year: short + [(0, -8_000)], recent: steady(0, 2_000)).health, .tight)
    }

    func testCompetitorsUseTheSameSixWords() {
        XCTAssertEqual(BusinessHealth.competitor(fortune: 2, trouble: Competitors.troubleFortune), .thriving)
        XCTAssertEqual(BusinessHealth.competitor(fortune: 1, trouble: Competitors.troubleFortune), .healthy)
        XCTAssertEqual(BusinessHealth.competitor(fortune: 0.5, trouble: Competitors.troubleFortune), .tight)
        XCTAssertEqual(BusinessHealth.competitor(fortune: 0.1, trouble: Competitors.troubleFortune), .struggling)
        XCTAssertEqual(BusinessHealth.allCases.map(\.title), ["New", "Setting up", "Struggling", "Tight", "Healthy", "Thriving"])
    }

    func testServerWordsDecodeAndEncodeWithoutLosingTheColour() throws {
        let decoded = try JSONDecoder().decode([BusinessHealth].self, from: Data(#"["new","steady","growing","thriving","struggling","tight","healthy","setup"]"#.utf8))
        XCTAssertEqual(decoded, [.fresh, .healthy, .healthy, .thriving, .struggling, .tight, .healthy, .setup])
        let words = try BusinessHealth.allCases.map { String(decoding: try JSONEncoder().encode($0), as: UTF8.self) }
        XCTAssertEqual(words, ["\"new\"", "\"setup\"", "\"struggling\"", "\"tight\"", "\"healthy\"", "\"thriving\""])
        for health in BusinessHealth.allCases {
            let wire = try JSONEncoder().encode([health])
            XCTAssertEqual(try JSONDecoder().decode([BusinessHealth].self, from: wire), [health])
        }
    }
}
