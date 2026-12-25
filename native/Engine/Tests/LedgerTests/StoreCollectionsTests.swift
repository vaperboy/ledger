import XCTest
import GameCore
import Businesses
import Simulation

final class StoreCollectionsTests: XCTestCase {
    private var today: Int { SeasonCatalog.eraDay(year: 2026, month: 12, day: 24) }

    func testEveryMatchingSetIsWholeOnSaleAndCheaperThanOneByOne() throws {
        XCTAssertEqual(MatchingSets.all.count, 3)
        for set in MatchingSets.all {
            let bundle: ItemBundle = try XCTUnwrap(GoldDeals.matchingBundle(set, today: today), set.id)
            XCTAssertEqual(bundle.items.map { $0.id }, set.items, set.id)
            XCTAssertEqual(bundle.full, set.items.count)
            XCTAssertEqual(bundle.id, set.id)
            XCTAssertEqual(bundle.singlesPrice, bundle.items.reduce(0) { $0 + (StoreRotation.price($1) ?? 0) })
            XCTAssertEqual(bundle.price, GoldDeals.discounted(bundle.singlesPrice, percent: GoldDeals.bundlePercent))
            XCTAssertLessThan(bundle.price, bundle.singlesPrice)
            let kinds: Set<String> = Set(bundle.items.map { $0.item.kind.rawValue })
            XCTAssertEqual(kinds, ["screenBackground", "backdrop", "bankCard", "richListFlair"], set.id)
            XCTAssertTrue(bundle.items.contains { $0.item.use == .company }, set.id)
            XCTAssertTrue(bundle.items.contains { $0.item.use == .profile }, set.id)
        }
    }

    func testAnOwnedPieceIsNotPaidForAgainAndOneLeftIsNotASet() throws {
        let set: MatchingSet = try XCTUnwrap(MatchingSets.all.first)
        let full: ItemBundle = try XCTUnwrap(GoldDeals.itemBundle(id: set.id, day: today, today: today))
        let part: ItemBundle = try XCTUnwrap(GoldDeals.itemBundle(id: set.id, day: today, today: today, owned: [set.items[0]]))
        XCTAssertEqual(part.items.count, full.items.count - 1)
        XCTAssertLessThan(part.price, full.price)
        XCTAssertNil(GoldDeals.itemBundle(id: set.id, day: today, today: today, owned: Set(set.items.dropLast())))
        XCTAssertNil(GoldDeals.itemBundle(id: "set.none", day: today, today: today))
        XCTAssertNotNil(GoldDeals.itemBundle(id: SeasonReward.Kind.outfit.rawValue, day: today, today: today))
    }

    func testTheClubHasOnePieceForEachMonthAndNeverSellsIt() throws {
        XCTAssertEqual(SupporterClub.products, [.plusMonthly, .plusYearly])
        XCTAssertEqual(SupporterClub.pieces.count, 12)
        XCTAssertEqual(Set(SupporterClub.pieces.map { $0.item.id }).count, 12)
        XCTAssertEqual(SupporterClub.current(today: today)?.month, "2026-12")
        XCTAssertEqual(SupporterClub.next(today: today)?.month, "2027-01")
        XCTAssertEqual(SupporterClub.current(today: SeasonCatalog.eraDay(year: 2027, month: 1, day: 1))?.month, "2027-01")
        XCTAssertNil(SupporterClub.current(today: SeasonCatalog.eraDay(year: 2027, month: 12, day: 1)))
        for piece in SupporterClub.pieces {
            XCTAssertEqual(piece.item.source, .plan, piece.item.id)
            XCTAssertNil(piece.item.price, piece.item.id)
            XCTAssertFalse(StoreRotation.eligible(today: today).contains { $0.id == piece.item.id })
        }
    }

    func testAShelfShowsOnlyItsOwnKindAndLeavesOutWhatIsOwned() throws {
        let pool: [GoldCosmetic] = StoreRotation.eligible(today: today)
        let backdrops: [GoldCosmetic] = StoreCollection.items(kind: SeasonReward.Kind.backdrop.rawValue, pool: pool, owned: [])
        XCTAssertFalse(backdrops.isEmpty)
        XCTAssertTrue(backdrops.allSatisfy { $0.item.kind == .backdrop })
        let first: String = try XCTUnwrap(backdrops.first?.id)
        XCTAssertFalse(StoreCollection.items(kind: SeasonReward.Kind.backdrop.rawValue, pool: pool, owned: [first]).contains { $0.id == first })
        XCTAssertEqual(StoreCollection.allCases.map { $0.kind }, ["homeStyle", "garageStyle", "showroomInterior", "buildingStyle"])
    }

    func testEveryLuxuryCarHasAMadeUpBrandInItsName() throws {
        let cars: [Luxury.Item] = try XCTUnwrap(Luxury.categories.first { $0.id == "cars" }).items
        for car in cars {
            XCTAssertFalse(car.brand.isEmpty, car.id)
            XCTAssertTrue(car.name.hasPrefix(car.brand + " "), car.id)
            XCTAssertNotEqual(car.brand, "Hyperion", car.id)
        }
        XCTAssertGreaterThan(cars.count, Set(cars.map { $0.brand }).count)
    }
}
