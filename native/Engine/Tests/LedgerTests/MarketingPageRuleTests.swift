import XCTest
import GameCore
import Countries
import Finance
@testable import Businesses
@testable import Simulation

final class MarketingPageRuleTests: XCTestCase {
    private func cafe() throws -> (GameEngine, Int) {
        var e = try ScenarioTests.engine()
        let id = ScenarioTests.start(&e, "cafe")
        ScenarioTests.play(&e, days: 7 * 6)
        return (e, id)
    }

    private func launched() throws -> (GameEngine, Int) {
        var (e, id) = try cafe()
        let b = Agencies.Brief(goal: .newCustomers, crowd: .offices, budget: try XCTUnwrap(e.agencyBudgets(companyID: id).last))
        XCTAssertEqual(e.launchCampaign(companyID: id, brief: b, offer: e.agencyOffers(companyID: id, brief: b)[0]), .done)
        return (e, id)
    }

    func testTheWeekCounterMovesOnWhenTheNextWeekStarts() throws {
        let (e, id) = try launched()
        let c = try XCTUnwrap(e.agencyCampaign(companyID: id))
        XCTAssertEqual(c.weekNumber(week: c.start), 1)
        XCTAssertEqual(c.weekNumber(week: c.start + 1), 2)
        XCTAssertEqual(c.weekNumber(week: c.end), c.end - c.start)
        XCTAssertEqual(c.weekNumber(week: c.end + 3), c.end - c.start)
    }

    func testTheFirstNumbersArriveOnTheDayThePageSays() throws {
        var (e, id) = try launched()
        let days = e.daysToMarketingResults(companyID: id)
        XCTAssertTrue((1...7).contains(days))
        ScenarioTests.play(&e, days: days - 1)
        XCTAssertEqual(try XCTUnwrap(e.agencyCampaign(companyID: id)).weeks.count, 0)
        ScenarioTests.play(&e, days: 1)
        XCTAssertEqual(try XCTUnwrap(e.agencyCampaign(companyID: id)).weeks.count, 1)
    }

    func testAdsStartedByTheManagerSaySoAndOnesStartedByTheOwnerDoNot() throws {
        var (e, id) = try cafe()
        let person = Person(raw: ["name": .string("Kari")])
        e.update { s, data, _ in
            guard let i = s.companyIndex(id) else { return }
            ManagerModel.exec(&s, i, ManagerModel.Proposal(kind: "ad"), person, 50, data: data)
        }
        let managed = try XCTUnwrap(e.state.company(id))
        let channel = try XCTUnwrap(e.runningMarketing(companyID: id).first).channel.id
        XCTAssertTrue(Marketing.startedByManager(managed, channel: channel))
        XCTAssertEqual(e.setCampaign(companyID: id, channel: "flyer", weeklyBudget: 500), .done)
        XCTAssertFalse(Marketing.startedByManager(try XCTUnwrap(e.state.company(id)), channel: "flyer"))
    }

    func testChannelWordsArePlain() throws {
        let tables = try MarketingTables.bundled()
        let hard = ["reach", "consumer", "b2b", "seo", "variance", "viral", "outreach", "influencer", "commitment", "footprint", "broadcast", "newsletter and", "transit", "prime-time"]
        for c in tables.channels.values {
            let words = (c.name + " " + c.note).lowercased()
            for h in hard { XCTAssertFalse(words.contains(h), "\(c.id): \(words)") }
        }
    }
}
