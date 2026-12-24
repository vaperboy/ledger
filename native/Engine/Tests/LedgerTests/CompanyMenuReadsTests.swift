import XCTest
import GameCore
import Countries
import Finance
import Businesses
import Simulation

final class CompanyMenuReadsTests: XCTestCase {
    private func cafe() throws -> (GameEngine, Int) {
        try CustomersCompetitionTests().engineWithCafe(weeks: 2)
    }

    func testAPreviewGivesEngineFiguresAndAddsNothing() throws {
        let (e, id) = try cafe()
        let before: [SalesItem] = e.salesItems(companyID: id)
        var tried = 0
        for o in e.newItemOptions(companyID: id, isService: false).options {
            let p = try XCTUnwrap(e.newItemPreview(companyID: id, name: o.name, isService: false, retailID: nil))
            guard p.refusal == nil else { continue }
            tried += 1
            XCTAssertGreaterThan(p.marketPrice, 0, o.name)
            XCTAssertGreaterThan(p.unitCost, 0, o.name)
            XCTAssertEqual(p.prices.count, 12)
            XCTAssertEqual(p.weeklyUnits.count, 12)
            XCTAssertGreaterThanOrEqual(p.weeklyUnits.first ?? 0, p.weeklyUnits.last ?? 0, o.name)
        }
        XCTAssertGreaterThan(tried, 0)
        XCTAssertEqual(e.salesItems(companyID: id), before)
    }

    func testAPreviewSaysWhyItCannotBeAdded() throws {
        let (e, id) = try cafe()
        let name: String = try XCTUnwrap(e.salesItems(companyID: id).first?.name)
        XCTAssertNotNil(e.newItemPreview(companyID: id, name: name, isService: false, retailID: nil)?.refusal)
    }

    func testAnOfferedContractIsARequestAndSigningItEndsIt() throws {
        var (e, id) = try cafe()
        e.update { s, _, _ in
            s.addMessage(from: "Green Fork", title: "Lunches", body: "", companyID: id, status: "open",
                         options: [.object(["l": "Sign"]), .object(["l": "Say no"])], action: VolumeContracts.action,
                         data: .object(["name": "Lunches", "who": "Green Fork", "u": 60, "d": 0.08, "wk": 26, "pay": 2, "cr": 0.8]))
        }
        let request = try XCTUnwrap(e.businessRequests(companyID: id).first)
        XCTAssertEqual(request.customer, "Green Fork")
        XCTAssertEqual(request.discountPercent, 8, accuracy: 0.001)
        XCTAssertEqual(request.weeks, 26)
        XCTAssertEqual(request.declineLabel, "Say no")
        XCTAssertGreaterThan(request.monthly ?? 0, 0)
        XCTAssertTrue(e.answer(messageID: request.id, option: 0))
        XCTAssertTrue(e.businessRequests(companyID: id).isEmpty)
        XCTAssertEqual(e.volumeContracts(companyID: id).count, 1)
    }

    func testAnAccountsMonthlyValueComesFromItsLastOrders() throws {
        var (e, id) = try cafe()
        e.update { s, _, _ in
            guard let i = s.companyIndex(id) else { return }
            s.companies[i].set("accts", .array([.object(["id": 1, "name": "Acme", "lastU": 10, "lastPm": 0.9])]))
        }
        XCTAssertGreaterThan(e.accountMonthly(companyID: id, accountID: 1) ?? 0, 0)
        XCTAssertNil(e.accountMonthly(companyID: id, accountID: 2))
    }
}
