import Countries
import XCTest
import GameCore
import Simulation
@testable import Ledger

final class SupplierListModelTests: XCTestCase {
    func testOwnCompaniesComeFirstGovernmentLast() {
        let sources: [SupplierSourceKind] = [.government, .otherPlayer, .ownCompany, .otherPlayer]
        let ranked: [Int] = sources.map(SupplierListModel.rank).sorted()
        XCTAssertEqual(ranked, [0, 1, 1, 2])
        XCTAssertLessThan(SupplierListModel.rank(.ownCompany), SupplierListModel.rank(.otherPlayer))
        XCTAssertLessThan(SupplierListModel.rank(.otherPlayer), SupplierListModel.rank(.government))
    }

    func testTags() {
        XCTAssertEqual(SupplierListModel.tag(.ownCompany), "Your company")
        XCTAssertEqual(SupplierListModel.tag(.government), "Government")
        XCTAssertNil(SupplierListModel.tag(.otherPlayer))
    }

    func testStarsScaleAndClamp() {
        XCTAssertEqual(SupplierListModel.stars(quality: 1), 5)
        XCTAssertEqual(SupplierListModel.stars(quality: 0.5), 2.5)
        XCTAssertEqual(SupplierListModel.stars(quality: 2), 5)
        XCTAssertEqual(SupplierListModel.stars(quality: -1), 0)
    }

    func testNoticeAndButtonLabels() {
        XCTAssertEqual(SupplierListModel.noticeLine(weeks: 1), "Contract ends in 1 week")
        XCTAssertEqual(SupplierListModel.noticeLine(weeks: 3), "Contract ends in 3 weeks")
        XCTAssertEqual(SupplierListModel.noticeLine(weeks: 0), "Contract ends this week")
        XCTAssertEqual(SupplierListModel.signLabel(isCurrent: false, isFull: false), "Sign contract")
        XCTAssertEqual(SupplierListModel.signLabel(isCurrent: true, isFull: false), "Current supplier")
        XCTAssertEqual(SupplierListModel.signLabel(isCurrent: false, isFull: true), "Full")
        XCTAssertEqual(SupplierListModel.buyLabel("Cakes", isFull: false), "Buy cakes here")
        XCTAssertEqual(SupplierListModel.buyLabel("Cakes", isFull: true), "Full")
        XCTAssertEqual(SupplierListModel.perUnit("kg"), "a kg")
        XCTAssertEqual(SupplierListModel.perUnit("pcs"), "each")
        XCTAssertEqual(SupplierListModel.perUnit(""), "each")
        XCTAssertNil(SupplierListModel.changeLine(nil))
        XCTAssertEqual(SupplierListModel.changeLine(0.001), "no change this week")
    }

    func testProfileTexts() {
        XCTAssertEqual(SupplierListModel.ageText(establishedWeek: 0, week: 104), "2 years old")
        XCTAssertEqual(SupplierListModel.ageText(establishedWeek: 0, week: 52), "1 year old")
        XCTAssertEqual(SupplierListModel.ageText(establishedWeek: nil, week: 52), "")
        XCTAssertEqual(SupplierListModel.reliabilityText(nil), "No deliveries yet")
        XCTAssertEqual(SupplierListModel.reliabilityText(0.956), "96% on time")
        XCTAssertEqual(SupplierListModel.clientsText(count: 3, limit: 8), "3 of 8")
        XCTAssertEqual(SupplierListModel.clientsText(count: 3, limit: nil), "3")
    }

    func testEngineOffersOrderedAndGovernmentLast() throws {
        let e = try GameEngine.showcase(wealthy: true)
        for co in e.state.liveCompanies {
            for row in e.supplierGoods(companyID: co.id) {
                let offers = e.supplierOffers(companyID: co.id, good: row.good)
                let ranks: [Int] = SupplierListModel.ordered(offers).map { SupplierListModel.rank($0.source) }
                XCTAssertEqual(ranks, ranks.sorted(), co.name)
            }
        }
    }
}

final class SupplierNeedOrderTests: XCTestCase {
    func testTheHeadlineNamesTheOneMissingGood() {
        XCTAssertEqual(SupplierListModel.headline([]), "Every need has a supplier.")
        XCTAssertEqual(SupplierListModel.headline(["Cakes"]), "Cakes needs a supplier")
        XCTAssertEqual(SupplierListModel.headline(["Cakes", "Milk"]), "2 needs have no supplier")
    }

    func testAPriceIsComparedWithTheAverage() {
        XCTAssertEqual(SupplierListModel.comparison(9, average: 10), "10% below average")
        XCTAssertEqual(SupplierListModel.comparison(11, average: 10), "10% above average")
        XCTAssertEqual(SupplierListModel.comparison(10, average: 10), "Average price")
        XCTAssertNil(SupplierListModel.comparison(10, average: nil))
    }
}
