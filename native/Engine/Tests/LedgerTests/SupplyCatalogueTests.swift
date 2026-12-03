import XCTest
import GameCore
import Countries
import Finance
@testable import Businesses
import Simulation

final class SupplyCatalogueTests: XCTestCase {
    private func open(_ trade: String, seed: Int = 11) throws -> (GameEngine, Int) {
        var e = try ChainsTests.engine("NO", seed: seed)
        let id = ChainsTests.start(&e, trade)
        ChainsTests.season(&e, id)
        e.update { s, _, _ in
            guard let i = s.companyIndex(id) else { return }
            s.companies[i].status = .open
            _ = Payments.injectCash(&s, companyID: id, amount: 2_000_000)
        }
        ChainsTests.play(&e, days: 5 * 7)
        return (e, id)
    }

    private func line(_ e: GameEngine, _ id: Int, _ line: String) throws -> SupplyRow {
        let rows = e.supplyLines(companyID: id).flatMap { $0.rows }
        return try XCTUnwrap(rows.first { $0.id == line }, "no \(line) in \(rows.map { $0.id })")
    }

    func testEveryTradeHasASensibleList() throws {
        let (e, id) = try open("cafe")
        let base = try XCTUnwrap(e.state.company(id))
        var none: [String] = []
        for bd in e.data.catalog.all {
            var co = base
            co.type = bd.id
            let lines = SupplyCatalogue.lines(co, bd)
            if lines.isEmpty { none.append(bd.id) }
            XCTAssertEqual(Set(lines.map { $0.id }).count, lines.count, "\(bd.id) repeats a line")
            XCTAssertLessThanOrEqual(lines.filter { $0.isStock }.count, 1, "\(bd.id) has one stock line at most")
            let cogs = lines.filter { $0.isCogs }.reduce(0) { $0 + $1.share }
            XCTAssertTrue(cogs == 0 || abs(cogs - 1) < 0.001 || lines.contains { $0.isStock }, "\(bd.id) cost-of-sales shares add to \(cogs)")
            XCTAssertLessThan(lines.filter { !$0.isCogs }.reduce(0) { $0 + $1.share }, 0.95, "\(bd.id) overhead shares")
            for l in lines where !l.automatic { XCTAssertTrue(SupplyCatalogue.groups.contains(l.group), "\(bd.id) \(l.id) sits outside the four groups") }
        }
        XCTAssertTrue(none.isEmpty, "every trade buys something: \(none)")
        XCTAssertEqual(SupplyCatalogue.groups, ["Stock", "Upkeep", "Transport", "Services"])
    }

    func testEveryGoodsTradeBuysStockThatSupplierTradesMake() throws {
        let (e, id) = try open("cafe")
        let base = try XCTUnwrap(e.state.company(id))
        let goodsFamilies: Set<String> = ["venue", "retail", "prod", "logi"]
        let serviceTradesWithConsumables: Set<String> = ["photo", "tutor", "barber", "dental", "physio", "pets", "carclean", "cleaning", "handy", "laundry", "drivsk"]
        var checked = 0
        for bd in e.data.catalog.all where bd.costOfSales >= 0.03 && !SupplyCatalogue.ownCostModel(bd) && (goodsFamilies.contains(bd.family) || serviceTradesWithConsumables.contains(bd.id)) {
            var co = base
            co.type = bd.id
            let stock = SupplyCatalogue.lines(co, bd).filter { $0.isCogs && !$0.automatic }
            XCTAssertFalse(stock.isEmpty, "\(bd.id) sells goods but buys no input")
            for line in stock {
                let makers = SupplyMap.suppliers(line: line.id, buyer: bd.id)
                XCTAssertFalse(makers.isEmpty, "\(bd.id) \(line.id) has no supplying trade")
                XCTAssertTrue(makers.contains { SupplyMarketCatalogue.canSupply(tradeID: $0) }, "\(bd.id) \(line.id): no trade can list it")
                XCTAssertNotNil(SupplyMap.need(bd.id, line: line.id)?.salesShare, "\(bd.id) \(line.id) has no share of sales to take over")
            }
            checked += 1
        }
        XCTAssertGreaterThan(checked, 30)
    }

    func testGymBuysStockMachineServicingCleaningAndLaundry() throws {
        let (e, id) = try open("gym")
        let rows = e.supplyLines(companyID: id).flatMap { $0.rows }
        for want in ["food", "machines", "clean", "laundry"] { XCTAssertTrue(rows.contains { $0.id == want }, "gym lacks \(want): \(rows.map { $0.id })") }
        XCTAssertEqual(try line(e, id, "food").title, "Food and drink", "rows carry the short line name")
        XCTAssertEqual(try line(e, id, "food").kind, "Drinks, snacks and protein stock", "and the trade's own wording as the detail")
        let groups = e.supplyLines(companyID: id).map { $0.name }
        XCTAssertTrue(Set(groups).isSubset(of: ["Stock", "Upkeep", "Transport", "Services"]), "\(groups)")
        let laundry = try line(e, id, "laundry")
        XCTAssertEqual(laundry.offers.filter { $0.isCurrent }.count, 1)
        XCTAssertEqual(laundry.current, "No supplier yet")
    }

