import XCTest
import GameCore
import Countries
import Businesses
import Simulation
@testable import Ledger

@MainActor
final class MissingMockupPartsTests: XCTestCase {
    func testTheRiskLineGrowsWeekByWeek() {
        let points = BreakRiskLine.points(0.02)
        XCTAssertEqual(points.count, BreakRiskLine.weeks + 1)
        XCTAssertEqual(points.first, 0)
        XCTAssertEqual(points, points.sorted())
        XCTAssertEqual(points[4], EquipmentMarket.breakChance(0.02, over: 4), accuracy: 1e-12)
    }

    func testOnlyEstimatedActionsCount() {
        let known = ManagerAction(id: 1, week: 1, kind: "hire", title: "A", amount: 0, reason: "", digested: false, weekly: 0, weeklyGain: 310)
        let cost = ManagerAction(id: 2, week: 1, kind: "service", title: "B", amount: 0, reason: "", digested: false, weekly: 0, weeklyGain: -60)
        let old = ManagerAction(id: 3, week: 1, kind: "ads", title: "C", amount: 0, reason: "", digested: false)
        XCTAssertEqual(ManagerGains.total([known, cost, old]), 250)
        XCTAssertNil(ManagerGains.total([old]))
    }

    func testStartWordsUseRealHours() {
        XCTAssertEqual(HireStart.text(weeklyHours: 38, opening: (8, 20)), "Starts today, 38 hours a week. Open from 8 to 20")
        XCTAssertEqual(HireStart.text(weeklyHours: 20, opening: nil), "Starts today, 20 hours a week")
        XCTAssertEqual(HireStart.text(weeklyHours: 40, opening: (0, 24)), "Starts today, 40 hours a week. Open day and night")
    }

    func testForecastWords() {
        XCTAssertEqual(StoreForecastWords.moneyBack(14), "You have your money back after 14 months.")
        XCTAssertEqual(StoreForecastWords.moneyBack(nil), "You do not have your money back within 24 months.")
    }

    func testTryItOnUsesTheTradeOrTheCompany() {
        XCTAssertEqual(OneNameSummary.short(trade: "Gym", company: "Highfield"), "the gym")
        XCTAssertEqual(OneNameSummary.short(trade: "Hotel (50 rooms)", company: "Sea View"), "the hotel")
        XCTAssertEqual(OneNameSummary.short(trade: "Courier and last-mile delivery", company: "Swift Courier"), "Swift Courier")
    }

    func testGoodsAreNamedShortly() {
        XCTAssertEqual(ItemSourceWords.goods(["flour"]), "Flour")
        XCTAssertEqual(ItemSourceWords.goods(["flour", "Sugar"]), "Flour and sugar")
        XCTAssertEqual(ItemSourceWords.goods(["flour", "Sugar", "Milk"]), "Flour, sugar and more")
    }
}
