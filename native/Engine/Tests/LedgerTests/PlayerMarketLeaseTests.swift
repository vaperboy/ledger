import XCTest
import GameCore
@testable import PlayerMarket

final class PlayerMarketLeaseTests: XCTestCase {
    private let landlord = MarketFixtures.alice
    private let tenant = MarketFixtures.bob
    private let building = AssetRef(kind: .building, id: 7)

    private func rented(term: Int = 12, today: Int = 0) throws -> MarketState {
        let request = ListingRequest(seller: landlord, kind: .buildingForRent, countryCode: "NO", assets: [building], unitPrice: 2000, leaseTermMonths: term)
        let (state, id) = MarketFixtures.listed(request, today: today, base: 2000)
        return try MarketFixtures.buy(state, id, buyer: tenant, today: today, base: 2000).get().state
    }

    func testRentingCreatesLeaseAndChargesFirstMonthWithoutSaleFee() throws {
        let request = ListingRequest(seller: landlord, kind: .buildingForRent, countryCode: "NO", assets: [building], unitPrice: 2000, leaseTermMonths: 12)
        let (state, id) = MarketFixtures.listed(request, base: 2000)
        let outcome = try MarketFixtures.buy(state, id, buyer: tenant, today: 3, base: 2000).get()
        let lease = try XCTUnwrap(outcome.state.leases.first)
        XCTAssertEqual(lease.landlord, landlord)
        XCTAssertEqual(lease.tenant, tenant)
        XCTAssertEqual(lease.monthlyRent, 2000)
        XCTAssertEqual(lease.termMonths, 12)
        XCTAssertEqual(lease.nextRentDueDay, 33)
        XCTAssertEqual(MarketFixtures.moves(outcome.effects, .rent), [MoneyMove(from: tenant, to: landlord, amount: 2000, category: .rent)])
        XCTAssertTrue(MarketFixtures.moves(outcome.effects, .saleFee).isEmpty)
        XCTAssertFalse(outcome.effects.contains { if case .assetsTransferred = $0 { return true } else { return false } })
    }

    func testRentedBuildingCannotBeRentedAgain() throws {
        let state = try rented()
        let again = ListingRequest(seller: landlord, kind: .buildingForRent, countryCode: "NO", assets: [building], unitPrice: 2000, leaseTermMonths: 6)
        XCTAssertEqual(ListingActions.list(state: state, request: again, today: 1, basePrice: 2000), .failure(.alreadyLeased))
    }

    func testNoSubletting() throws {
        let state = try rented()
        let sublet = ListingRequest(seller: tenant, kind: .buildingForRent, countryCode: "NO", assets: [building], unitPrice: 2000, leaseTermMonths: 6)
        XCTAssertEqual(ListingActions.list(state: state, request: sublet, today: 1, basePrice: 2000), .failure(.tenantCannotList))
        let sale = ListingRequest(seller: tenant, kind: .buildingForSale, countryCode: "NO", assets: [building], unitPrice: 2000)
        XCTAssertEqual(ListingActions.list(state: state, request: sale, today: 1, basePrice: 2000), .failure(.tenantCannotList))
    }

    func testRentPaidWhenDueAndNotBefore() throws {
        let state = try rented()
        XCTAssertEqual(LeaseActions.collectRent(state: state, leaseID: 1, today: 29, tenantFunds: 5000), .failure(.rentNotDue))
        let outcome = try LeaseActions.collectRent(state: state, leaseID: 1, today: 30, tenantFunds: 5000).get()
        XCTAssertEqual(MarketFixtures.moves(outcome.effects, .rent), [MoneyMove(from: tenant, to: landlord, amount: 2000, category: .rent)])
        XCTAssertEqual(outcome.state.lease(1)?.nextRentDueDay, 60)
        XCTAssertEqual(outcome.state.lease(1)?.missedPayments, 0)
    }

    func testMissedRentCountsAndNotifiesLandlord() throws {
        let state = try rented()
        let outcome = try LeaseActions.collectRent(state: state, leaseID: 1, today: 30, tenantFunds: 0).get()
        XCTAssertEqual(outcome.state.lease(1)?.missedPayments, 1)
        XCTAssertTrue(MarketFixtures.moves(outcome.effects, .rent).isEmpty)
        XCTAssertTrue(outcome.effects.contains(.notice(MarketNotice(recipient: landlord, kind: .rentMissed, listingID: nil, leaseID: 1))))
    }

