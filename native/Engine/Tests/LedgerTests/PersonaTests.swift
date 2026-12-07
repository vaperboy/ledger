import XCTest
import GameCore
import Countries
import Finance
@testable import Businesses
@testable import Simulation

final class PersonaTests: XCTestCase {
    private let anonymous: Set<String> = ["Private seller", "Used-equipment dealer", "Online marketplace", "Closing-down sale", "Auction house",
                                          "An independent garage", "The bank", "A large buyer", "Market"]

    private func game(_ trade: String, seed: Int = 7) throws -> (GameEngine, Int) {
        var e = try GameEngine.newGame(countryCode: "UK", playerName: "Tester", seed: seed)
        e.update { s, _, _ in Ledger.move(&s, .me, 900_000_000, why: "Test funds"); s.rest["ldr"] = nil }
        guard case .success(let id) = e.startCompany(tradeID: trade, cityID: e.state.player.cityID) else { throw SetupFailure("no company") }
        _ = e.quickSetup(companyID: id)
        _ = e.openCompany(companyID: id)
        return (e, id)
    }

    private func assertNamed(_ p: Persona?, _ what: String, file: StaticString = #filePath, line: UInt = #line) {
        guard let p else { return XCTFail("\(what) has no persona", file: file, line: line) }
        XCTAssertTrue(p.isNamed, "\(what): \(p)", file: file, line: line)
        XCTAssertFalse(anonymous.contains(p.name), "\(what) is anonymous: \(p.name)", file: file, line: line)
        XCTAssertTrue(p.name.contains(" "), "\(what) has a first and last name: \(p.name)", file: file, line: line)
    }

    func testEveryMarketplaceListingComesFromANamedPersona() throws {
        let (e, id) = try game("usedcar")
        let listings = e.marketplaceListings(forCompany: id)
        XCTAssertFalse(listings.isEmpty)
        for l in listings {
            assertNamed(l.seller, "listing \(l.id)")
            XCTAssertEqual(l.sellerName, l.seller.name)
            XCTAssertTrue(l.seller.isLocal)
        }
        let (again, againID) = try game("usedcar")
        XCTAssertEqual(again.marketplaceListings(forCompany: againID).map { $0.seller }, listings.map { $0.seller })
    }

    func testTheOpenMarketSupplierIsANamedPersona() throws {
        let (e, id) = try game("bakery")
        let offers = e.supplyLines(companyID: id).flatMap { $0.rows }.flatMap { $0.offers }.filter { $0.isNone }
        XCTAssertFalse(offers.isEmpty)
        for o in offers {
            assertNamed(o.persona, "open market row \(o.id)")
            XCTAssertEqual(o.owner, o.persona?.name)
        }
    }

    func testBulkOrdersNameTheBuyer() throws {
        let country = try GameEngine.newGame(countryCode: "UK", playerName: "Tester", seed: 3).personaCountry()
        let local = DeskIncoming(kind: .volume, buyerKey: "b1:own.1", buyerName: "Harbour Foods", buyerIsPlayer: false)
        assertNamed(local.persona(country), "bulk order without a server person")
        XCTAssertEqual(local.persona(country).company, "Harbour Foods")
        let bot = DeskIncoming(kind: .account, buyerKey: "u:own.1", buyerName: "Lund Trading", buyerIsPlayer: false,
                               buyerPersonID: "7f1c2a7e-2d6b-4a8e-9c7d-1b2a3c4d5e6f", buyerPerson: "Ingrid Lund")
        XCTAssertEqual(bot.persona(country), Persona(id: "7f1c2a7e-2d6b-4a8e-9c7d-1b2a3c4d5e6f", name: "Ingrid Lund", company: "Lund Trading", trade: "Buyer", countryCode: country.code))
        var r = DeskRequest(id: "1", buyerKey: "u:own.1", buyerName: "Lund Trading", product: "p", quantity: 2, offered: 10, weeks: 4, receivedWeek: 1)
        r.buyerPersonID = "x"; r.buyerPerson = "Ingrid Lund"
        XCTAssertEqual(DeskRequest(json: r.json).persona(country), r.persona(country))
    }

    func testTendersGaragesAndLoansHaveAContact() throws {
        let (e, id) = try game("usedcar")
        let t = ProjectTenders.Tender(raw: ["id": .number(5), "buyer": .string("The county council"), "cc": .string("UK"), "bk": .string("county")])
        let c = ProjectTenders.contact(t, countries: e.data.countries, home: e.state.homeCountryCode)
        assertNamed(c, "tender")
        XCTAssertEqual(c.company, "The county council")
        let co = try XCTUnwrap(e.state.company(id))
        let garage = UsedCarDealer.repairOffer(e.state, company: co, need: 1_000, data: e.data)
        assertNamed(garage.contact, "garage")
        XCTAssertEqual(garage.supplierName, garage.contact?.company)
        assertNamed(e.loanOfficer(), "loan officer")
    }
}
