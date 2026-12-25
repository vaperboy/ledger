import XCTest
import GameCore
import Countries
import Businesses
import Simulation
@testable import Ledger

final class CompanyItemsFaultTests: XCTestCase {
    private func engine() throws -> GameEngine { try GameEngine.showcase(wealthy: true) }

    func testTheItemPageIsTitledWithTheItem() throws {
        let e = try engine()
        for co in e.state.liveCompanies {
            if let item = e.salesItems(companyID: co.id).first {
                XCTAssertEqual(SalesSheet.price(item.id).title(e, companyID: co.id), item.name)
                return
            }
        }
        throw XCTSkip("no item in the showcase")
    }

    func testOnlyFoodTradesHaveAMenu() {
        XCTAssertEqual(ManageTile.salesTitle(tradeID: "cafe", sellsServices: false), "Menu and prices")
        for trade in ["gym", "hotel", "cinema", "nursery"] {
            XCTAssertNotEqual(ManageTile.salesTitle(tradeID: trade, sellsServices: true), "Menu and prices", trade)
        }
    }

    func testOptionalLicencesAreNotCalledMissing() {
        XCTAssertEqual(LicenceTile.status(missing: 2), "2 you can add")
        XCTAssertFalse(LicenceTile.status(missing: 2).contains("missing"))
    }

    func testAMissingMachineIsNotCalledCare() {
        XCTAssertEqual(EquipmentSummary.headline(1, missing: 1), "1 thing is missing")
        XCTAssertFalse(EquipmentSummary.headline(1, missing: 1).contains("needs care"))
        XCTAssertEqual(EquipmentSummary.headline(1, missing: 0), "One thing needs care")
    }

    func testARunningOutLineFitsPluralNames() {
        let line: String = OfferedItemsSection.runsOutLine("Espresso drinks", days: 1.4)
        XCTAssertEqual(line, "Espresso drinks: runs out tomorrow")
        XCTAssertFalse(line.contains("drinks runs"))
    }

    func testAPerkWithoutStaffStillShowsItsPrice() throws {
        let e = try engine()
        let cur = DeliveryMoney.home(e)
        for p in e.staffPerkOptions {
            let line: String = PerksSummary.perPerson(p, cur: cur)
            XCTAssertFalse(line.contains("Costs nothing now"))
            XCTAssertTrue(p.id == "car" || line.contains("for each person you hire"))
        }
    }

    func testEveryGoodHasOnePictureAndTheCafeGoodsDiffer() {
        for good in ["coffee", "cheese", "chocolate", "flour", "grain", "milk", "bread", "meat", "salmon", "oliveOil"] {
            XCTAssertEqual(MarketPhoto.goodProducts[good]?.first ?? SupplierArt.keys(GoodID(rawValue: good)).first, SupplierArt.keys(GoodID(rawValue: good)).first, good)
        }
        let first: [String] = ["cheese", "chocolate", "flour", "grain", "milk", "bread", "meat", "salmon", "oliveOil"].compactMap { SupplierArt.keys(GoodID(rawValue: $0)).first }
        XCTAssertEqual(Set(first).count, first.count)
        XCTAssertEqual(SupplierArt.keys(GoodID(rawValue: "cheese")).first, "good_cheese")
        XCTAssertEqual(SupplierArt.keys(GoodID(rawValue: "chocolate")).first, "good_chocolate")
    }
}
