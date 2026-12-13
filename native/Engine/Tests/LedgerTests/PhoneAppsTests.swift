import XCTest
import GameCore
import Countries
import Finance
import Businesses
import PlayerMarket
@testable import Simulation

final class PhoneAppsTests: XCTestCase {
    private func marketCafe() throws -> (GameEngine, Int) {
        var e = try MarketTestSupport.engine(country: "UK", seed: 7)
        guard case .success(let probe) = e.startCompany(tradeID: "cafe", cityID: e.state.player.cityID), let co = e.state.company(probe), let bd = e.data.catalog[co.type],
              let kind = PlaceMarket.placeKind(co, bd) else { throw SetupFailure("no cafe") }
        let rent = e.state.marketWorld.market.listings.first { l in
            guard l.kind == .buildingForRent, let ref = l.assets.first, let r = e.state.holdings.record(ref) else { return false }
            return r.detail[BuildingDetail.placeKind]?.string == kind && r.detail[BuildingDetail.country]?.string == "UK"
        }
        let record = try XCTUnwrap(rent.flatMap { l in l.assets.first.flatMap { e.state.holdings.record($0) } }, "the market has no premises for a cafe in the UK")
        guard case .success(let id) = e.startCompany(tradeID: "cafe", cityID: record.detail[BuildingDetail.city]?.string ?? "") else { throw SetupFailure("no cafe in the listing city") }
        return (e, id)
    }
    private func game(seed: Int = 7) throws -> GameEngine {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: seed)
        e.update { s, _, _ in Ledger.move(&s, 500_000_000, why: "Test funds") }
        return e
    }

    private func cafe(_ e: inout GameEngine, funds: Double = 60_000_000) throws -> Int {
        guard case .success(let id) = e.startCompany(tradeID: "cafe", cityID: e.state.player.cityID) else { throw SetupFailure("no cafe") }
        return id
    }

    func testNewKeysExistOnlyOnceUsedAndSavesRoundTrip() throws {
        var e = try game()
        let id = try cafe(&e)
        for key in ["ord", "polNo"] { XCTAssertNil(e.state.company(id)?.raw[key], "\(key) is absent until something is recorded") }
        let data = try JSONEncoder().encode(e.state)
        let back = try JSONDecoder().decode(GameState.self, from: data)
        XCTAssertEqual(back.company(id)?.value("rcpt"), e.state.company(id)?.value("rcpt"))
    }

    func testBankDetailsAreRealAndStable() throws {
        var e = try game()
        let id = try cafe(&e)
        let a = try XCTUnwrap(e.bankPaymentDetails(companyID: id))
        let b = try XCTUnwrap(e.bankPaymentDetails(companyID: id))
        XCTAssertEqual(a, b)
        XCTAssertEqual(a.holder, e.state.company(id)?.name)
        XCTAssertEqual(a.accountNumber.count, 9, "two groups of four digits")
        XCTAssertNil(e.bankPaymentDetails(companyID: 999_999))
    }

    func testPlaceFeedHasListingsAndCandidatesAreSameKindAndCity() throws {
        var (e, id) = try marketCafe()
        let offers = e.placeOffers()
        XCTAssertFalse(offers.isEmpty)
        let offer = try XCTUnwrap(offers.first { $0.originCompanyID == id && !$0.isSale })
        XCTAssertEqual(offer.cityID, e.state.company(id)?.cityID)
        XCTAssertFalse(offer.buildingType.isEmpty)
        let c = e.placeCandidates(for: offer)
        XCTAssertTrue(c.contains { $0.companyID == id })
        XCTAssertTrue(c.allSatisfy { $0.monthlyRent > 0 && $0.upfrontRent > 0 })
    }

    func testRentingFilesTheReceiptAndTheActiveRentCanBeReassigned() throws {
        var (e, first) = try marketCafe()
        guard case .success(let second) = e.startCompany(tradeID: "cafe", cityID: try XCTUnwrap(e.state.company(first)?.cityID)) else { throw SetupFailure("no second cafe") }
        let offer = try XCTUnwrap(e.placeOffers().first { $0.originCompanyID == first && !$0.isSale })
        let cash0 = e.state.cash
        let out = e.takePlace(companyID: first, offer: offer, buy: false, receiptCompanyID: second)
        XCTAssertEqual(out.result, .ok)
        XCTAssertTrue(out.reference.hasPrefix("AS-"))
        XCTAssertLessThanOrEqual(cash0 - e.state.cash, offer.price + 1)
        XCTAssertGreaterThan(cash0 - e.state.cash, 0)
        XCTAssertTrue(e.receipts(companyID: second).contains { $0.number == out.reference && $0.kind == "lease" })
        let active = try XCTUnwrap(e.rentedPlaces().first { $0.companyID == first })
        XCTAssertFalse(active.owned)
        XCTAssertEqual(active.monthlyRent, offer.price, accuracy: 0.01)
        XCTAssertEqual(e.placeTargets(from: first).map { $0.companyID }, [second])
        XCTAssertEqual(e.reassignPlace(from: first, to: second), .ok)
        XCTAssertEqual(e.state.premises(ofBusiness: first).squareMetres, 0)
        XCTAssertEqual(e.reassignPlace(from: first, to: second), .notRented)
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
    }

    func testNonCandidatesAndBuyingARentalAreRefused() throws {
        var (e, id) = try marketCafe()
        let offer = try XCTUnwrap(e.placeOffers().first { $0.originCompanyID == id && !$0.isSale })
        XCTAssertEqual(e.takePlace(companyID: 424_242, offer: offer, buy: false, receiptCompanyID: id).result, .bad)
        XCTAssertEqual(e.takePlace(companyID: id, offer: offer, buy: false, receiptCompanyID: 424_242).result, .bad)
        XCTAssertEqual(e.takePlace(companyID: id, offer: offer, buy: true, receiptCompanyID: id).result, .bad)
        XCTAssertEqual(PlaceMarket.category(kind: "office", squareMetres: 30), .offices)
        XCTAssertEqual(PlaceMarket.category(kind: "shop", squareMetres: 80), .shops)
        XCTAssertEqual(PlaceMarket.category(kind: "shop", squareMetres: 900), .retail)
        XCTAssertEqual(PlaceMarket.category(kind: "warehouse", squareMetres: 100), .retail)
    }

    func testPolicyGetsANumberWhenSwitchedOnAndReceiptsGoToTheChosenCompany() throws {
        var e = try game(seed: 21)
        let id = try cafe(&e)
        e.prepareAdvisers(companyID: id)
        let insurer = try XCTUnwrap(e.adviserChoices(companyID: id, kind: .insurer).first)
        XCTAssertEqual(e.chooseAdviser(companyID: id, kind: .insurer, providerID: insurer.id), .done)
        guard let policy = e.coverageOverview(companyID: id)?.policies.first(where: { !$0.isOn }) else { throw XCTSkip("every policy is already on") }
        XCTAssertNil(e.policyRecord(companyID: id, product: policy.id))
        let out = e.buyInsurance(companyID: id, product: policy.id, receiptCompanyID: id)
        XCTAssertEqual(out.result, .done)
        XCTAssertTrue(out.number.hasPrefix("AT-"))
        XCTAssertGreaterThan(out.yearlyCost, 0)
        XCTAssertEqual(e.policyRecord(companyID: id, product: policy.id)?.number, out.number, "the number is a stored record")
        XCTAssertTrue(e.receipts(companyID: id).contains { $0.number == out.number && $0.kind == "policy" })
        XCTAssertEqual(e.buyInsurance(companyID: id, product: policy.id, receiptCompanyID: id).result, .unknown)
        XCTAssertEqual(e.toggleInsurancePolicy(companyID: id, product: policy.id), .done)
        XCTAssertNil(e.policyRecord(companyID: id, product: policy.id))
        let other = try cafe(&e)
        XCTAssertEqual(e.buyInsurance(companyID: other, product: policy.id, receiptCompanyID: other).result, .done)
        XCTAssertEqual(e.state.company(other)?.value("insr")["name"].string, "Atlas Insurance")
    }
}
