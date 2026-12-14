import XCTest
import GameCore
import PlayerMarket
@testable import Simulation

final class MarketListingGroupingTests: XCTestCase {
    private func row(_ id: Int, kind: ListingKind = .equipmentOrVehicle, good: String = "eq.cafe.espresso", seller: SellerKind = .player, price: Double = 100, age: Int = 2, quantity: Int = 1) -> MarketListingRow {
        MarketListingRow(id: id, kind: kind, countryCode: "UK", title: good, isMine: false, sellerName: "S\(id)", sellerKind: seller, quantity: quantity, unitPrice: price, totalPrice: price * Double(quantity),
                         referencePrice: price, lowestPrice: price / 2, highestPrice: price * 2, daysLeft: 20, leaseTermMonths: nil, ageYears: age, good: GoodID(rawValue: good), unitName: "",
                         assets: [AssetRef(kind: .equipment, id: id)], deliveryDays: 3, shippingPerUnit: 0, businessCompanyID: nil)
    }

    func testIdenticalMachinesFromTheSameSellerKindAtTheSamePriceBecomeOneRowWithTheCount() {
        let grouped = MarketListingGrouping.group([row(1), row(2), row(3)])
        XCTAssertEqual(grouped.count, 1)
        XCTAssertEqual(grouped[0].quantity, 3)
        XCTAssertEqual(grouped[0].id, 3)
        XCTAssertEqual(grouped[0].assets, [AssetRef(kind: .equipment, id: 3)])
    }

    func testDifferentPriceAgeModelOrSellerKindStayApartAndOrderIsKept() {
        let rows = [row(1), row(2, price: 120), row(3, age: 5), row(4, good: "eq.cafe.grinder"), row(5, seller: .government), row(6)]
        let grouped = MarketListingGrouping.group(rows)
        XCTAssertEqual(grouped.map(\.id), [6, 2, 3, 4, 5])
        XCTAssertEqual(grouped.map(\.quantity), [2, 1, 1, 1, 1])
    }

    func testOtherKindsAreNeverGrouped() {
        let rows = [row(1, kind: .goods, good: "flour", quantity: 5), row(2, kind: .goods, good: "flour", quantity: 5), row(3, kind: .plot, good: "plot"), row(4, kind: .plot, good: "plot")]
        XCTAssertEqual(MarketListingGrouping.group(rows).map(\.id), [1, 2, 3, 4])
        XCTAssertEqual(MarketListingGrouping.group(rows).map(\.quantity), [5, 5, 1, 1])
    }
}
