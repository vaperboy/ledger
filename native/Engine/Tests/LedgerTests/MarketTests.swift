import XCTest
import GameCore
import Countries
import Finance
import Businesses
import Simulation

final class MarketTests: XCTestCase {
    private func cafe(_ e: inout GameEngine) throws -> Int {
        e.update { s, _, _ in Ledger.move(&s, 60_000_000, why: "Test funds") }
        let res = e.startCompany(tradeID: "cafe", cityID: e.state.player.cityID)
        guard case .success(let id) = res else { throw SetupFailure("could not start: \(res)") }
        return id
    }

    func testPremisesCanBeChosenAndMovedBetween() throws {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 7)
        let id = try cafe(&e)
        XCTAssertFalse(e.equipmentNeeds(companyID: id).isEmpty)
        let listings = e.premisesListings(companyID: id)
        XCTAssertEqual(listings.count, 5)
        XCTAssertEqual(e.takePremises(companyID: id, listing: listings[1]), .ok)
        XCTAssertEqual(e.state.premises(ofBusiness: id).building, listings[1].building)
        XCTAssertEqual(e.takePremises(companyID: id, listing: listings[3]), .ok, "moving returns the old deposit")
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
    }

    func testMachinesAreBoughtAtTheMarketPriceAndListedWhenSold() throws {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 7)
        let id = try cafe(&e)
        let item = try XCTUnwrap(e.equipmentNeeds(companyID: id).first { !$0.isVehicle && !$0.isSoftware && $0.kind != "svc" })
        let n0 = e.state.equipmentRecords(of: id)[item.equipmentID]["n"].double
        let cash0 = e.state.cash
        XCTAssertEqual(e.buyEquipmentItem(companyID: id, equipmentID: item.equipmentID, quantity: 2), .ok)
        XCTAssertEqual(e.state.equipmentRecords(of: id)[item.equipmentID]["n"].double, n0 + 2)
        XCTAssertEqual(cash0 - e.state.cash, e.equipmentPrice(companyID: id, equipmentID: item.equipmentID) * 2, accuracy: 1)
        let owned = try XCTUnwrap(e.ownedEquipment(companyID: id).first { $0.equipmentID == item.equipmentID })
        XCTAssertEqual(owned.units.count, Int(n0) + 2)
        let unit = try XCTUnwrap(owned.units.last)
        XCTAssertNotNil(e.sellEquipmentUnit(companyID: id, equipmentID: item.equipmentID, unitID: unit.id).listingID)
        XCTAssertEqual(e.state.equipmentRecords(of: id)[item.equipmentID]["n"].double, n0 + 1)
        for _ in 0..<(6 * 7) { _ = e.nextDay() }
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
    }

    func testVehiclesAreBoughtThroughTheMarketToo() throws {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 9)
        e.update { s, _, _ in Ledger.move(&s, 80_000_000, why: "Test funds") }
        guard case .success(let id) = e.startCompany(tradeID: "taxi", cityID: e.state.player.cityID) else { throw SetupFailure("no taxi") }
        let car = try XCTUnwrap(e.equipmentNeeds(companyID: id).first { $0.isVehicle })
        let v0 = e.state.vehicles(of: id).count
        XCTAssertEqual(e.buyEquipmentItem(companyID: id, equipmentID: car.equipmentID), .ok)
        XCTAssertEqual(e.buyEquipmentItem(companyID: id, equipmentID: car.equipmentID), .ok)
        XCTAssertEqual(e.state.vehicles(of: id).count, v0 + 2)
        for _ in 0..<(6 * 7) { _ = e.nextDay() }
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
    }

    func testLuxuryBuyHoldEarnAndSell() throws {
        var e = try GameEngine.newTestGame(countryCode: "NO", playerName: "T", seed: 4)
        e.update { s, _, _ in Ledger.move(&s, 600_000_000, why: "Test funds") }
        let nw0 = e.netWorth.total
        XCTAssertEqual(e.buyLuxury(itemID: "j1"), .ok)
        XCTAssertEqual(e.buyLuxury(itemID: "e2"), .ok)
        XCTAssertEqual(e.buyLuxury(itemID: "nope"), .unknownItem)
        XCTAssertEqual(e.luxuryPieces.count, 2)
        XCTAssertGreaterThan(e.luxuryValue, 300_000_000)
        XCTAssertLessThan(abs(e.netWorth.total - nw0), 1, "buying changes cash into the piece at the same value")
        let jet = try XCTUnwrap(e.luxuryPieces.first { $0.item.id == "j1" })
        e.setLuxuryUse(pieceID: jet.id, use: "charter")
        let cash0 = e.state.cash
        for _ in 0..<(30 * 7) { _ = e.nextDay() }
        XCTAssertNotEqual(e.state.cash, cash0)
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
        XCTAssertGreaterThan(e.sellLuxury(pieceID: jet.id), 0)
        XCTAssertEqual(e.luxuryPieces.count, 1)
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
    }

    func testCompanyCarCountsInTheCompanyNotInPersonalWorth() throws {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 7)
        let id = try cafe(&e)
        e.update { s, _, _ in Ledger.moveRaw(&s, 20_000_000, businessID: id) ; Ledger.moveRaw(&s, -20_000_000) }
        e.update { s, _, _ in s.companies[s.companyIndex(id)!].status = .open }
        guard let c = e.luxuryCompanies(itemID: "c15").first(where: { $0.id == id }) else { throw SetupFailure("company not eligible") }
        XCTAssertEqual(e.buyLuxury(itemID: "c15", throughCompany: c.id), .ok)
        XCTAssertEqual(e.luxuryValue, 0, "a company's car is not personal")
        XCTAssertEqual(e.state.company(id)?.num("luxBV") ?? 0, 1_300_000, accuracy: 1)
        for _ in 0..<(8 * 7) { _ = e.nextDay() }
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
    }
}
