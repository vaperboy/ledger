import XCTest
@testable import Ledger

final class LookToneTests: XCTestCase {
    private func tones() -> [String: LookTone] {
        LookTone.load(Bundle.main.resourcePath.map { $0 + "/Content/look-tones.json" })
    }

    func testEveryScreenBackgroundHasMeasuredValues() {
        let table = tones()
        for item in MBSkinCatalog.backgrounds {
            XCTAssertNotNil(table[item.id], item.id)
        }
    }

    func testTextOnEveryBackgroundIsReadable() {
        for (id, t) in tones() {
            XCTAssertGreaterThanOrEqual(LookTone.white.contrast(t.headlineUnder), 4.5, id)
            for panel in t.panels {
                for colour in [t.ink, t.soft, t.gain, t.loss, t.accent] {
                    XCTAssertGreaterThanOrEqual(colour.contrast(panel), 4.5, id)
                }
            }
            for tile in t.tiles {
                XCTAssertGreaterThanOrEqual(t.ink.contrast(tile), 4.5, id)
            }
            XCTAssertGreaterThanOrEqual(t.accentInk.contrast(t.accent), 4.5, id)
        }
    }
}

final class TreemapLayoutTests: XCTestCase {
    private let size = CGSize(width: 350, height: 296)

    private func check(_ values: [Double], file: StaticString = #filePath, line: UInt = #line) {
        let items = values.enumerated().map { (id: $0.offset, value: $0.element) }
        let tiles = TreemapLayout.tiles(items, in: size)
        XCTAssertEqual(tiles.flatMap { $0.ids }.sorted(), Array(0..<values.count), file: file, line: line)
        let bounds = CGRect(origin: .zero, size: size).insetBy(dx: -0.5, dy: -0.5)
        for (n, tile) in tiles.enumerated() {
            XCTAssertGreaterThanOrEqual(tile.frame.width, TreemapLayout.minSide - 0.5, file: file, line: line)
            XCTAssertGreaterThanOrEqual(tile.frame.height, TreemapLayout.minSide - 0.5, file: file, line: line)
            XCTAssertTrue(bounds.contains(tile.frame), file: file, line: line)
            for other in tiles.dropFirst(n + 1) {
                let cut = tile.frame.insetBy(dx: 0.5, dy: 0.5).intersection(other.frame.insetBy(dx: 0.5, dy: 0.5))
                XCTAssertTrue(cut.isNull || cut.isEmpty, file: file, line: line)
            }
        }
    }

    func testOneCompanyFillsTheBlock() {
        let tiles = TreemapLayout.tiles([(id: 7, value: 100)], in: size)
        XCTAssertEqual(tiles.map { $0.ids }, [[7]])
        XCTAssertEqual(tiles[0].frame.width, size.width, accuracy: 0.5)
        XCTAssertEqual(tiles[0].frame.height, size.height, accuracy: 0.5)
    }

    func testEveryTileCanBeReadForAnyCount() {
        check([100])
        check([412_000, 231_500])
        check([1_000_000, 10])
        check([412_000, 231_500, 148_200, 96_400, 52_200])
        check((0..<12).map { 500_000 / Double($0 + 1) })
        check((0..<40).map { 900_000 / Double($0 + 1) })
        check(Array(repeating: 1, count: 40))
    }

    func testAreasFollowTheValues() {
        let tiles = TreemapLayout.squarify([6, 3, 1], in: CGRect(x: 0, y: 0, width: 100, height: 100))
        XCTAssertEqual(tiles.map { Double($0.width * $0.height) }.map { ($0 / 100).rounded() }, [60, 30, 10])
    }

    func testTheSmallestAreGroupedWhenThereAreMany() {
        let tiles = TreemapLayout.tiles((0..<40).map { (id: $0, value: 900_000 / Double($0 + 1)) }, in: size)
        XCTAssertEqual(tiles.filter { $0.isRest }.count, 1)
        XCTAssertLessThan(tiles.count, 13)
    }
}

@MainActor
final class HomeOrderTests: XCTestCase {
    private func defaults() throws -> UserDefaults {
        let name = "home-order-tests"
        let d = try XCTUnwrap(UserDefaults(suiteName: name))
        d.removePersistentDomain(forName: name)
        return d
    }

    func testOrderAndHiddenPartsAreSaved() throws {
        let d = try defaults()
        let first = HomeLayoutStore(defaults: d)
        XCTAssertEqual(first.layout, .standard)
        var next = first.layout
        next.move(.businesses, by: -2)
        next.toggle(.profit)
        first.save(next)
        let again = HomeLayoutStore(defaults: d)
        XCTAssertEqual(again.layout.order, [.businesses, .shortcuts, .profit, .offer])
        XCTAssertEqual(again.layout.shown, [.businesses, .shortcuts, .offer])
    }

    func testResetRestoresTheStandardOrder() throws {
        let d = try defaults()
        let store = HomeLayoutStore(defaults: d)
        var next = store.layout
        next.toggle(.shortcuts)
        store.save(next)
        store.reset()
        XCTAssertEqual(HomeLayoutStore(defaults: d).layout, .standard)
    }

    func testAnOldOrBrokenSaveStillShowsEveryPart() {
        let layout = HomeLayout(order: [.profit, .profit], hidden: []).normalised
        XCTAssertEqual(layout.order.count, HomePart.allCases.count)
        XCTAssertEqual(layout.order.first, .profit)
    }
}
