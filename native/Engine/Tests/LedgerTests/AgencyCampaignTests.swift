import XCTest
import GameCore
import Countries
import Finance
@testable import Businesses
@testable import Simulation

final class AgencyCampaignTests: XCTestCase {
    private func cafe() throws -> (GameEngine, Int) {
        var e = try ScenarioTests.engine()
        let id = ScenarioTests.start(&e, "cafe")
        ScenarioTests.play(&e, days: 7 * 6)
        return (e, id)
    }

    private func brief(_ e: GameEngine, _ id: Int, goal: Agencies.Goal = .newCustomers) throws -> Agencies.Brief {
        Agencies.Brief(goal: goal, crowd: .offices, budget: try XCTUnwrap(e.agencyBudgets(companyID: id).last))
    }

    func testTheCityPrintShopFillsAllThreePlacesWithinTheBudget() throws {
        let (e, id) = try cafe()
        let b = try brief(e, id)
        let offers = e.agencyOffers(companyID: id, brief: b)
        XCTAssertEqual(offers.count, 3)
        XCTAssertEqual(offers.map(\.nerve), [.safe, .mixed, .risky])
        XCTAssertEqual(Set(offers.map(\.agency)), [Agencies.printShop])
        for o in offers {
            XCTAssertFalse(o.channels.isEmpty)
            XCTAssertLessThanOrEqual(o.price, b.budget + Double(o.weeks * 2))
            XCTAssertGreaterThan(o.price, 0)
            XCTAssertNil(o.orderID)
            XCTAssertGreaterThan(o.surcharge, 0)
            XCTAssertGreaterThan(o.price, o.channels.values.reduce(0, +) * Double(o.weeks) * 1.25)
        }
        XCTAssertEqual(offers, e.agencyOffers(companyID: id, brief: b))
    }

    func testTheCampaignRunsBringsPeopleAndEnds() throws {
        var (e, id) = try cafe()
        let b = try brief(e, id)
        let offer = e.agencyOffers(companyID: id, brief: b)[0]
        XCTAssertEqual(e.launchCampaign(companyID: id, brief: b, offer: offer), .done)
        XCTAssertEqual(Set(e.runningMarketing(companyID: id).map { $0.channel.id }), Set(offer.channels.keys))
        if case .refused = e.launchCampaign(companyID: id, brief: b, offer: offer) {} else { XCTFail("one campaign at a time") }
        ScenarioTests.play(&e, days: 7 * 3)
        let mid = try XCTUnwrap(e.agencyCampaign(companyID: id))
        XCTAssertFalse(mid.done)
        XCTAssertGreaterThan(mid.spent, 0)
        XCTAssertGreaterThan(mid.ratio, 1)
        XCTAssertGreaterThan(mid.newCustomers, 0)
        ScenarioTests.play(&e, days: 7 * (offer.weeks + 1))
        let end = try XCTUnwrap(e.agencyCampaign(companyID: id))
        XCTAssertTrue(end.done)
        XCTAssertTrue(e.runningMarketing(companyID: id).isEmpty)
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
    }

    func testOddsStayHiddenInTheOfferAndFallInsideTheHint() throws {
        var (e, id) = try cafe()
        let b = try brief(e, id)
        let offer = e.agencyOffers(companyID: id, brief: b)[2]
        e.launchCampaign(companyID: id, brief: b, offer: offer)
        let c = try XCTUnwrap(e.agencyCampaign(companyID: id))
        XCTAssertTrue(Agencies.Nerve.risky.odds.contains(c.factor))
    }

    func testStopRemovesOnlyWhatTheCampaignBought() throws {
        var (e, id) = try cafe()
        let b = try brief(e, id)
        e.launchCampaign(companyID: id, brief: b, offer: e.agencyOffers(companyID: id, brief: b)[0])
        e.stopCampaign(companyID: id)
        XCTAssertTrue(e.runningMarketing(companyID: id).isEmpty)
        XCTAssertEqual(e.agencyCampaign(companyID: id)?.done, true)
    }

    func testOneMoreWeekMovesTheEnd() throws {
        var (e, id) = try cafe()
        let b = try brief(e, id)
        e.launchCampaign(companyID: id, brief: b, offer: e.agencyOffers(companyID: id, brief: b)[0])
        let before = try XCTUnwrap(e.agencyCampaign(companyID: id))
        XCTAssertTrue(e.extendCampaign(companyID: id))
        let after = try XCTUnwrap(e.agencyCampaign(companyID: id))
        XCTAssertEqual(after.end, before.end + 1)
        XCTAssertGreaterThan(after.price, before.price)
    }

    func testPeopleTireOfTheSameAdvert() {
        XCTAssertEqual(Agencies.interest(age: 0), 1)
        XCTAssertEqual(Agencies.interest(age: 3), 1)
        XCTAssertLessThan(Agencies.interest(age: 6), 0.7)
        XCTAssertEqual(Agencies.interest(age: 40), 0.3, accuracy: 0.001)
    }

    func testMarketingFromAnOldSaveKeepsRunningUnchanged() throws {
        var (e, id) = try cafe()
        XCTAssertEqual(e.setCampaign(companyID: id, channel: "meta", weeklyBudget: 40_000), .done)
        XCTAssertNil(e.agencyCampaign(companyID: id))
        ScenarioTests.play(&e, days: 7 * 8)
        XCTAssertEqual(e.runningMarketing(companyID: id).map(\.weekly), [40_000])
        let data = try JSONEncoder().encode(e.state)
        let back = try JSONDecoder().decode(GameState.self, from: data)
        XCTAssertNil(back.company(id).flatMap { Agencies.campaign($0) })
        XCTAssertEqual(back.company(id)?.value(CompanyKey.marketing)["meta"]["b"].double, 40_000)
    }

    func testARunningCampaignSurvivesSaving() throws {
        var (e, id) = try cafe()
        let b = try brief(e, id)
        e.launchCampaign(companyID: id, brief: b, offer: e.agencyOffers(companyID: id, brief: b)[1])
        ScenarioTests.play(&e, days: 14)
        let back = try JSONDecoder().decode(GameState.self, from: JSONEncoder().encode(e.state))
        XCTAssertEqual(back.company(id).flatMap { Agencies.campaign($0) }, e.agencyCampaign(companyID: id))
    }


    func testChangingTheBriefDoesNotDrawNewAgencies() throws {
        let (e, id) = try cafe()
        let budget = try XCTUnwrap(e.agencyBudgets(companyID: id).last)
        var seen: [[String]] = []
        for goal in Agencies.Goal.allCases {
            for crowd in Agencies.Crowd.allCases {
                let offers = e.agencyOffers(companyID: id, brief: Agencies.Brief(goal: goal, crowd: crowd, budget: budget))
                seen.append(offers.map { "\($0.agency) \($0.quality) \($0.colour)" })
                XCTAssertTrue(offers.allSatisfy { goal.headlines.contains($0.headline) })
            }
        }
        XCTAssertGreaterThan(seen.count, 1)
        XCTAssertEqual(Set(seen).count, 1)
    }
}
