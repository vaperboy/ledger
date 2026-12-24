import XCTest
import SwiftUI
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
            let backs: [LookRGB] = t.panels + [t.tile]
            for back in backs {
                for colour in [t.ink, t.soft, t.gain, t.loss, t.accent, t.second] {
                    XCTAssertGreaterThanOrEqual(colour.contrast(back), 4.5, id)
                }
                for colour in t.chart {
                    XCTAssertGreaterThanOrEqual(colour.contrast(back), 3, id)
                }
            }
            XCTAssertEqual(t.chart.count, 4, id)
            XCTAssertGreaterThanOrEqual(t.buttonInk.contrast(t.button), 4.5, id)
            XCTAssertEqual(t.blocks.count, 4, id)
            for block in t.blocks {
                for word in [LookRGB(0x1B1A22), LookRGB(0x0E6A3C), LookRGB(0xA3201A)] {
                    XCTAssertGreaterThanOrEqual(word.contrast(block), 4.5, id)
                }
            }
            for colour in [t.ink, t.soft, t.gain, t.loss, t.accent] {
                XCTAssertGreaterThanOrEqual(colour.contrast(t.panelBase), 4.5, id)
            }
        }
    }

    func testGainsAndLossesStayGreenAndRed() {
        for (id, t) in tones() {
            XCTAssertGreaterThan(t.gain.g, t.gain.r, id)
            XCTAssertGreaterThan(t.loss.r, t.loss.g, id)
            XCTAssertGreaterThanOrEqual(distance(t.gain, t.loss), 0.12, id)
        }
    }

    func testAnyTwoPalettesDifferClearly() {
        let table: [String: LookTone] = tones()
        let ids: [String] = table.keys.sorted()
        for (n, a) in ids.enumerated() {
            for b in ids.dropFirst(n + 1) {
                guard let x = table[a], let y = table[b] else { continue }
                let apart: Double = hypot(distance(x.panelBase, y.panelBase), distance(x.accent, y.accent))
                XCTAssertGreaterThanOrEqual(apart, 0.075, a + " " + b)
            }
        }
    }

    @MainActor func testTheEquippedPaletteRecoloursTheSharedTokens() {
        let look: PlayerLook = PlayerLook.forBackground(id: "screen.fog")
        let palette: MBPalette = MBPalette.dressed(look)
        XCTAssertEqual(palette.ink(MB.ink, .brass), look.ink)
        XCTAssertEqual(palette.ink(MB.brass, .brass), look.accent)
        XCTAssertEqual(palette.ink(MB.gain, .brass), look.gain)
        XCTAssertEqual(palette.surface, look.tile)
        XCTAssertEqual(palette.onPage(MB.brass), look.accent)
        XCTAssertEqual(palette.onPage(MB.series4), look.chart[2])
        XCTAssertEqual(MBPalette.game.onPage(MB.brass), MB.brass)
        XCTAssertEqual(MBPalette.phone.onPage(MB.brass), MB.brass)
        XCTAssertEqual(MBPalette.game.ink(MB.ink, .brass), MB.ink)
    }

    private func oklab(_ c: LookRGB) -> (Double, Double, Double) {
        func linear(_ v: Double) -> Double { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        let r: Double = linear(c.r)
        let g: Double = linear(c.g)
        let b: Double = linear(c.b)
        let l: Double = cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b)
        let m: Double = cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b)
        let s: Double = cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)
        return (0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
                1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
                0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s)
    }

    private func distance(_ one: LookRGB, _ two: LookRGB) -> Double {
        let a = oklab(one)
        let b = oklab(two)
        let dl: Double = a.0 - b.0
        let da: Double = a.1 - b.1
        let db: Double = a.2 - b.2
        return (dl * dl + da * da + db * db).squareRoot()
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

final class GroupBlockTests: XCTestCase {
    private let measure: (String, CGFloat) -> CGFloat = { (s: String, size: CGFloat) -> CGFloat in CGFloat(s.count) * size * 0.6 }

    func testANameIsNeverSplitInsideAWord() {
        for width in stride(from: CGFloat(80), through: 320, by: 8) {
            let fit = BlockName.fit("Albionstone Partners", width: width, base: 15, floor: 11, maxLines: 2, measure: measure)
            for word in fit.text.split(separator: " ") {
                XCTAssertTrue(["Albionstone", "Partners"].contains(String(word)))
                XCTAssertLessThanOrEqual(measure(String(word), fit.size), width + 0.5, "\(word) at \(width)")
            }
            XCTAssertGreaterThanOrEqual(fit.size, 11)
        }
    }

    @MainActor func testVeryDifferentValuesStillGiveUsableBlocks() {
        for width in [CGFloat(288), 343, 358, 370, 408] {
            let size = CGSize(width: width, height: GroupTreemap.height(count: 2))
            let tiles = TreemapLayout.tiles([(id: 1, value: 149_200), (id: 2, value: 34_800)], in: size, minSide: GroupTreemap.minSide(count: 2))
            XCTAssertEqual(tiles.count, 2)
            for t in tiles {
                XCTAssertGreaterThanOrEqual(min(t.frame.width, t.frame.height), 127.5)
                XCTAssertLessThan(max(t.frame.width, t.frame.height) / min(t.frame.width, t.frame.height), 2.1)
            }
            let three = TreemapLayout.tiles([(id: 1, value: 900_000), (id: 2, value: 3_000), (id: 3, value: 10)],
                                            in: CGSize(width: width, height: GroupTreemap.height(count: 3)), minSide: GroupTreemap.minSide(count: 3))
            XCTAssertEqual(three.map { $0.ids }, [[1], [2], [3]])
            XCTAssertTrue(three.allSatisfy { min($0.frame.width, $0.frame.height) >= 95.5 })
        }
    }

    func testEveryCompanyBlockHasItsOwnColour() {
        let same = TradeTint.pale(0xC08A3E)
        let out = BlockTint.assign(Array(repeating: same, count: 6))
        for (n, a) in out.enumerated() {
            for b in out.dropFirst(n + 1) { XCTAssertGreaterThanOrEqual(BlockTint.distance(a, b), BlockTint.apart) }
            XCTAssertGreaterThanOrEqual(LookRGB(0x1B1A22).contrast(a), 4.5)
        }
    }
}

@MainActor final class CompactPageTests: XCTestCase {
    private func height<V: View>(_ view: V, width: CGFloat) -> CGFloat {
        UIHostingController(rootView: view.frame(width: width)).sizeThatFits(in: CGSize(width: width, height: 2000)).height
    }

    func testAManageTileStaysCompact() {
        let tile = ManageTile(id: "company-tab-team", icon: .team, title: "Team", state: "5 of 7 places filled", warning: false, target: .team)
        XCTAssertLessThanOrEqual(height(CompanyManageGrid(tiles: [tile], open: { (_: ManageTile.Target) in }), width: 170 * 2 + MB.Space.gutter), 92)
    }

    func testAWorldRoomRowNeverNeedsATallTile() {
        let row = CivicRoomTile(room: .donate, line: "A gift to the treasury. It buys nothing.", action: {})
        XCTAssertLessThanOrEqual(height(row, width: 343), 100)
    }

    func testADecisionIconStaysInsideItsCircle() {
        let option = DecisionOptionSummary(id: 0, title: "Accept", effect: "Bonus if you reach it.", holds: false)
        let other = DecisionOptionSummary(id: 1, title: "Not now", effect: "No cost.", holds: false)
        let summary = DecisionCardSummary(id: 1, sender: "Ava Brown", role: "Customer", companyID: 1, question: "A special order?",
                                          options: [other, option], waiting: 0, isStrategic: false, look: .plain)
        let card = MBDecisionCard(summary: summary, state: .asked, currencyCode: "GBP", onAnswer: { _ in }, onOpenInbox: {}, onOpenLink: { _ in })
        XCTAssertLessThanOrEqual(height(card, width: 343), 260)
    }
}

@MainActor final class PhoneWidthTests: XCTestCase {
    private let widths: [CGFloat] = [320, 375, 390, 402, 440]

    private func size<V: View>(_ view: V, width: CGFloat) -> CGSize {
        UIHostingController(rootView: hosted(view)).sizeThatFits(in: CGSize(width: width, height: 2000))
    }

    private func hosted<V: View>(_ view: V) -> some View {
        let store = GameStore()
        let entitlements = Entitlements()
        return view
            .environment(store)
            .environment(store.events)
            .environment(entitlements)
            .environment(PurchaseManager(entitlements: entitlements))
            .environment(AdCoordinator(entitlements: entitlements))
            .environment(OnlineSession())
    }

    private func assertFits<V: View>(_ view: V, height: CGFloat, file: StaticString = #filePath, line: UInt = #line) {
        for width in widths {
            let got: CGSize = size(view, width: width)
            XCTAssertLessThanOrEqual(got.width, width + 0.5, "width at \(width)", file: file, line: line)
            XCTAssertLessThanOrEqual(got.height, height, "height at \(width)", file: file, line: line)
        }
    }

    func testTheProCardShowsTheMemberAndFits() {
        let perks: [String] = ["No adverts", "1,000 gold, once", "An exclusive profile icon"]
        let card = ProMemberCard(name: "Maximilian Featherstonehaugh", price: "US$ 24.99", perks: perks)
        assertFits(card, height: 300)
        XCTAssertGreaterThan(size(card, width: 375).height, 150)
    }

    func testTheHireSwitchFits() {
        assertFits(CompanySwitchRow(items: HireWorkersView.ApplicantSort.allCases, selected: HireWorkersView.ApplicantSort.best,
                                    title: { (x: HireWorkersView.ApplicantSort) -> String in x.rawValue }, pick: { _ in }), height: 72)
    }

    func testTheBuildTopControlsFitWithALongCityName() {
        assertFits(BuildTopControls(cityName: "Newcastle upon Tyne", showsList: true, pickCity: {}, showList: {}), height: 64)
    }

    func testTheCompanyHeaderFitsWithALongName() {
        let face = CompanyFace(name: "Albionstone Partners and Daughters", detail: "Restaurant in Newcastle upon Tyne", tradeID: "cafe",
                               logoID: "", hue: "", mark: "A", backdropID: "", rating: "")
        assertFits(CompanyTitle(face: face), height: 130)
    }
}

@MainActor final class OwnerStakesTests: XCTestCase {
    private func height(_ parts: [OwnerPart], width: CGFloat) -> CGSize {
        let view = OwnerStakes(parts: parts, total: 4_250_000, money: { (v: Double) -> String in "£\(Int(v))" }, accent: .yellow)
        return UIHostingController(rootView: view.environment(GameStore())).sizeThatFits(in: CGSize(width: width, height: 2000))
    }

    func testASoleOwnerSeesOneLine() {
        let you: [OwnerPart] = [OwnerPart(id: "you", name: "You", percent: 100)]
        for width in [CGFloat(288), 343, 408] {
            XCTAssertLessThanOrEqual(height(you, width: width).height, 40, "at \(width)")
        }
    }

    func testSharedOwnershipStaysSlimAndFits() {
        let parts: [OwnerPart] = [OwnerPart(id: "you", name: "You", percent: 60), OwnerPart(id: "a", name: "Albionstone Partners and Daughters", percent: 40)]
        for width in [CGFloat(288), 343, 408] {
            let size: CGSize = height(parts, width: width)
            XCTAssertLessThanOrEqual(size.width, width + 0.5, "at \(width)")
            XCTAssertLessThanOrEqual(size.height, 100, "at \(width)")
        }
    }
}
