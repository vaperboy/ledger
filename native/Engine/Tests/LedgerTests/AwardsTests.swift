import XCTest
import GameCore
import Countries
@testable import Businesses
@testable import Events
@testable import Simulation

final class AwardsTests: XCTestCase {
    private func yearEndWeek() -> Int {
        (60..<200).first { GameCalendar.isYearEnd(week: $0) } ?? 0
    }

    func testATopTenCompanyAlwaysWinsBusinessOfTheYear() throws {
        for seed in 1...20 {
            var e = try ScenarioTests.engine(seed: seed)
            let id = ScenarioTests.start(&e, "cafe")
            let week = yearEndWeek()
            e.update { s, _, _ in
                s.week = week
                if let i = s.companyIndex(id) { s.companies[i].lastWeek.raw["rev"] = 1e12; s.companies[i].status = .open }
            }
            XCTAssertLessThanOrEqual(try XCTUnwrap(CompanyRanking.yourRank(e.state, data: e.data, scope: .country, metric: .revenue)).rank, 10)
            e.update { s, data, context in Awards.yearly(&s, data: data, context: context) }
            XCTAssertTrue(Awards.years(e.state).last?.results.first { $0.kind == "boty" }?.won == true, "seed \(seed)")
        }
    }

    func testNoAwardSaysWhatWasMissed() {
        XCTAssertEqual(Awards.missedLine(rank: 57), "No award this year. The top 10 companies by sales are sure to win Business of the year. Your best place is number 57.")
        XCTAssertFalse(Awards.missedLine(rank: 1_000_000).contains("1000000"))
    }
}
