import XCTest
import GameCore
@testable import Businesses
@testable import Simulation

final class ReviewCauseTests: XCTestCase {
    private func cafe() throws -> (GameEngine, Int) {
        var e = try ScenarioTests.engine()
        let id = ScenarioTests.start(&e, "cafe")
        ScenarioTests.play(&e, days: 7 * 3)
        return (e, id)
    }

    private func written(_ soldOut: Bool, count: Int = 60) throws -> [Reviews.Entry] {
        var (e, id) = try cafe()
        e.update { s, data, _ in
            guard let i = s.companyIndex(id) else { return }
            s.companies[i].set("rv41", .array([]))
            var log = s.companies[i].value(CompanyKey.lastDayLog)
            log["lost"] = .number(soldOut ? 20 : 0)
            s.companies[i].set(CompanyKey.lastDayLog, log)
            for _ in 0..<count { Reviews.add(&s, i, bias: 0, data: data) }
        }
        return Reviews.latest(try XCTUnwrap(e.state.company(id)), limit: 200)
    }

    func testNoSentenceRepeatsInTheListOfACompany() throws {
        for list in [try written(false), try written(true)] {
            let texts = list.map { Reviews.base($0.text) }
            XCTAssertEqual(Set(texts).count, texts.count)
            XCTAssertGreaterThanOrEqual(list.count, 12)
        }
        var (e, id) = try cafe()
        e.update { s, _, _ in
            guard let i = s.companyIndex(id) else { return }
            let same: JSONValue = .object(["c": .number(1), "w": .number(1), "st": .number(5), "tx": .string("Staff really went the extra mile.")])
            s.companies[i].set("rv41", .array([same, same, same]))
        }
        XCTAssertEqual(Reviews.latest(try XCTUnwrap(e.state.company(id))).count, 1)
    }

    func testNobodyComplainsAboutSomethingThatDidNotHappen() throws {
        XCTAssertFalse(try written(false).contains { $0.cause == .soldOut })
        XCTAssertFalse(try written(false).contains { $0.cause == .late })
        XCTAssertTrue(try written(true).contains { $0.cause == .soldOut })
    }

    func testEveryReasonFitsItsStarsAndItsSentence() throws {
        for r in try written(true) {
            guard let cause = r.cause else { continue }
            let text = Reviews.base(r.text)
            if r.stars >= 4 { XCTAssertTrue(cause.praises && cause.lines.contains(text), text) }
            if r.stars <= 2 { XCTAssertTrue(!cause.praises && cause.lines.contains(text), text) }
            if r.stars == 3 { XCTAssertTrue(!cause.praises && cause.mildLines.contains(text), text) }
        }
    }

    func testThereAreEnoughWordingsAndNoneIsShared() {
        let all = Reviews.Cause.allCases.flatMap { $0.lines + $0.mildLines } + Reviews.positive + Reviews.middling + Reviews.negative
        XCTAssertEqual(Set(all).count, all.count)
        for cause in Reviews.Cause.allCases { XCTAssertGreaterThanOrEqual(cause.lines.count, 6, cause.rawValue) }
    }
}
