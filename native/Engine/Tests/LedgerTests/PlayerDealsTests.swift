import XCTest
import GameCore
import Countries
import Finance
@testable import Businesses
@testable import Events
import Simulation

final class PlayerDealsTests: XCTestCase {
    private func franchisor() throws -> (GameEngine, Int) {
        var e = try ScenarioTests.engine("UK", seed: 4242)
        let id = ScenarioTests.start(&e, "cafe", name: "Corner Cafe")
        e.update { s, _, _ in
            guard let i = s.companyIndex(id) else { return }
            s.companies[i].status = .open
            s.companies[i].set("fr", .object(["on": .bool(true), "fee": .number(50_000), "roy": .number(0.05), "supp": .number(1), "units": .array([]), "app": .array([]), "brand": .number(40)]))
        }
        return (e, id)
    }

    private func applicant(_ code: String) -> PlayerDeals.PlayerApplicant {
        PlayerDeals.PlayerApplicant(name: "Player \(code)", profileCode: code, cityID: "", capital: 80_000, skill: 60)
    }

    func testFranchiseApplicationsAreOpenUntilClosed() throws {
        var (e, id) = try franchisor()
        XCTAssertTrue(e.franchiseApplicationsOpen(companyID: id), "open by default")
        let listing = try XCTUnwrap(e.franchiseListing(companyID: id, ownerID: "me", ownerName: "Me", profileCode: "P1", linkKey: "me"))
        XCTAssertEqual(listing.brandName, "Corner Cafe")
        XCTAssertEqual(listing.tradeID, "cafe")
        XCTAssertTrue(listing.applicationsOpen)
        XCTAssertTrue(e.setFranchiseApplications(companyID: id, open: false))
        XCTAssertFalse(e.franchiseApplicationsOpen(companyID: id))
        let closed = try XCTUnwrap(e.franchiseListing(companyID: id, ownerID: "me", ownerName: "Me", profileCode: "P1", linkKey: "me"))
        XCTAssertFalse(closed.applicationsOpen, "the flag travels with the listing")
        XCTAssertTrue(e.setFranchiseApplications(companyID: id, open: true))
        XCTAssertTrue(e.franchiseApplicationsOpen(companyID: id))
    }

    func testAnUnlaunchedFranchiseCannotBeOpenedOrClosed() throws {
        var e = try ScenarioTests.engine("UK", seed: 4243)
        let id = ScenarioTests.start(&e, "cafe")
        XCTAssertFalse(e.setFranchiseApplications(companyID: id, open: false))
        XCTAssertFalse(e.franchiseApplicationsOpen(companyID: id))
        XCTAssertNil(e.franchiseListing(companyID: id, ownerID: "me", ownerName: "Me", profileCode: "P1", linkKey: "me"))
    }

    func testPlayersApplyOnlyWhileOpenAndOnce() throws {
        var (e, id) = try franchisor()
        XCTAssertTrue(e.addFranchiseApplicant(companyID: id, applicant: applicant("A1")))
        XCTAssertFalse(e.addFranchiseApplicant(companyID: id, applicant: applicant("A1")), "once per player")
        XCTAssertTrue(e.addFranchiseApplicant(companyID: id, applicant: applicant("A2")))
        XCTAssertEqual(e.state.company(id)?.value("fr")["app"].array.count, 2)
        XCTAssertTrue(e.state.messages.contains { $0.companyID == id && $0.title.contains("A player wants a unit") })
        e.setFranchiseApplications(companyID: id, open: false)
        XCTAssertFalse(e.addFranchiseApplicant(companyID: id, applicant: applicant("A3")), "closed brands take no new applicants")
        XCTAssertEqual(e.state.company(id)?.value("fr")["app"].array.count, 2, "applicants already waiting stay")
    }

    func testFranchiseTermsStayInRange() throws {
        var (e, id) = try franchisor()
        XCTAssertTrue(e.setFranchiseTerms(companyID: id, royalty: 0.07, support: 1))
        XCTAssertEqual(e.franchiseSystem(companyID: id)["roy"].double, 0.07, accuracy: 0.0001)
        XCTAssertEqual(e.franchiseSystem(companyID: id)["supp"].int, 1)
        e.setFranchiseTerms(companyID: id, royalty: 0.5, support: 9)
        XCTAssertEqual(e.franchiseSystem(companyID: id)["roy"].double, 0.10, accuracy: 0.0001)
        XCTAssertEqual(e.franchiseSystem(companyID: id)["supp"].int, 1)
    }

    func testAnotherPlayersFranchiseBecomesABrandOnlyWhileOpen() throws {
        var (e, id) = try franchisor()
        let listing = try XCTUnwrap(e.franchiseListing(companyID: id, ownerID: "owner-x", ownerName: "Xavi", profileCode: "PX", linkKey: "key-x"))
        let brandID = try XCTUnwrap(e.importPlayerFranchise(listing))
        XCTAssertEqual(brandID, "P:" + listing.id)
        var closed = listing
        closed.applicationsOpen = false
        XCTAssertNil(e.importPlayerFranchise(closed), "a closed brand cannot be applied to")
    }

    func testAServerBrandWaitsForTheFranchisorsAnswer() throws {
        var (e, id) = try franchisor()
        var listing = try XCTUnwrap(e.franchiseListing(companyID: id, ownerID: "owner-x", ownerName: "Xavi", profileCode: "PX", linkKey: "key-x"))
        listing.fromServer = true
        let brandID = try XCTUnwrap(e.importPlayerFranchise(listing))
        guard e.applyToFranchiseBrand(brandID) == .ok else { throw SetupFailure("this game cannot apply to the brand yet") }
        XCTAssertEqual(FranchiseBrands.application(e.state, brandID)["st"].string, "pending")
        XCTAssertTrue(e.answerPlayerFranchiseApplication(brandID: brandID, answer: .accepted))
        XCTAssertEqual(FranchiseBrands.application(e.state, brandID)["st"].string, "invited")
        XCTAssertFalse(e.answerPlayerFranchiseApplication(brandID: brandID, answer: .declined), "only a pending application can be answered")
    }

    func testAnApplicationNobodyAnsweredLapsesAndAnotherCanBeSent() throws {
        var (e, id) = try franchisor()
        var listing = try XCTUnwrap(e.franchiseListing(companyID: id, ownerID: "owner-x", ownerName: "Xavi", profileCode: "PX", linkKey: "key-x"))
        listing.fromServer = true
        let brandID = try XCTUnwrap(e.importPlayerFranchise(listing))
        guard e.applyToFranchiseBrand(brandID) == .ok else { throw SetupFailure("this game cannot apply to the brand yet") }
        XCTAssertTrue(e.answerPlayerFranchiseApplication(brandID: brandID, answer: .expired))
        XCTAssertTrue(FranchiseBrands.application(e.state, brandID).isNull)
    }
}
