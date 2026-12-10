import XCTest
@testable import GameCore
import Countries
import Finance
import Businesses
import ComputerPlayers
@testable import Simulation

final class PremisesLeaseTests: XCTestCase {
    private func game(seed: Int = 7) throws -> GameEngine {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: seed)
        e.update { s, _, _ in Ledger.move(&s, 500_000_000, why: "Test funds") }
        return e
    }

    private func leasedCafe(_ e: inout GameEngine, index: Int = 2) throws -> Int {
        let city = e.state.player.cityID
        guard case .success(let out) = e.startCompanyChoosingPremises(tradeID: "cafe", cityID: city, size: 1, name: nil, pick: .init(listingIndex: index, buy: false)) else { throw SetupFailure("not started") }
        XCTAssertEqual(out.premises, .ok)
        return out.companyID
    }

    private func offered(_ e: GameEngine, _ id: Int) throws -> [HoldingRecord] {
        let co = try XCTUnwrap(e.state.company(id))
        return CompanySetup.offeredBuildings(for: co, try XCTUnwrap(e.data.catalog[co.type]), World(state: e.state, data: e.data))
    }

    func testNewBusinessesSeeFiveComputerPlayerListingsOnePerTier() throws {
        var e = try game()
        let id = try leasedCafe(&e)
        let records = try offered(e, id)
        XCTAssertEqual(records.count, 5)
        XCTAssertEqual(records.map { $0.detail[BuildingDetail.tierIndex]?.int }, [0, 1, 2, 3, 4])
        for r in records {
            XCTAssertTrue(ComputerLandlords.isComputerPlayer(r.owner))
            XCTAssertNil(r.usedBy)
            XCTAssertNil(e.state.lease(on: r.ref))
        }
        XCTAssertEqual(e.premisesListings(companyID: id).map(\.building), records.map(\.ref))
    }

    func testUnleasedListingsAreNotInHoldingsUntilTaken() throws {
        var e = try game()
        let id = try leasedCafe(&e)
        for r in try offered(e, id) { XCTAssertNil(e.state.holdings.record(r.ref)) }
        XCTAssertNotNil(e.state.holdings.record(try XCTUnwrap(e.state.premises(ofBusiness: id).building)))
    }

    func testListingsAreTheSameEveryTimeTheyAreLookedAt() throws {
        var e = try game()
        let id = try leasedCafe(&e)
        XCTAssertEqual(try offered(e, id), try offered(e, id))
    }

    func testTheStandardListingNeverFallsShortOfTheTradesRecommendedSize() throws {
        var e = try game()
        let id = try leasedCafe(&e)
        let co = try XCTUnwrap(e.state.company(id))
        let wanted = max(10, (try XCTUnwrap(e.data.catalog[co.type]).premisesM2 * co.size).rounded())
        let listings = e.premisesListings(companyID: id)
        XCTAssertGreaterThanOrEqual(listings[2].squareMetres, wanted)
        XCTAssertLessThan(listings[0].squareMetres, listings[4].squareMetres, "bigger tiers are bigger places")
    }

    func testLandlordsAreTheSeededComputerPlayersOfTheCountry() throws {
        var e = try game()
        let id = try leasedCafe(&e)
        let seeded = Set(ComputerLandlords.owners(countryCode: "UK", seed: e.state.seed))
        XCTAssertFalse(seeded.isEmpty)
        for r in try offered(e, id) { XCTAssertTrue(seeded.contains(r.owner)) }
    }

    func testLeasingMakesTheBuildingUsedByTheBusinessWithALeaseToThePlayer() throws {
        var e = try game()
        let id = try leasedCafe(&e)
        let p = e.state.premises(ofBusiness: id)
        let building = try XCTUnwrap(p.building)
        let record = try XCTUnwrap(e.state.holdings.record(building))
        XCTAssertEqual(record.usedBy, id)
        XCTAssertTrue(ComputerLandlords.isComputerPlayer(record.owner))
        XCTAssertFalse(p.owned)
        let lease = try XCTUnwrap(e.state.lease(on: building))
        XCTAssertEqual(lease.tenant, e.state.playerOwner)
        XCTAssertEqual(lease.landlord, record.owner)
        XCTAssertEqual(lease.termMonths, CompanySetup.leaseTermMonths)
        XCTAssertGreaterThan(lease.monthlyRent, 0)
        XCTAssertGreaterThan(p.deposit, 0)
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
    }

    func testBuyingMakesThePlayerTheOwnerAndStartsNoLease() throws {
        var e = try game()
        let city = e.state.player.cityID
        guard case .success(let out) = e.startCompanyChoosingPremises(tradeID: "cafe", cityID: city, size: 1, name: nil, pick: .init(listingIndex: 1, buy: true)) else { return XCTFail("not started") }
        let p = e.state.premises(ofBusiness: out.companyID)
        let building = try XCTUnwrap(p.building)
        XCTAssertTrue(p.owned)
        XCTAssertEqual(e.state.holdings.record(building)?.owner, e.state.playerOwner)
        XCTAssertNil(e.state.lease(on: building))
        XCTAssertEqual(p.weeklyRent, 0)
    }

    func testTakenBuildingsLeaveTheListingsAndThePoolIsToppedUp() throws {
        var e = try game()
        let id = try leasedCafe(&e)
        let taken = try XCTUnwrap(e.state.premises(ofBusiness: id).building)
        let after = e.premisesListings(companyID: id)
        XCTAssertEqual(after.count, 5)
        XCTAssertFalse(after.contains { $0.building == taken })
    }

    func testAnOccupiedBuildingCannotBeTakenByAnotherBusiness() throws {
        var e = try game()
        let first = try leasedCafe(&e)
        let second = try leasedCafe(&e)
        let building = try XCTUnwrap(e.state.premises(ofBusiness: first).building)
        let stale = CompanySetup.Listing(index: 0, name: "x", squareMetres: 40, rentFactor: 1, location: 1, landlord: "y", building: building)
        XCTAssertEqual(e.takePremises(companyID: second, listing: stale), .bad)
        XCTAssertEqual(e.state.holdings.record(building)?.usedBy, first)
    }

    func testRentAccruesWeeklyFromTheLeaseAndIsSettledAtPayday() throws {
        var e = try game()
        let id = try leasedCafe(&e)
        let lease = try XCTUnwrap(e.state.lease(on: try XCTUnwrap(e.state.premises(ofBusiness: id).building)))
        e.update { s, data, _ in
            s.bills.replaceOwed(by: id, with: [:])
            PremisesLease.accrue(&s, companyIndex: s.companyIndex(id)!, data: data)
        }
        XCTAssertEqual(e.state.bills.owed("rent", by: id), lease.monthlyRent * 12 / 52, accuracy: 0.01)
    }

    func testMissedMonthsBuildArrearsAndTwoMissedMonthsEvict() throws {
        var e = try game()
        let id = try leasedCafe(&e)
        let building = try XCTUnwrap(e.state.premises(ofBusiness: id).building)
        let rent = try XCTUnwrap(e.state.lease(on: building)).monthlyRent
        e.update { s, _, _ in
            s.week += 5
            PremisesLease.settled(&s, businessID: id, due: rent, paid: 0)
        }
        var lease = try XCTUnwrap(e.state.lease(on: building))
        XCTAssertEqual(lease.missedPayments, 1)
        XCTAssertEqual(lease.arrears, rent, accuracy: 0.01)
        e.update { s, data, _ in PremisesLease.weekly(&s, data: data) }
        XCTAssertNotNil(e.state.lease(on: building), "one missed month is not enough")
        e.update { s, _, _ in
            s.week += 5
            PremisesLease.settled(&s, businessID: id, due: rent * 2, paid: 0)
        }
        lease = try XCTUnwrap(e.state.lease(on: building))
        XCTAssertEqual(lease.missedPayments, 2)
        XCTAssertEqual(lease.arrears, rent * 2, accuracy: 0.01)
        e.update { s, data, _ in PremisesLease.weekly(&s, data: data) }
        XCTAssertNil(e.state.lease(on: building))
        XCTAssertNil(e.state.holdings.record(building)?.usedBy)
        XCTAssertFalse(e.state.premises(ofBusiness: id).hasPlace)
        XCTAssertTrue(e.state.inbox.contains { $0.companyID == id && $0.title.contains("evicted") })
    }

    func testPayingInFullClearsTheMissedCount() throws {
        var e = try game()
        let id = try leasedCafe(&e)
        let building = try XCTUnwrap(e.state.premises(ofBusiness: id).building)
        let rent = try XCTUnwrap(e.state.lease(on: building)).monthlyRent
        e.update { s, _, _ in
            s.week += 5
            PremisesLease.settled(&s, businessID: id, due: rent, paid: 0)
            s.week += 5
            PremisesLease.settled(&s, businessID: id, due: rent * 2, paid: rent * 2)
        }
        let lease = try XCTUnwrap(e.state.lease(on: building))
        XCTAssertEqual(lease.missedPayments, 0)
        XCTAssertEqual(lease.arrears, 0, accuracy: 0.01)
    }

    func testNoticeEndsTheLeaseAfterOneMonthAndTheExitCostIsTheRentUntilThen() throws {
        var e = try game()
        let id = try leasedCafe(&e)
        let building = try XCTUnwrap(e.state.premises(ofBusiness: id).building)
        let rent = try XCTUnwrap(e.state.lease(on: building)).monthlyRent
        XCTAssertGreaterThan(PremisesLease.exitCost(e.state, businessID: id), rent * 10, "inside the fixed term the rent to the end of the term is due")
        e.update { s, _, _ in s.week += 60 }
        XCTAssertEqual(PremisesLease.exitCost(e.state, businessID: id), rent, accuracy: rent * 0.2, "after the term it is one month of notice")
        e.update { s, _, _ in XCTAssertTrue(PremisesLease.giveNotice(&s, businessID: id)) }
        let lease = try XCTUnwrap(e.state.lease(on: building))
        XCTAssertEqual(lease.noticeGivenBy, .tenant)
        XCTAssertEqual(lease.endsOnDay, PremisesLease.today(e.state) + 30)
        e.update { s, data, _ in
            s.week += 5
            PremisesLease.weekly(&s, data: data)
        }
        XCTAssertNil(e.state.lease(on: building))
        XCTAssertFalse(e.state.premises(ofBusiness: id).hasPlace)
    }

    func testLeaseSurvivesASaveRoundTrip() throws {
        var e = try game()
        let id = try leasedCafe(&e)
        let building = try XCTUnwrap(e.state.premises(ofBusiness: id).building)
        var lease = try XCTUnwrap(e.state.lease(on: building))
        lease.arrears = 123.5
        lease.missedPayments = 1
        lease.noticeGivenBy = .landlord
        lease.endsOnDay = 400
        XCTAssertEqual(Lease(json: lease.json), lease)
    }

    func testMovingIntoAnotherBuildingThePlayerOwnsWorksAndFreesTheRentedOne() throws {
        var e = try game()
        let id = try leasedCafe(&e)
        let rented = try XCTUnwrap(e.state.premises(ofBusiness: id).building)
        let owned = AssetRef(kind: .building, id: (1 << 50) + 1)
        e.update { s, _, _ in
            var detail = (s.holdings.record(rented)?.detail ?? [:])
            detail[BuildingDetail.squareMetres] = .number(300)
            detail[BuildingDetail.deposit] = nil
            try? s.holdings.add(HoldingRecord(ref: owned, owner: s.playerOwner, usedBy: nil, detail: detail))
        }
        e.update { s, _, _ in
            CompanySetup.returnDeposit(&s, companyID: id)
            XCTAssertTrue(s.moveBusiness(id, toBuilding: owned))
        }
        let p = e.state.premises(ofBusiness: id)
        XCTAssertEqual(p.building, owned)
        XCTAssertTrue(p.owned)
        XCTAssertEqual(p.squareMetres, 300)
        XCTAssertNil(e.state.holdings.record(rented)?.usedBy)
    }

    func testAnotherBusinessCannotMoveIntoABuildingInUse() throws {
        var e = try game()
        let first = try leasedCafe(&e)
        let second = try leasedCafe(&e)
        let building = try XCTUnwrap(e.state.premises(ofBusiness: first).building)
        e.update { s, _, _ in XCTAssertFalse(s.moveBusiness(second, toBuilding: building)) }
        XCTAssertEqual(e.state.holdings.record(building)?.usedBy, first)
    }

    func testCapacityReadsTheBuildingTheBusinessUses() throws {
        var e = try game()
        let id = try leasedCafe(&e)
        let before = e.state.premises(ofBusiness: id).squareMetres
        e.update { s, _, _ in s.setPremisesSquareMetres(before * 2, ofBusiness: id) }
        XCTAssertEqual(e.state.premises(ofBusiness: id).squareMetres, before * 2)
        XCTAssertEqual(try XCTUnwrap(e.state.holdings.record(try XCTUnwrap(e.state.premises(ofBusiness: id).building))).detail[BuildingDetail.squareMetres]?.double, before * 2)
    }

    func testIdleOwnedBuildingsCountInNetWorth() throws {
        var e = try game()
        let id = try leasedCafe(&e)
        let before = Valuation.netWorth(e.state, trades: e.data.catalog).total
        let ref = AssetRef(kind: .building, id: (1 << 50) + 2)
        e.update { s, _, _ in
            let detail: [String: JSONValue] = [BuildingDetail.placeKind: .string("shop"), BuildingDetail.squareMetres: .number(80), BuildingDetail.value: .number(5_000_000)]
            try? s.holdings.add(HoldingRecord(ref: ref, owner: s.playerOwner, usedBy: nil, detail: detail))
        }
        XCTAssertEqual(Valuation.netWorth(e.state, trades: e.data.catalog).total - before, 5_000_000, accuracy: 1)
        XCTAssertNotNil(e.state.company(id))
    }

    func testInvestmentPropertiesAreBuildingsOfThePlayerUsedByTheRentalBusiness() throws {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 8)
        e.update { s, _, _ in Ledger.move(&s, 5_000_000_000, why: "Test funds") }
        guard case .success(let id) = e.startCompany(tradeID: "comrent", cityID: e.state.player.cityID) else { return XCTFail("rental company") }
        let list = e.state.properties(ofBusiness: id)
        XCTAssertFalse(list.isEmpty)
        for p in list {
            let record = try XCTUnwrap(e.state.holdings.record(AssetRef(kind: .building, id: p.id)))
            XCTAssertEqual(record.owner, e.state.playerOwner)
            XCTAssertEqual(record.usedBy, id)
            XCTAssertNil(record.detail[BuildingDetail.placeKind], "an investment property is not the premises of the business")
        }
        XCTAssertFalse(e.state.premises(ofBusiness: id).hasPlace)
        XCTAssertNil(e.state.company(id)?.value("props").array.first)
    }

    func testSellingAPropertyRemovesItsBuilding() throws {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 8)
        e.update { s, _, _ in Ledger.move(&s, 5_000_000_000, why: "Test funds") }
        guard case .success(let id) = e.startCompany(tradeID: "comrent", cityID: e.state.player.cityID) else { return XCTFail("rental company") }
        let pid = try XCTUnwrap(e.state.properties(ofBusiness: id).first?.id)
        e.update { s, _, _ in _ = RentalModel.sell(&s, companyID: id, propertyID: pid) }
        XCTAssertNil(e.state.holdings.record(AssetRef(kind: .building, id: pid)))
        XCTAssertTrue(e.state.properties(ofBusiness: id).isEmpty)
    }
}
