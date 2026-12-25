import XCTest
import GameCore
import Businesses
import Finance
import PlayerMarket
@testable import Simulation

final class CompanySpaceLettingTests: XCTestCase {
    private func game() throws -> (GameEngine, Int, AssetRef) {
        var e = try MarketTestSupport.engine(country: "UK", seed: 7)
        e.update { s, _, _ in Ledger.move(&s, 20_000_000_000, why: "Test funds") }
        guard case .success(let id) = e.startCompany(tradeID: "resrent", cityID: e.state.player.cityID, allowRetired: true) else { throw SetupFailure("no company") }
        XCTAssertEqual(e.buyProperty(companyID: id, listingIndex: 0, loanToValue: 0), .ok)
        let property = try XCTUnwrap(e.state.properties(ofBusiness: id).first)
        return (e, id, AssetRef(kind: .building, id: property.id))
    }

    func testEmptySpaceOfARentalCompanyIsOfferedInAirStayAndPaysTheCompanyOnce() throws {
        var (e, id, ref) = try game()
        let before = try XCTUnwrap(e.state.properties(ofBusiness: id).first)
        let empty = ((before.units - before.leasedUnits) * before.vacancy).rounded()
        XCTAssertGreaterThanOrEqual(empty, 1)
        let place = try XCTUnwrap(e.placeLettables().first { $0.ref == ref })
        XCTAssertNil(place.block)
        XCTAssertEqual(place.title, before.name)
        XCTAssertNotNil(place.paidTo)
        XCTAssertEqual(place.rentBand.referencePrice, empty * before.rentPerUnit * 52 / 12, accuracy: place.rentBand.referencePrice * 0.05 + 1)
        let rent = try XCTUnwrap(e.guestRent(building: ref)).fairRent * 0.8
        let listing = try XCTUnwrap(e.letPlace(building: ref, monthlyRent: rent, termMonths: 12).listingID)
        XCTAssertEqual(e.myPlaceListings().map(\.id), [listing])
        let revenue = e.state.books.year["rev", default: 0]
        for _ in 0..<(70 * 7) where e.state.properties(ofBusiness: id).first?.leases.isEmpty == true {
            e.renewMarketListing(listing)
            e.nextDay()
        }
        let after = try XCTUnwrap(e.state.properties(ofBusiness: id).first)
        let lease = try XCTUnwrap(after.leases.first)
        XCTAssertEqual(lease.weeklyRentPerM2 * lease.squareMetres, rent * 12 / 52, accuracy: 0.01)
        XCTAssertEqual(after.leasedUnits, before.leasedUnits + lease.squareMetres, accuracy: 0.001)
        XCTAssertTrue(e.state.leases.isEmpty, "no market lease beside the company lease, so the rent is paid once")
        XCTAssertNil(e.state.marketWorld.market.listing(listing))
        XCTAssertGreaterThanOrEqual(e.state.books.year["rev", default: 0], revenue)
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty, "\(Ledger.gaps(e.state))")
    }

    func testACompanyPropertyWithNoEmptySpaceIsNotOffered() throws {
        var (e, id, ref) = try game()
        e.update { s, _, _ in
            var list = s.properties(ofBusiness: id)
            list[0].vacancy = 0
            s.setProperties(list, ofBusiness: id)
        }
        XCTAssertNil(e.placeLettables().first { $0.ref == ref })
        XCTAssertTrue(e.letPlace(building: ref, monthlyRent: 1000, termMonths: 12).isRefused)
    }
}
