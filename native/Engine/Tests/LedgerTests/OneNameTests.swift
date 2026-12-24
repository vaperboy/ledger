import XCTest
import GameCore
import Countries
import Finance
@testable import Businesses
import Simulation

final class OneNameTests: XCTestCase {
    private func group(cafe: Double = 80, gym: Double = 30) throws -> (e: GameEngine, cafe: Int, gym: Int) {
        var e = try ScenarioTests.engine()
        let a = ScenarioTests.start(&e, "cafe", name: "Harbour Coffee")
        let b = ScenarioTests.start(&e, "gym", name: "Highfield Gym")
        e.update { s, _, _ in
            for (id, known) in [(a, cafe), (b, gym)] {
                guard let i = s.companyIndex(id) else { continue }
                s.companies[i].status = .open
                s.companies[i].awareness = known
                s.companies[i].reputation = 70
            }
        }
        return (e, a, b)
    }

    private func week(_ e: inout GameEngine, _ body: (inout GameState) -> Void = { _ in }) {
        e.update { s, d, _ in body(&s); OneName.weekly(&s, data: d) }
    }

    func testTheBestKnownNameIsOfferedToTheCompanyItHelpsMost() throws {
        let (e, cafe, gym) = try group()
        let state = try XCTUnwrap(e.oneName())
        XCTAssertEqual(state.leadID, cafe)
        XCTAssertTrue(state.members.isEmpty)
        let offer = try XCTUnwrap(state.offer)
        XCTAssertEqual(offer.companyID, gym)
        XCTAssertEqual(offer.newName, "Harbour Gym")
        XCTAssertGreaterThan(offer.awarenessAfter, offer.awarenessNow)
        XCTAssertNil(e.state.rest["oneName"])
    }

    func testAWeakNameDoesNotPromiseALift() throws {
        let (e, _, _) = try group(cafe: 36, gym: 34)
        let offer = try XCTUnwrap(e.oneName()?.offer)
        XCTAssertLessThan(offer.awarenessAfter, offer.awarenessNow)
    }

    func testOneCompanyIsRebrandedForMoneyAndIsLiftedTowardTheSharedShare() throws {
        var (e, cafe, gym) = try group()
        let cash = e.state.cash
        let cost = e.renameCost(companyID: gym)
        let offer = try XCTUnwrap(e.oneNameOffer(companyID: gym))
        XCTAssertEqual(e.putUnderOneName(companyID: gym), .ok)
        XCTAssertEqual(e.state.cash, cash - cost, accuracy: 0.01)
        XCTAssertEqual(e.state.company(gym)?.name, "Harbour Gym")
        XCTAssertEqual(e.state.company(cafe)?.name, "Harbour Coffee")
        XCTAssertLessThan(try XCTUnwrap(e.state.company(gym)).awareness, 30)
        for _ in 0..<offer.weeks { week(&e) }
        let known = try XCTUnwrap(e.state.company(gym)).awareness
        XCTAssertEqual(known, offer.awarenessAfter, accuracy: 0.5)
        XCTAssertLessThan(known, 80 * 0.7)
        XCTAssertEqual(try XCTUnwrap(e.state.company(cafe)).awareness, 80)
    }

    func testABadWeekAtOneHurtsAllOnlyUnderOneName() throws {
        var (e, cafe, gym) = try group()
        week(&e) { s in if let i = s.companyIndex(gym) { s.companies[i].reputation = 62 } }
        XCTAssertEqual(try XCTUnwrap(e.state.company(cafe)).reputation, 70)
        XCTAssertEqual(e.putUnderOneName(companyID: gym), .ok)
        week(&e) { s in if let i = s.companyIndex(gym) { s.companies[i].reputation -= 6 } }
        XCTAssertEqual(try XCTUnwrap(e.state.company(cafe)).reputation, 67, accuracy: 0.001)
        XCTAssertEqual(try XCTUnwrap(e.state.company(gym)).reputation, 56, accuracy: 0.001)
        week(&e)
        XCTAssertEqual(try XCTUnwrap(e.state.company(cafe)).reputation, 67, accuracy: 0.001)
        week(&e) { s in if let i = s.companyIndex(cafe) { s.companies[i].reputation -= 40 } }
        XCTAssertEqual(try XCTUnwrap(e.state.company(gym)).reputation, 50, accuracy: 0.001)
    }

    func testAnOrdinaryWeekIsNotShared() throws {
        var (e, cafe, gym) = try group()
        XCTAssertEqual(e.putUnderOneName(companyID: gym), .ok)
        week(&e) { s in if let i = s.companyIndex(gym) { s.companies[i].reputation -= 0.5 } }
        XCTAssertEqual(try XCTUnwrap(e.state.company(cafe)).reputation, 70)
    }

    func testItCanBeUndoneAndTheOldNameCostsMoneyAgain() throws {
        var (e, cafe, gym) = try group()
        XCTAssertEqual(e.putUnderOneName(companyID: gym), .ok)
        let cash = e.state.cash
        XCTAssertEqual(e.leaveOneName(companyID: gym), .ok)
        XCTAssertEqual(e.state.company(gym)?.name, "Highfield Gym")
        XCTAssertLessThan(e.state.cash, cash)
        XCTAssertNil(e.state.rest["oneName"])
        week(&e) { s in if let i = s.companyIndex(gym) { s.companies[i].reputation -= 6 } }
        XCTAssertEqual(try XCTUnwrap(e.state.company(cafe)).reputation, 70)
        XCTAssertEqual(e.leaveOneName(companyID: gym), .unknown)
    }

    func testTheReachLimitFollowsTheSharedName() throws {
        var (e, _, gym) = try group(cafe: 90, gym: 30)
        func capped(_ e: GameEngine) throws -> Double {
            var x = e
            x.update { s, d, _ in if let i = s.companyIndex(gym) { s.companies[i].awareness = 60; Satisfaction.reachCap(&s, i, data: d) } }
            return try XCTUnwrap(x.state.company(gym)).awareness
        }
        XCTAssertEqual(try capped(e), 36, accuracy: 0.001)
        XCTAssertEqual(e.putUnderOneName(companyID: gym), .ok)
        XCTAssertEqual(try capped(e), 60, accuracy: 0.001)
    }

    func testARenamedOrSoldLeadEndsTheSharing() throws {
        var (e, cafe, gym) = try group()
        XCTAssertEqual(e.putUnderOneName(companyID: gym), .ok)
        week(&e) { s in if let i = s.companyIndex(cafe) { s.companies[i].name = "Other" } }
        XCTAssertNil(e.state.rest["oneName"])
    }

    func testItSurvivesASaveAndRealWeeks() throws {
        var (e, _, gym) = try group()
        XCTAssertEqual(e.putUnderOneName(companyID: gym), .ok)
        let state = try JSONDecoder().decode(GameState.self, from: JSONEncoder().encode(e.state))
        XCTAssertEqual(OneName.state(state, data: e.data)?.members.map(\.id), [gym])
        ScenarioTests.play(&e, days: 28)
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty, "\(Ledger.gaps(e.state))")
        XCTAssertEqual(e.oneName()?.members.count, 1)
    }
}
