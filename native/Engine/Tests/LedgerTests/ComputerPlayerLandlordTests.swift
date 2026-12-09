import XCTest
import GameCore
import Property
import PlayerMarket
@testable import ComputerPlayers

final class ComputerPlayerLandlordTests: XCTestCase {
    typealias F = ComputerPlayerFixtures
    let landlord = [ComputerPlayerRole.landlord]

    func building(_ id: Int, occupancy: BuildingOccupancy, rent: Double = 1400) -> OwnedBuilding {
        OwnedBuilding(asset: AssetRef(kind: .building, id: id), kind: .shop, estimatedMonthlyRent: rent, occupancy: occupancy)
    }

    func testEmptyBuildingIsListedAtFairRentInsideBand() {
        let holdings = ComputerPlayerHoldings(cash: 0, buildings: [building(1, occupancy: .empty)])
        let actions = F.plan(F.profile(roles: landlord), holdings, F.market())
        XCTAssertEqual(actions.count, 1)
        guard case .listBuildingForRent(let asset, let rent, let term) = actions[0].action else { return XCTFail() }
        XCTAssertEqual(asset.id, 1)
        XCTAssertEqual(rent, 1400, accuracy: 1400 * 0.05)
        XCTAssertTrue(PriceBand.contains(rent, reference: 1500))
        XCTAssertGreaterThan(term, 0)
        XCTAssertEqual(actions[0].reason, .emptyBuildingToLet)
    }

    func testLeasedAndOwnUseBuildingsAreNotListed() {
        let holdings = ComputerPlayerHoldings(cash: 0, buildings: [building(1, occupancy: .leased), building(2, occupancy: .ownUse)])
        XCTAssertTrue(F.plan(F.profile(roles: landlord), holdings, F.market()).isEmpty)
    }

    func testAlreadyListedBuildingIsNotListedTwice() {
        let asset = AssetRef(kind: .building, id: 1)
        let existing = F.rentListing(id: 30, seller: "cp-NO-1", asset: asset, rent: 1450)
        let holdings = ComputerPlayerHoldings(cash: 0, buildings: [building(1, occupancy: .empty)])
        let actions = F.plan(F.profile(roles: landlord), holdings, F.market(listings: [existing]))
        XCTAssertFalse(actions.contains { if case .listBuildingForRent = $0.action { return true } else { return false } })
    }

    func testRentListingOutsideBandIsWithdrawnAndRelisted() {
        let asset = AssetRef(kind: .building, id: 1)
        let existing = F.rentListing(id: 30, seller: "cp-NO-1", asset: asset, rent: 9000)
        let holdings = ComputerPlayerHoldings(cash: 0, buildings: [building(1, occupancy: .empty)])
        let actions = F.plan(F.profile(roles: landlord), holdings, F.market(listings: [existing]))
        XCTAssertEqual(actions.first?.action, .withdrawListing(listingID: 30))
        XCTAssertTrue(actions.contains { if case .listBuildingForRent = $0.action { return true } else { return false } })
    }

    func testEvictsOnlyAfterEvictionRights() {
        let asset = AssetRef(kind: .building, id: 1)
        let leases = [F.lease(id: 1, landlord: "cp-NO-1", building: asset, missed: 2), F.lease(id: 2, landlord: "cp-NO-1", building: AssetRef(kind: .building, id: 2), missed: 1), F.lease(id: 3, landlord: "other", building: AssetRef(kind: .building, id: 3), missed: 3)]
        let holdings = ComputerPlayerHoldings(cash: 0, leases: leases)
        let actions = F.plan(F.profile(roles: landlord), holdings, F.market())
        XCTAssertEqual(actions.map(\.action), [.evictTenant(leaseID: 1)])
        XCTAssertEqual(actions.first?.reason, .evictionRightsReached)
    }

    func testBusinessOperatorRepricesDriftedBusinessAndRentsPremises() {
        let offer = F.rentListing(id: 40, seller: "rival", asset: AssetRef(kind: .building, id: 9), rent: 1200)
        let business = RunningBusiness(id: 3, price: 20, marketPrice: 12, costFloor: 5)
        let holdings = ComputerPlayerHoldings(cash: 20000, businesses: [business, RunningBusiness(id: 4, price: 12, marketPrice: 12, costFloor: 5)], premisesWanted: true)
        let actions = F.plan(F.profile(roles: [.businessOperator]), holdings, F.market(listings: [offer]))
        XCTAssertTrue(actions.contains { if case .setBusinessPrice(let id, _) = $0.action { return id == 3 } else { return false } })
        XCTAssertFalse(actions.contains { if case .setBusinessPrice(let id, _) = $0.action { return id == 4 } else { return false } })
        XCTAssertTrue(actions.contains { $0.action == .buyListing(listingID: 40, quantity: 1) && $0.reason == .premisesForBusiness })
    }
}
