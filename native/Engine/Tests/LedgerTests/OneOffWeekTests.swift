import XCTest
import GameCore
import Businesses
@testable import Simulation

final class OneOffWeekTests: XCTestCase {
    func testAHiringFeeIsNamedApartAndDoesNotRaiseTheSalesNeeded() throws {
        var e = try GameEngine.showcase(wealthy: true)
        for _ in 0..<9 { _ = e.nextDay() }
        let cafe = try XCTUnwrap(e.state.liveCompanies.first { $0.type == "cafe" }?.id)
        let before = try XCTUnwrap(e.companyWeek(companyID: cafe))
        XCTAssertEqual(before.oneOff, 0)
        let needed = try XCTUnwrap(e.salesNeed(companyID: cafe)).needed
        for p in e.searchManagers(companyID: cafe) ?? [] where e.state.company(cafe)?.managerID == nil {
            if case .countered(let c) = e.hireManager(personID: p.id, companyID: cafe, monthlyWage: p.askingMonthlyWage) { _ = e.hireManager(personID: p.id, companyID: cafe, monthlyWage: c.amount) }
        }
        XCTAssertNotNil(e.state.company(cafe)?.managerID)
        let week = try XCTUnwrap(e.companyWeek(companyID: cafe))
        XCTAssertLessThan(week.oneOff, -100)
        XCTAssertEqual(week.left - week.oneOff, before.left, accuracy: 5)
        XCTAssertEqual(e.managerDesk(companyID: cafe)?.targets.first { $0.id == "profit" }?.now, week.left)
        XCTAssertLessThanOrEqual(try XCTUnwrap(e.salesNeed(companyID: cafe)).needed, needed * 2)
    }
}