    func testUtilitiesAndSoftwareAreNeverASupplierChoice() throws {
        var (e, id) = try open("gym")
        let ids = e.supplyLines(companyID: id).flatMap { $0.rows }.map { $0.id }
        XCTAssertFalse(ids.contains("power") || ids.contains("software") || ids.contains("web"), "\(ids)")
        let co = try XCTUnwrap(e.state.company(id)); let bd = try XCTUnwrap(e.data.catalog[co.type])
        for l in SupplyCatalogue.lines(co, bd) where l.automatic {
            XCTAssertNil(SupplyCatalogue.contractOffer(e.state, co, line: l), l.id)
        }
        XCTAssertTrue(SupplyCatalogue.lines(co, bd).contains { $0.id == "power" && $0.automatic })
        ChainsTests.play(&e, days: 14)
        XCTAssertNotNil(SupplyCatalogue.weeklySpend(try XCTUnwrap(e.state.company(id)), line: "power"))
        for kind in IntercompanySupply.automaticKinds {
            XCTAssertFalse(IntercompanySupply.kindsFor(co).contains { $0.id == kind }, kind)
            XCTAssertFalse(e.supplierInputs(companyID: id).contains { $0.id == kind }, kind)
        }
    }

    func testNothingIsAskedBeforeTheFirstItemIsChosen() throws {
        var (e, id) = try open("cafe")
        e.update { s, _, _ in if let i = s.companyIndex(id) { SalesItems.markFirstChoicePending(&s, i) } }
        XCTAssertTrue(e.supplyLines(companyID: id).isEmpty)
        let pick = try XCTUnwrap(e.firstItemChoices(companyID: id).first)
        XCTAssertFalse(e.chooseFirstItem(companyID: id, itemID: pick.id).isRefused)
        XCTAssertFalse(e.supplyLines(companyID: id).isEmpty)
    }

    func testServiceTradesAndVenuesShowLists() throws {
        for trade in ["barber", "dental", "law", "hotel", "plumber", "taxi", "bank", "resrent"] {
            let (e, id) = try open(trade)
            XCTAssertFalse(e.supplyLines(companyID: id).isEmpty, "\(trade) shows no suppliers")
        }
    }

    func testOfficesSeeNoMaterialsOrPackagingLines() throws {
        let (e, id) = try open("law")
        let ids = e.supplyLines(companyID: id).flatMap { $0.rows }.map { $0.id }
        XCTAssertEqual(ids, ["clean"], "a law firm only buys cleaning; fees and office supplies are bills")
    }

    func testRowsCarryCostAgainstLastWeekAndWords() throws {
        let (e, id) = try open("cafe")
        for g in e.supplyLines(companyID: id) {
            for r in g.rows {
                XCTAssertFalse(r.current.isEmpty); XCTAssertFalse(r.reliability.isEmpty)
                XCTAssertTrue(["Patchy", "Steady", "Dependable", "Not yet tested"].contains(r.reliability), r.reliability)
                XCTAssertGreaterThan(r.need, 0)
            }
        }
        let stock = try line(e, id, "food")
        XCTAssertNotNil(stock.weekly); XCTAssertNotNil(stock.weeklyBefore)
    }

    func testGymCafeShopAndFactoryTradeAQuarterWithBalancedBooks() throws {
        for trade in ["gym", "cafe", "boutique", "factory"] {
            var (e, id) = try open(trade)
            ChainsTests.play(&e, days: 13 * 7)
            XCTAssertTrue(Ledger.gaps(e.state).isEmpty, "\(trade): \(Ledger.gaps(e.state))")
            let co = try XCTUnwrap(e.state.company(id))
            if CustomerMix.consumerShare(try XCTUnwrap(e.data.catalog[trade])) > 0 {
                XCTAssertGreaterThan(co.books.month["cogs"] ?? co.books.month["oth"] ?? 0, 0, "\(trade) books costs")
            } else {
                XCTAssertEqual(co.books.total["rev"] ?? 0, 0, accuracy: 1, "\(trade) sells only through business deals")
            }
            XCTAssertTrue(e.supplyLines(companyID: id).flatMap { $0.rows }.contains { $0.weekly != nil && $0.weeklyBefore != nil }, trade)
        }
    }

    func testAServiceTradeSeesItsMaterialsNotPackaging() throws {
        let (e, id) = try open("barber")
        let rows = e.supplyLines(companyID: id).flatMap { $0.rows }.map { $0.id }
        XCTAssertTrue(rows.contains("care"), "\(rows)")
        XCTAssertTrue(rows.contains("upkeep"), "\(rows)")
        XCTAssertFalse(rows.contains("pack") || rows.contains("mat") || rows.contains("supplies"), "\(rows)")
    }
}
