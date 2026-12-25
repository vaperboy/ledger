import XCTest
import GameCore
import Businesses
@testable import Simulation

final class HomeWordsTests: XCTestCase {
    private func play(_ e: inout GameEngine) -> DayReport {
        let before = e
        let out = e.nextDay()
        return e.dayReportKept(from: before, fresh: out.newMessages)
    }

    func testHomeAndTheReportCountTheDayBeforeInTheSameWay() throws {
        var e = try GameEngine.newGame(countryCode: "UK", playerName: "Tester", seed: 7, story: .fresh, tradeID: "cafe")
        let first = play(&e)
        XCTAssertNil(first.dayBefore)
        XCTAssertNil(e.dayBefore)
        let second = play(&e)
        let before = try XCTUnwrap(second.dayBefore)
        XCTAssertEqual(before, e.dayBefore)
        XCTAssertEqual(before.profit, first.profit, accuracy: 0.001)
        XCTAssertEqual(before.change, second.profit - first.profit, accuracy: 0.001)
        XCTAssertEqual(second.weekdayDate.hasPrefix(before.weekday), false)
        XCTAssertEqual(second.recentDays.last?.profit, second.profit)
    }

    func testADayThatWasNotReportedIsNotCalledTheDayBefore() throws {
        var e = try GameEngine.newGame(countryCode: "UK", playerName: "Tester", seed: 7, story: .fresh, tradeID: "cafe")
        _ = play(&e)
        _ = e.nextDay()
        let third = play(&e)
        XCTAssertNil(third.dayBefore)
    }

    func testTheWeekHeadlineNamesTheCompanyThatMadeIt() {
        let two: [(name: String, profit: Double)] = [("A", -100), ("B", 20)]
        XCTAssertEqual(HomeDayWords.weekHeadline(total: -80, companies: two), "A hard week for A")
        XCTAssertEqual(HomeDayWords.weekHeadline(total: 80, companies: two), "A good week for B")
        XCTAssertEqual(HomeDayWords.weekHeadline(total: 0, companies: two), "A quiet week")
        XCTAssertEqual(HomeDayWords.weekHeadline(total: 0, companies: []), "Start your first business")
    }

    func testTheMoodAndResultsWords() {
        XCTAssertEqual(HomeDayWords.dayMood(profit: -100, before: -900), "A small loss.")
        XCTAssertEqual(HomeDayWords.dayMood(profit: -100, before: 50), "A loss.")
        XCTAssertEqual(HomeDayWords.dayMood(profit: 100, before: nil), "A profit.")
        let days = [DayProfit(weekday: "Wednesday", profit: -500), DayProfit(weekday: "Thursday", profit: -200)]
        XCTAssertEqual(HomeDayWords.resultsHeadline(days), "Smaller losses since Wednesday")
    }

    func testTheWeatherAndTheTouristsMakeOneNumber() {
        XCTAssertEqual(WeatherEvents.customers(weather: 1.08, tourists: 0.9), 0.972, accuracy: 0.001)
    }
}
