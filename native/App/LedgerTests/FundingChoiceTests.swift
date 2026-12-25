import XCTest
import Countries
import Property
import Simulation
@testable import Ledger

final class FundingChoiceTests: XCTestCase {
    private func plan(_ area: CityArea, where fits: (CityPlace) -> Bool = { _ in true }) throws -> FundingPlan {
        let profile = CityProfile(countryCode: "UK", cityID: "london", population: 9_000_000, rentMille: 1600)
        let places = CityLayout.places(profile, area, blocks: 0..<CityLayout.initialBlocks(profile, area))
        let place = try XCTUnwrap(places.first { $0.role == .plot && fits($0) })
        return FundingPlan(place: place, country: "UK", city: "london")
    }

    func testAKindTheTownForbidsIsListedBelowWithItsReasonAndCannotBeChosen() throws {
        let plan = try plan(.suburbs)
        let choices = plan.choices
        XCTAssertEqual(Set(choices.map(\.kind)), Set(BuildingKind.allCases))
        XCTAssertEqual(choices.count, 13)
        let casino = try XCTUnwrap(choices.first { $0.kind == .casino })
        XCTAssertTrue(casino.refusal?.hasPrefix("Casinos: not allowed in ") == true, casino.refusal ?? "")
        let firstBlocked = try XCTUnwrap(choices.firstIndex { $0.refusal != nil })
        XCTAssertTrue(choices[firstBlocked...].allSatisfy { $0.refusal != nil })
        XCTAssertNotEqual(plan.kind(wanted: .casino), .casino)
    }

    func testNoKindIsChosenForThePlayer() throws {
        let plan = try plan(.suburbs)
        XCTAssertNil(plan.kind(wanted: nil))
        XCTAssertNil(plan.kind(wanted: .casino))
        let open = try XCTUnwrap(plan.choices.first { $0.refusal == nil })
        XCTAssertEqual(plan.kind(wanted: open.kind), open.kind)
    }

    func testFloorsStopAtTheTownsLimit() throws {
        let plan = try plan(.suburbs)
        XCTAssertEqual(plan.limit, 4)
        XCTAssertEqual(plan.floorRange(.apartments), 1...4)
        XCTAssertEqual(plan.floors(wanted: 30, kind: .apartments), 4)
        XCTAssertEqual(plan.floorNotes(.apartments), ["At most 4 floors here."])
    }

    func testHomesInTheCommercialZoneStartOnTheSecondFloor() throws {
        let plan = try plan(.centre)
        XCTAssertEqual(plan.floorRange(.apartments).lowerBound, 2)
        XCTAssertEqual(plan.floors(wanted: 1, kind: .apartments), 2)
        XCTAssertEqual(plan.floorRange(.office).lowerBound, 1)
        XCTAssertTrue(plan.floorNotes(.apartments).contains { $0.hasPrefix("Homes start on floor 2 in ") })
    }

    func testAShoppingCentreIsOnlyNamedFromTheServersFloorArea() throws {
        let plan = try plan(.suburbs)
        let land = try XCTUnwrap(plan.place?.landM2)
        for floors in 1...4 {
            XCTAssertEqual(plan.title(.shop, floors: floors), land * 6 / 10 * floors >= 1200 ? "Shopping centre" : "Shops")
        }
    }

    func testNothingCanStartWithoutAPrice() {
        XCTAssertFalse(FundingQuoteState.asking.canStart)
        XCTAssertFalse(FundingQuoteState.refused("At most 4 floors in Suburbs.").canStart)
        XCTAssertTrue(FundingQuoteState.quoted(CityVentureQuote(cost: 100, builderFee: 0, loan: 100, landValue: 50, feePercent: 10)).canStart)
    }

    func testTheTownIsNamedNotItsInternalId() {
        XCTAssertEqual(FundingWords.city("sthlm"), "Stockholm")
        XCTAssertEqual(FundingWords.city("london"), "London")
        XCTAssertEqual(FundingWords.city(nil), "")
    }
}
