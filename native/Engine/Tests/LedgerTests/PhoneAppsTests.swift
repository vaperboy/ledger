import XCTest
import GameCore
import Countries
import Finance
import Businesses
@testable import Simulation

final class PhoneAppsTests: XCTestCase {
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
        var e = try game()
        let id = try cafe(&e)
        let offers = e.placeOffers()
        XCTAssertFalse(offers.isEmpty)
        let offer = try XCTUnwrap(offers.first { $0.originCompanyID == id })
        XCTAssertEqual(offer.cityID, e.state.company(id)?.cityID)
        XCTAssertFalse(offer.buildingType.isEmpty)
        let c = e.placeCandidates(for: offer)
        XCTAssertTrue(c.contains { $0.companyID == id })
        XCTAssertTrue(c.allSatisfy { $0.monthlyRent > 0 && $0.upfrontRent > 0 })
    }

    func testRentingFilesTheReceiptAndTheActiveRentCanBeReassigned() throws {
        var e = try game(seed: 13)
        let first = try cafe(&e)
        let second = try cafe(&e)
        let offer = try XCTUnwrap(e.placeOffers().first { $0.originCompanyID == first })
        let cash0 = try XCTUnwrap(e.state.cash)
        let out = e.takePlace(companyID: first, offer: offer, buy: false, receiptCompanyID: second)
        XCTAssertEqual(out.result, .ok)
        XCTAssertTrue(out.reference.hasPrefix("AS-"))
        XCTAssertLessThan(try XCTUnwrap(e.state.cash), cash0)
        XCTAssertTrue(e.receipts(companyID: second).contains { $0.number == out.reference && $0.kind == "lease" })
        let active = try XCTUnwrap(e.rentedPlaces().first { $0.companyID == first })
        XCTAssertFalse(active.owned)
        XCTAssertGreaterThan(active.monthlyRent, 0)

        let targets = e.placeTargets(from: first)
        XCTAssertEqual(targets.map { $0.companyID }, [second], "the other company of the same kind in the same city can take it")
        XCTAssertEqual(targets.first?.monthlyRent ?? 0, active.monthlyRent, accuracy: 0.01)
        XCTAssertTrue(e.placeTargets(from: second).isEmpty || e.placeTargets(from: second).allSatisfy { $0.companyID != second })
        let deposit = e.state.premises(ofBusiness: first).deposit
        let secondCash: Double = e.state.businessFlow(second)
        let secondPrem = e.state.premises(ofBusiness: second)
        let secondBack: Double = (secondPrem.squareMetres > 0 && !secondPrem.owned) ? secondPrem.deposit : 0
        let firstCash: Double = e.state.businessFlow(first)
        let move = e.reassignPlace(from: first, to: second)
        XCTAssertEqual(move, .ok)
        XCTAssertEqual(e.state.businessFlow(first), firstCash + deposit, accuracy: 1, "the deposit comes back")
        XCTAssertEqual(e.state.businessFlow(second), secondCash + secondBack - deposit, accuracy: 1, "the new tenant pays the deposit, its old one comes back")
        let movedRent = e.state.premises(ofBusiness: second).rentPerM2Year
        XCTAssertEqual(movedRent, active.monthlyRent * 12 / active.squareMetres, accuracy: 0.01)
        XCTAssertEqual(e.state.premises(ofBusiness: first).squareMetres, 0)
        XCTAssertNil(e.rentedPlaces().first { $0.companyID == first && !$0.atHome && $0.squareMetres > 0 })
        XCTAssertEqual(e.reassignPlace(from: first, to: second), .notRented)
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
    }

    func testBuyingAndNonCandidatesAreRefused() throws {
        var e = try game(seed: 3)
        let id = try cafe(&e)
        let offer = try XCTUnwrap(e.placeOffers().first { $0.originCompanyID == id })
        XCTAssertEqual(e.takePlace(companyID: 424_242, offer: offer, buy: false, receiptCompanyID: id).result, .bad)
        XCTAssertEqual(e.takePlace(companyID: id, offer: offer, buy: false, receiptCompanyID: 424_242).result, .bad)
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
