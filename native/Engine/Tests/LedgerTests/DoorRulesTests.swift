import XCTest
import GameCore
import Businesses
import Employees
import Finance
import Property
import LateGame
@testable import Simulation

final class DoorRulesTests: XCTestCase {
    private func cafe() throws -> (GameEngine, Int) {
        var e = try ScenarioTests.engine()
        let id = ScenarioTests.start(&e, "cafe")
        e.update { s, _, _ in if let i = s.companyIndex(id) { s.companies[i].status = .open } }
        return (e, id)
    }

    private func hand(_ e: inout GameEngine) {
        e.update { s, data, _ in
            var p = Hiring.generateCandidate(role: "waiter", company: nil, tier: "mid", state: &s, data: data)
            p.skill = 90
            p.employerID = -3
            s.people[p.id] = p
            s.hireHeadOfficeStaff(personID: p.id, role: "pa", name: p.name, monthlyWage: 30_000)
        }
    }

    private func question(_ e: inout GameEngine, _ id: Int) -> Int {
        var message = 0
        e.update { s, _, _ in
            message = s.postEvent(from: "Supplier", title: "An offer", body: "", companyID: id,
                                  options: [.option("Take it", effects: ["rep": 5]), .option("Leave it", effects: ["rep": -5])], expiresWeek: s.week + 1)
        }
        return message
    }

    func testADiscountRunsAndEndsAndASecondIsRefused() throws {
        var (e, id) = try cafe()
        let read = try XCTUnwrap(e.discountRead(companyID: id))
        XCTAssertEqual(read.percent, 0)
        XCTAssertEqual(e.startDiscount(companyID: id, percent: read.options[0], weeks: 2), .applied)
        XCTAssertEqual(e.discountRead(companyID: id)?.percent, read.options[0])
        XCTAssertEqual(e.discountRead(companyID: id)?.weeksLeft, 2)
        XCTAssertTrue(e.startDiscount(companyID: id, percent: read.options[0], weeks: 2).isRefused)
        for _ in 0..<21 { _ = e.nextDay() }
        XCTAssertEqual(e.discountRead(companyID: id)?.percent, 0)
    }

    func testTheRightHandGivesEveryDecisionOneMoreWeek() throws {
        var (e, id) = try cafe()
        hand(&e)
        let message = question(&e, id)
        let before = try XCTUnwrap(e.state.messages.first { $0.id == message }?.expiresWeek)
        e.expireEvents()
        e.expireEvents()
        XCTAssertEqual(e.state.messages.first { $0.id == message }?.expiresWeek, before + 1)
    }

    func testTheRightHandDecidesWhenNobodyAnswersAndOnlyWhileAllowed() throws {
        for allowed in [true, false] {
            var (e, id) = try cafe()
            hand(&e)
            e.setRightHand(decidesForYou: allowed)
            let message = question(&e, id)
            e.update { s, _, _ in s.week += 3 }
            e.expireEvents()
            let done = try XCTUnwrap(e.state.messages.first { $0.id == message })
            XCTAssertEqual(done.status, "done")
            let decided = e.state.messages.contains { $0.title.contains("decided for you") }
            XCTAssertEqual(decided, allowed)
        }
    }

    func testARightHandCandidateSavesNothingOnTheGroupCost() throws {
        var (e, _) = try cafe()
        XCTAssertEqual(GroupOfficeRules.savings(e.state, role: "pa", skill: 1, data: e.data), 0)
    }

    func testStarterPlacesAreForNewPlayersOnly() throws {
        var e = try BuildTestSupport.engine()
        e.update { s, _, _ in s.cash = 2_000_000_000 }
        let city = BuildTestSupport.cityID(e)
        let map = try XCTUnwrap(e.cityMap(cityID: city))
        let starter = try XCTUnwrap(map.places.first { $0.place.starter && $0.status == .free })
        let profile = try XCTUnwrap(e.cityProfile(cityID: city, countryCode: map.countryCode))
        XCTAssertNil(e.starterRefusal(starter.place, profile: profile))
        e.update { s, _, _ in s.week += 60 }
        XCTAssertNotNil(e.starterRefusal(starter.place, profile: profile))
        if starter.place.isLandOnly || starter.place.kind == .house {
            XCTAssertNil(e.buyCityPlace(placeID: starter.id, cityID: city, countryCode: map.countryCode, price: starter.price).ref)
        }
    }

    func testAPlaceShowsTheFeeForHoldingMuchOfAnArea() throws {
        var e = try BuildTestSupport.engine()
        let map = try XCTUnwrap(e.cityMap(cityID: BuildTestSupport.cityID(e)))
        for read in map.places where read.status == .free {
            XCTAssertGreaterThanOrEqual(read.hoardingFee, 0)
            XCTAssertLessThanOrEqual(read.hoardingFee, read.price)
        }
    }

    func testTheTownShopTaxWaitsInTheTaxBillUntilPaid() throws {
        var e = try BuildTestSupport.engine()
        let id = ScenarioTests.start(&e, "cafe")
        e.settleCity()
        let company = try XCTUnwrap(e.state.company(id))
        let town = JobMarket.townKey(company)
        e.rememberCityShopTax(town, permille: 40)
        try XCTSkipIf(e.state.smallShopTown(company, data: e.data) == nil)
        let index = try XCTUnwrap(e.state.companyIndex(id))
        var earned = company.activity.total
        earned["rev", default: 0] -= 100_000
        let cash = e.state.cash
        let owed = e.taxAccount.owed
        e.update { s, data, _ in s.chargeCityShopTax(companyIndex: index, before: earned, data: data) }
        XCTAssertEqual(e.state.cash, cash)
        XCTAssertEqual(e.taxAccount.owed - owed, 4_000, accuracy: 1)
        XCTAssertEqual(e.townShopTax.thisYear, 4_000, accuracy: 1)
        XCTAssertEqual(e.townShopTax.rows.first?.permille, 40)
        _ = e.payTax(e.taxAccount.owed)
        XCTAssertEqual(e.taxAccount.owed, 0, accuracy: 1)
    }

    func testAManagerKeepsOrLeavesThePremisesDutyAndAMeetingIsRecorded() throws {
        var (e, id) = try cafe()
        let candidates = try XCTUnwrap(e.searchManagers(companyID: id))
        XCTAssertEqual(e.hireManager(personID: candidates[0].id, companyID: id, monthlyWage: candidates[0].askingMonthlyWage * 1.4), .ok)
        e.setManagerDuty(companyID: id, duty: "prem", manager: false)
        XCTAssertFalse(ManagerModel.dutyKept(try XCTUnwrap(e.state.company(id)), "prem"))
        e.setManagerDuty(companyID: id, duty: "prem", manager: true)
        XCTAssertTrue(ManagerModel.dutyKept(try XCTUnwrap(e.state.company(id)), "prem"))
        XCTAssertNotNil(e.meetForProposals(companyID: id))
        XCTAssertNil(e.meetForProposals(companyID: id))
        XCTAssertEqual(e.weeksSinceMeeting(companyID: id), 0)
        XCTAssertNotNil(e.personReport(companyID: id, personID: candidates[0].id))
    }
}