    func testEvictionOnlyAfterTwoMissedPaymentsAndOnlyByLandlord() throws {
        var state = try rented()
        XCTAssertEqual(LeaseActions.evict(state: state, leaseID: 1, by: landlord), .failure(.evictionNotAllowed))
        state = try LeaseActions.collectRent(state: state, leaseID: 1, today: 30, tenantFunds: 0).get().state
        XCTAssertEqual(LeaseActions.evict(state: state, leaseID: 1, by: landlord), .failure(.evictionNotAllowed))
        state = try LeaseActions.collectRent(state: state, leaseID: 1, today: 60, tenantFunds: 0).get().state
        XCTAssertEqual(LeaseActions.evict(state: state, leaseID: 1, by: tenant), .failure(.notALeaseParty))
        let evicted = try LeaseActions.evict(state: state, leaseID: 1, by: landlord).get()
        XCTAssertTrue(evicted.state.leases.isEmpty)
        XCTAssertTrue(evicted.effects.contains { if case .leaseEnded(_, .evicted) = $0 { return true } else { return false } })
    }

    func testMissedRentIsCarriedAsArrearsAndPaidFirst() throws {
        var state = try rented()
        state = try LeaseActions.collectRent(state: state, leaseID: 1, today: 30, tenantFunds: 0).get().state
        XCTAssertEqual(state.lease(1)?.arrears, 2000)
        state = try LeaseActions.collectRent(state: state, leaseID: 1, today: 60, tenantFunds: 0).get().state
        XCTAssertEqual(state.lease(1)?.arrears, 4000)
        XCTAssertEqual(state.lease(1)?.missedPayments, 2)
        let paid = try LeaseActions.collectRent(state: state, leaseID: 1, today: 90, tenantFunds: 7000).get()
        XCTAssertEqual(MarketFixtures.moves(paid.effects, .rent), [MoneyMove(from: tenant, to: landlord, amount: 6000, category: .rent)])
        XCTAssertEqual(paid.state.lease(1)?.arrears, 0)
        XCTAssertEqual(paid.state.lease(1)?.missedPayments, 0)
    }

    func testPartialPaymentSettlesArrearsBeforeCurrentRent() throws {
        var state = try rented()
        state = try LeaseActions.collectRent(state: state, leaseID: 1, today: 30, tenantFunds: 0).get().state
        let partial = try LeaseActions.collectRent(state: state, leaseID: 1, today: 60, tenantFunds: 3000).get()
        XCTAssertEqual(partial.state.lease(1)?.arrears, 1000)
        XCTAssertEqual(partial.state.lease(1)?.missedPayments, 2)
        XCTAssertEqual(MarketFixtures.moves(partial.effects, .rent).first?.amount, 3000)
    }

    func testPaymentResetsMissedCounter() throws {
        var state = try rented()
        state = try LeaseActions.collectRent(state: state, leaseID: 1, today: 30, tenantFunds: 0).get().state
        state = try LeaseActions.collectRent(state: state, leaseID: 1, today: 60, tenantFunds: 9000).get().state
        XCTAssertEqual(state.lease(1)?.missedPayments, 0)
    }

    func testNoticeEndsLeaseOneMonthLaterOnceTermIsOver() throws {
        let state = try rented(term: 2)
        let late = try LeaseActions.giveNotice(state: state, leaseID: 1, by: tenant, today: 100).get()
        XCTAssertEqual(late.state.lease(1)?.endsOnDay, 130)
        XCTAssertEqual(late.state.lease(1)?.noticeGivenBy, .tenant)
        XCTAssertTrue(late.effects.contains(.notice(MarketNotice(recipient: landlord, kind: .leaseNoticeGiven, listingID: nil, leaseID: 1))))
        XCTAssertEqual(LeaseActions.settleEnded(state: late.state, today: 129).state.leases.count, 1)
        XCTAssertTrue(LeaseActions.settleEnded(state: late.state, today: 130).state.leases.isEmpty)
    }

    func testNoticeDuringFixedTermCannotEndBeforeTerm() throws {
        let state = try rented(term: 12)
        let outcome = try LeaseActions.giveNotice(state: state, leaseID: 1, by: landlord, today: 10).get()
        XCTAssertEqual(outcome.state.lease(1)?.endsOnDay, 360)
        XCTAssertEqual(outcome.state.lease(1)?.noticeGivenBy, .landlord)
    }

    func testNoticeRulesForStrangersAndRepeats() throws {
        let state = try rented()
        XCTAssertEqual(LeaseActions.giveNotice(state: state, leaseID: 1, by: MarketFixtures.carol, today: 5), .failure(.notALeaseParty))
        let given = try LeaseActions.giveNotice(state: state, leaseID: 1, by: tenant, today: 5).get().state
        XCTAssertEqual(LeaseActions.giveNotice(state: given, leaseID: 1, by: landlord, today: 6), .failure(.noticeAlreadyGiven))
        XCTAssertEqual(LeaseActions.giveNotice(state: state, leaseID: 9, by: tenant, today: 5), .failure(.leaseNotFound))
    }
}
