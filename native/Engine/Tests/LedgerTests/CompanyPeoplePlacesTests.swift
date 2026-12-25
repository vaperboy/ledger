import XCTest
import GameCore
import Countries
import Finance
import Businesses
@testable import Simulation

final class CompanyPeoplePlacesTests: XCTestCase {
    private func managed() throws -> (GameEngine, Int) {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: 4242)
        var id = 0
        e.update { s, data, ctx in
            Ledger.move(&s, 500_000_000, why: "Test funds")
            if case .success(let i) = CompanySetup.create(&s, tradeID: "cafe", cityID: s.player.cityID, data: data, context: ctx) { id = i }
            Payments.injectCash(&s, companyID: id, amount: 300_000_000)
            _ = CompanySetup.quickSetup(&s, companyID: id, data: data, faithfulHiring: false)
            if let i = s.companyIndex(id) { s.companies[i].status = .open }
            if let co = s.company(id), let bd = data.catalog[co.type] {
                for _ in 0..<4 {
                    let c = ManagerModel.generateCandidate(company: co, type: bd.managerType, state: &s, data: data)
                    if ManagerModel.hire(&s, personID: c.id, companyID: id, monthlyWage: c.askingMonthlyWage * 1.4, data: data) == .ok { break }
                }
            }
        }
        guard id != 0, e.state.company(id)?.managerID != nil else { throw SetupFailure("no managed company") }
        return (e, id)
    }

    func testOneTapAppointsTheAssistantAndAnswersAnyOpenQuestion() throws {
        var (e, id) = try managed()
        let people = try XCTUnwrap(e.searchAssistants(companyID: id))
        XCTAssertTrue(e.proposeAssistantManager(companyID: id, personID: people[0].id, monthlyWage: 100))
        XCTAssertTrue(e.appointAssistant(companyID: id, personID: people[1].id))
        XCTAssertEqual(e.state.company(id)!.value("asst")["npc"].int, people[1].id)
        XCTAssertEqual(e.state.people[people[1].id]?.employerID, id)
        XCTAssertFalse(e.state.messages.contains { $0.actionID == "asst" && $0.status == "open" })
        XCTAssertFalse(e.appointAssistant(companyID: id, personID: people[2].id))
    }

    func testAnAssistantEarnsALittleLessThanTheManager() throws {
        var (e, id) = try managed()
        let manager = e.state.managerWage(ofBusiness: id)
        let wage = e.assistantWage(companyID: id)
        XCTAssertLessThan(wage, manager)
        let going = ManagerModel.assistantGoingRate(company: e.state.company(id), state: e.state, data: e.data)
        XCTAssertGreaterThanOrEqual(wage, min(going, manager * 0.85))
        let person = try XCTUnwrap(e.searchAssistants(companyID: id)?.first)
        XCTAssertTrue(e.appointAssistant(companyID: id, personID: person.id))
        XCTAssertEqual(e.state.company(id)!.value("asst")["wage"].double, wage)
    }

    func testLettingTheAssistantGoCostsExactlyWhatTheScreenSays() throws {
        var (e, id) = try managed()
        XCTAssertNil(e.assistantExit(companyID: id))
        let person = try XCTUnwrap(e.searchAssistants(companyID: id)?.first)
        XCTAssertTrue(e.appointAssistant(companyID: id, personID: person.id))
        let exit = try XCTUnwrap(e.assistantExit(companyID: id))
        XCTAssertEqual(exit.pay, e.state.company(id)!.value("asst")["wage"].double)
        XCTAssertGreaterThanOrEqual(exit.employerTax, 0)
        let before = e.state.cash + Payments.liquid(e.state)
        e.dismissAssistant(companyID: id)
        XCTAssertLessThan(e.state.cash + Payments.liquid(e.state), before)
        XCTAssertEqual(e.state.company(id)!.value("asst")["npc"].int, 0)
    }

    func testARentDealRenewsSoLeavingIsNeverFree() throws {
        var (e, id) = try managed()
        let building = try XCTUnwrap(e.locationLines(companyID: id).first).building
        var lease = try XCTUnwrap(PremisesLease.lease(e.state, building: building))
        lease.endsOnDay = nil
        e.update { s, data, _ in
            lease.startDay = PremisesLease.today(s) - (lease.termEndDay - lease.startDay)
            s.replaceLease(lease)
            if let i = s.companyIndex(id) { PremisesLease.accrue(&s, companyIndex: i, data: data) }
        }
        XCTAssertGreaterThan(PremisesLease.exitCost(e.state, businessID: id, building: building), 0)
    }

    func testANewPlaceSaysWhichStepsAreReady() throws {
        var e = try ScenarioTests.engine()
        let id = ScenarioTests.start(&e, "cafe")
        e.update { s, _, _ in PlayerLevel.award(&s, PlayerLevel.threshold(LevelGates.level(.chain))) }
        for city in e.homeCountry.cities.map({ $0.id }) where e.locationLines(companyID: id).count < 2 {
            guard let listing = e.locationListings(companyID: id, cityID: city).first else { continue }
            _ = e.openLocation(companyID: id, cityID: city, listing: listing)
        }
        let new = try XCTUnwrap(e.locationLines(companyID: id).last)
        let steps = try XCTUnwrap(e.placeSteps(companyID: id, building: new.building))
        XCTAssertFalse(steps.rooms)
        XCTAssertNotNil(steps.role)
        XCTAssertEqual(steps.ready, e.placeFigures(companyID: id)[new.id]?.ready)
    }
}
