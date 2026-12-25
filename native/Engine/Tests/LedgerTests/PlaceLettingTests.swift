import XCTest
import GameCore
import PlayerMarket
@testable import Simulation

final class PlaceLettingTests: XCTestCase {
    private func lettable() throws -> (GameEngine, AssetRef) {
        var e = try MarketTestSupport.engine(country: "UK", seed: 7)
        var building = AssetRef(kind: .building, id: 0)
        e.update { s, _, _ in building = s.addHolding(.building, owner: s.playerOwner, detail: ["pk": "shop", "m2": 40, "value": 2_000_000, "cc": "UK", "ltitle": "My shop"]) }
        return (e, building)
    }

    private func fairRent(_ e: GameEngine, _ building: AssetRef) throws -> Double {
        try XCTUnwrap(e.placeLettables().first { $0.ref == building }).rentBand.referencePrice
    }

    func testRentListingsLeaveMarketplaceAndLiveInAirStay() throws {
        var (e, building) = try lettable()
        let rent = try fairRent(e, building)
        let id = try XCTUnwrap(e.letPlace(building: building, monthlyRent: rent, termMonths: 12).listingID)
        XCTAssertTrue(e.myMarketListings().isEmpty)
        XCTAssertEqual(e.myPlaceListings().map(\.id), [id])
        XCTAssertTrue(e.marketListings(kind: .buildingForRent).isEmpty)
        XCTAssertTrue(e.marketSellableProperties().allSatisfy { $0.saleBand.referencePrice > 0 })
    }

    func testAComputerGuestRentsAFairlyPricedPlaceAndPaysEveryMonth() throws {
        var (e, building) = try lettable()
        let rent = try fairRent(e, building)
        let id = try XCTUnwrap(e.letPlace(building: building, monthlyRent: rent * 0.8, termMonths: 12).listingID)
        var trail: [String] = []
        for _ in 0..<(70 * 7) where e.state.leases.isEmpty {
            e.nextDay()
            if trail.count < 12, e.state.marketToday % 7 == 0 { trail.append("\(e.state.week):\(e.state.marketWorld.market.listing(id).map { "\($0.listedOnDay)-\($0.expiresOnDay) \($0.unitPrice)" } ?? "gone")") }
        }
        let lease = try XCTUnwrap(e.state.leases.first, "listing \(id) rent \(rent) today \(e.state.marketToday) \(trail)")
        XCTAssertEqual(lease.landlord, e.state.playerOwner)
        XCTAssertEqual(lease.monthlyRent, rent * 0.8, accuracy: 0.01)
        XCTAssertNil(e.state.marketWorld.market.listing(id))
        XCTAssertEqual(e.marketLeases().count, 1)
        let firstDue = lease.nextRentDueDay
        let income = e.state.books.year["rev", default: 0]
        for _ in 0..<70 { e.nextDay() }
        XCTAssertGreaterThanOrEqual(e.state.books.year["rev", default: 0], income + rent * 0.8 * 2 - 1)
        let later = try XCTUnwrap(e.state.leases.first)
        XCTAssertGreaterThan(later.nextRentDueDay, firstDue + 30)
        XCTAssertEqual(later.missedPayments, 0)
    }

    func testAnOverpricedPlaceStaysUnrented() throws {
        var (e, building) = try lettable()
        let rent = try fairRent(e, building)
        let id = try XCTUnwrap(e.letPlace(building: building, monthlyRent: rent, termMonths: 12).listingID)
        let dear = try XCTUnwrap(e.guestRent(building: building)).fairRent * 1.9
        reprice(&e, id, dear)
        for _ in 0..<(30 * 7) { e.nextDay() }
        XCTAssertTrue(e.state.leases.isEmpty)
    }

    private func reprice(_ e: inout GameEngine, _ id: Int, _ price: Double) {
        e.update { s, _, _ in
            var world = s.marketWorld
            if let i = world.market.listingIndex(id) { world.market.listings[i].unitPrice = price }
            s.marketWorld = world
        }
    }

    func testAPlaceIsNotOfferedAboveWhatAGuestCanPay() throws {
        var (e, building) = try lettable()
        let rule = try XCTUnwrap(e.guestRent(building: building))
        let place = try XCTUnwrap(e.placeLettables().first { $0.ref == building })
        XCTAssertLessThanOrEqual(place.rentBand.highestPrice, rule.highestRent + 0.001)
        XCTAssertNil(place.block)
        XCTAssertTrue(e.letPlace(building: building, monthlyRent: rule.fairRent * 1.3, termMonths: 12).isRefused)
        XCTAssertNil(e.rentOffer(building))
        XCTAssertNotNil(e.letPlace(building: building, monthlyRent: rule.highestRent, termMonths: 12).listingID)
    }

    func testADearOfferInAnOldSaveStaysAndCanBeLowered() throws {
        var (e, building) = try lettable()
        let rule = try XCTUnwrap(e.guestRent(building: building))
        let id = try XCTUnwrap(e.letPlace(building: building, monthlyRent: rule.fairRent, termMonths: 12).listingID)
        reprice(&e, id, rule.fairRent * 1.9)
        let offer = try XCTUnwrap(e.rentOffer(building))
        XCTAssertEqual(rule.outlook(offer.monthlyRent), .never)
        XCTAssertTrue(e.repriceMarketListing(id, unitPrice: rule.fairRent * 1.5).isRefused)
        XCTAssertFalse(e.repriceMarketListing(id, unitPrice: rule.fairRent).isRefused)
        XCTAssertEqual(try XCTUnwrap(e.rentOffer(building)).monthlyRent, rule.fairRent, accuracy: 0.01)
    }

    func testAnOldSaveLeaseKeepsPayingTheLandlordWithoutComputerPlayers() throws {
        var (e, building) = try lettable()
        e.update { s, _, _ in
            s.computerPlayerScope = .none
            s.marketWorld.computerCash["cp-UK-3"] = 100_000
            let today = s.marketToday
            s.leases = [Lease(id: 1, building: building, landlord: s.playerOwner, tenant: .player("cp-UK-3"), monthlyRent: 5_000, termMonths: 12, startDay: today, nextRentDueDay: today + 5, missedPayments: 0, noticeGivenBy: nil, endsOnDay: nil)]
        }
        let cash0 = e.state.cash
        for _ in 0..<14 { e.nextDay() }
        XCTAssertGreaterThanOrEqual(e.state.cash, cash0 + 5_000 - 1)
        XCTAssertEqual(e.marketLeases().first?.monthlyRent, 5_000)
    }
}
