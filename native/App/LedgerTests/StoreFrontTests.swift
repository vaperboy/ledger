import XCTest
import Foundation
import GameCore
import Simulation
@testable import Ledger

@MainActor
final class StoreFrontTests: XCTestCase {
    func testEveryEventShowsFourOfItsOwnPrizesAndNeverTheWornOneTwice() {
        XCTAssertFalse(EventBoxes.sets.isEmpty)
        for set in EventBoxes.sets {
            let all: [GoldCosmetic] = StoreFront.prizes(set)
            let worn: GoldCosmetic? = StoreFront.outfit(all)
            let hall: GoldCosmetic? = StoreFront.hall(all)
            let orbs: [GoldCosmetic] = StoreFront.orbs(all, worn: worn, hall: hall)
            XCTAssertNotNil(worn, set.title)
            XCTAssertNotNil(hall, set.title)
            XCTAssertEqual(all.count, set.items.count, set.title)
            XCTAssertEqual(orbs.count, 4, set.title)
            XCTAssertEqual(Set(orbs.map(\.id)).count, orbs.count, set.title)
            XCTAssertTrue(orbs.allSatisfy { set.items.contains($0.id) }, set.title)
            XCTAssertFalse(orbs.contains { $0.id == worn?.id }, set.title)
            XCTAssertFalse(orbs.contains { $0.id == hall?.id }, set.title)
        }
    }

    func testWinterGalaShowsTheThingsOfTheApprovedPicture() throws {
        let set: EventSet = try XCTUnwrap(EventBoxes.sets.first { $0.id == "winter" })
        let all: [GoldCosmetic] = StoreFront.prizes(set)
        let worn: GoldCosmetic = try XCTUnwrap(StoreFront.outfit(all))
        let hall: GoldCosmetic = try XCTUnwrap(StoreFront.hall(all))
        XCTAssertEqual(worn.id, "outfit.ev.winter.wintermonarchrobe")
        XCTAssertEqual(hall.id, "backdrop.ev.winter.icepalacehall")
        XCTAssertEqual(StoreFront.orbs(all, worn: worn, hall: hall).map(\.id),
                       ["flair.ev.winter.snowqueenstar", "flair.ev.winter.silverbells", "backdrop.ev.winter.galaballroom", "outfit.ev.winter.frostcrowncape"])
    }

    func testTheSceneFillsATallPhoneAndLeavesTheOpenButtonOnASmallOne() {
        XCTAssertEqual(StoreHero.artHeight(screen: 667), 270)
        XCTAssertEqual(StoreHero.artHeight(screen: 844), 337.6, accuracy: 0.01)
        XCTAssertEqual(StoreHero.artHeight(screen: 1_366), 340)
    }

    func testTheEventLineCountsPrizesAndRealDays() {
        XCTAssertEqual(StoreFront.eventLine(count: 18, daysLeft: 4), "18 prizes you can only win here. " + RealTimeWords.daysLeft(4))
        XCTAssertEqual(StoreFront.eventLine(count: 18, daysLeft: 0), StoreFront.eventLine(count: 18, daysLeft: 1))
        XCTAssertTrue(StoreFront.eventLine(count: 18, daysLeft: 1).contains("Less than"))
    }

    func testItOnlySnowsInTheSnowyEvents() {
        let snowy: [String] = EventBoxes.sets.map(\.id).filter { StoreFront.snows($0) }
        XCTAssertEqual(Set(snowy), ["winter", "alpine"])
    }

    func testEverySnowflakeLiesInsideItsPicture() {
        let picture = CGRect(x: 0, y: 0, width: MBStoreSnow.side, height: MBStoreSnow.tile)
        for i in 0..<MBStoreSnow.flakes { XCTAssertTrue(picture.contains(MBStoreSnow.box(i)), "flake \(i)") }
    }

    func testGoldLeadsWithTheFourthSizeAndShowsTheThreeSmallest() throws {
        let sizes: [Int] = GoldStore.packs.map(\.gold).sorted()
        let shown = StoreFront.gold(GoldStore.packs)
        XCTAssertEqual(shown.small.map(\.gold), Array(sizes.prefix(3)))
        XCTAssertEqual(try XCTUnwrap(shown.lead).gold, sizes[3])
    }

    func testLooksLeadWithSomethingToBuyAndShowThreeDifferentOnes() throws {
        for items in [StoreLooks.bankCards, StoreLooks.backgrounds] {
            let shown = StoreFront.looks(items, owned: [])
            XCTAssertEqual(shown.count, 3)
            XCTAssertEqual(Set(shown.map(\.id)).count, 3)
            XCTAssertNotNil(StoreLooks.price(try XCTUnwrap(shown.first).id))
        }
        let all: Set<String> = Set(StoreLooks.backgrounds.map(\.id))
        XCTAssertEqual(StoreFront.looks(StoreLooks.backgrounds, owned: all).count, 3)
    }

    func testTheBoxesRowSaysHowManyAreReady() {
        XCTAssertEqual(StoreBoxesRow.line(0), "All boxes and card packs")
        XCTAssertEqual(StoreBoxesRow.line(1), "1 box ready to open")
        XCTAssertEqual(StoreBoxesRow.line(13), "13 boxes ready to open")
    }

    func testThePassMarkSaysThePriceTheRewardsOrYours() {
        XCTAssertEqual(StoreFrontPass.mark(kind: .pass, ready: 0, price: "9.99"), "9.99")
        XCTAssertEqual(StoreFrontPass.mark(kind: .pass, ready: 2, price: "9.99"), "2 rewards ready")
        XCTAssertEqual(StoreFrontPass.mark(kind: .passOpen, ready: 1, price: "9.99"), "1 reward ready")
        XCTAssertEqual(StoreFrontPass.mark(kind: .passOpen, ready: 0, price: "9.99"), "Yours")
    }

    func testFrontAndCalmPagesKeepOneWayIn() throws {
        let folder: URL = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Ledger/Features/Store")
        func source(_ name: String) throws -> String { try String(contentsOf: folder.appendingPathComponent(name), encoding: .utf8) }
        let front: String = try source("StoreApp.swift")
        for page in ["push(.cards)", "push(.looks)", "push(.freeGold)", "push(.more)"] {
            XCTAssertEqual(front.components(separatedBy: page).count - 1, 1, page)
        }
        XCTAssertFalse(try source("GoldPacksPage.swift").contains("storePage(.freeGold)"))
        XCTAssertFalse(try source("StorePages.swift").contains("StoreEventCard"))
        XCTAssertFalse(try source("StorePages.swift").contains("openApp("))
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.appendingPathComponent("StoreBeyond.swift").path))
    }
}
