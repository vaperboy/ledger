import XCTest
import SwiftUI
import GameCore
import Countries
import Employees
import Simulation
@testable import Ledger

@MainActor
final class DesignSharedTests: XCTestCase {
    private func source(_ path: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Ledger")
        return try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
    }

    func testTheHomeSlotHasNoRestingDiscBesideTheChosenTab() throws {
        let bar = try source("Design/Components/MBTabBar.swift")
        XCTAssertFalse(bar.contains("Circle().fill(shades.accent.color.opacity"))
    }

    func testAMillionGoldReadsAsOneM() {
        XCTAssertEqual(MBGoldPill.amountText(1_000_000, short: true), "1M")
        XCTAssertTrue(MBGoldPill.amountText(2_500_000, short: true).hasSuffix("M"))
        XCTAssertTrue(MBGoldPill.amountText(999_999, short: true).hasSuffix("k"))
        XCTAssertEqual(MBGoldPill.amountText(12_000, short: true), "12k")
        XCTAssertEqual(MBGoldPill.amountText(750, short: true), "750")
    }

    func testATrailingCurrencySymbolHasRoomBeforeIt() {
        XCTAssertGreaterThanOrEqual(MBMoney.trailingGap, 0.2)
    }

    func testTheSignatureIsDrawnInPaperInkForEveryCaller() throws {
        let pad = try source("Design/Components/MBSignaturePad.swift")
        let box = try XCTUnwrap(pad.components(separatedBy: "struct MBSignatureBox").last?.components(separatedBy: "struct MBSignaturePad").first)
        XCTAssertTrue(box.contains(".mbPaperInk()"))
    }

    func testASlowConnectionRaisesNoNote() throws {
        XCTAssertFalse(try source("Core/Online/OnlineLink.swift").contains("link.slow"))
    }

    func testTheSheetTitleAndItsBackButtonShareOneRow() throws {
        let sheet = try source("Design/Components/MBSheet.swift")
        XCTAssertTrue(sheet.contains("minHeight: Self.headerButtonRow"))
        XCTAssertTrue(sheet.contains(".frame(height: Self.headerButtonRow)"))
    }

    func testFeedbackSitsInTheMoreMenuOnEveryHeader() throws {
        let entry = try source("Features/Settings/FeedbackEntry.swift")
        XCTAssertTrue(entry.contains("MBHeaderMenuButton("))
        XCTAssertFalse(entry.contains("icon: .feedback"))
    }

    func testAConfirmIsACardAndNotADrawerFromBelow() throws {
        XCTAssertTrue(try source("Design/Components/MBConfirm.swift").contains("detent: .card"))
        XCTAssertEqual(MBPopupLayer.detent(.fit, priority: .confirm), .card)
    }

    func testOnlyTheFirstYesInATalkCarriesTheArrow() {
        let options: [MBChatOption] = ["a", "b"].map { (id: String) -> MBChatOption in MBChatOption(id: id, title: id, role: .positive) }
        XCTAssertEqual(TalkTray.badge(for: options[0], in: options), .arrowUpRight)
        XCTAssertNotEqual(TalkTray.badge(for: options[1], in: options), .arrowUpRight)
    }

    func testSuitPortraitsCarryNoBlackGridLine() throws {
        for cell in 0..<FaceSheetID.suits.cellCount {
            let part = try XCTUnwrap(FaceSheet.crop(FaceKey(sheet: .suits, cell: cell), maxPixel: 4096))
            let side = part.width
            var pixels = [UInt8](repeating: 0, count: side * side)
            pixels.withUnsafeMutableBytes { (raw: UnsafeMutableRawBufferPointer) in
                let context = CGContext(data: raw.baseAddress, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side,
                                        space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)
                context?.draw(part, in: CGRect(x: 0, y: 0, width: side, height: side))
            }
            let edges: [[Int]] = [
                (0..<side).map { $0 }, (0..<side).map { side * (side - 1) + $0 },
                (0..<side).map { side * $0 }, (0..<side).map { side * $0 + side - 1 },
            ]
            for edge in edges {
                let dark = edge.filter { (i: Int) -> Bool in pixels[i] < 40 }.count
                XCTAssertLessThan(Double(dark) / Double(side), 0.9, "suits \(cell)")
            }
        }
    }

    func testComposedBuildingsAreBakedUpToTheAskedSize() {
        XCTAssertEqual(SpriteShelf.share(bucket: 1024, longest: 640), 1.6, accuracy: 0.0001)
        XCTAssertEqual(SpriteShelf.share(bucket: 2048, longest: 300), SpriteShelf.sharpest, accuracy: 0.0001)
        let box = SpriteShelf.snapped(x: 10.3, y: 0, width: 40, height: 40, share: 1)
        XCTAssertEqual(box.minX, 10, accuracy: 0.0001)
        XCTAssertEqual(box.maxX, 51, accuracy: 0.0001)
    }

    func testTheEveningKeepsTheGroundGreenAndBright() throws {
        let day = try XCTUnwrap(CityMapTones.colour(CityMapTones.ground).components)
        let night = try XCTUnwrap(CityMapTones.colour(CityMapTones.ground, evening: true).components)
        func light(_ c: [CGFloat]) -> CGFloat { 0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2] }
        XCTAssertGreaterThanOrEqual(light(night), light(day) * 0.85)
        XCTAssertGreaterThan(night[1], night[2] * 1.5)
        XCTAssertLessThanOrEqual(CityMapTones.eveningWash, 0.12)
    }

    func testBackFromMarketingOpenedOnHomeStepsToTheCompanyFirst() async {
        MBSheetWatch.shared.reset()
        let store = GameStore()
        store.tab = .company
        store.openCompany(1, section: .marketing)
        try? await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(store.path(for: .company), [.company(1), .companyAt(1, .marketing)])
        store.escapeBack()
        XCTAssertEqual(store.path(for: .company), [.company(1)])
    }

    func testBackFromMarketingOpenedOnTheCompanyPageStaysWithTheCompany() async {
        MBSheetWatch.shared.reset()
        let store = GameStore()
        store.tab = .company
        store.setPath([.company(1)], for: .company)
        store.openCompany(1, section: .marketing)
        try? await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(store.path(for: .company), [.company(1), .companyAt(1, .marketing)])
        store.escapeBack()
        XCTAssertEqual(store.path(for: .company), [.company(1)])
    }

    func testOnlyAPageOfItsOwnOpenedFromHomeNeedsTheCompanyUnderIt() {
        XCTAssertFalse(GameStore.needsCompanyUnder(nil, of: 1, in: [], on: .company))
        XCTAssertFalse(GameStore.needsCompanyUnder(.results, of: 1, in: [], on: .company))
        XCTAssertFalse(GameStore.needsCompanyUnder(.marketing, of: 1, in: [], on: .group))
        XCTAssertTrue(GameStore.needsCompanyUnder(.suppliers, of: 1, in: [.company(2)], on: .company))
    }

    func testADayChoiceOpensAsAFullPage() throws {
        guard case .drawer(_, let detent, _, _) = DecisionPage.draw else { return XCTFail("a card") }
        XCTAssertEqual(detent, .page)
        let popup = try source("Features/Decisions/DecisionPopup.swift")
        XCTAssertFalse(popup.contains(".mbCard()"))
        XCTAssertFalse(popup.contains("mbPopup(key:"))
    }

    func testAConfirmLeavesTheChoicePageStandingBehindIt() {
        let host = MBPopupHost()
        host.upsert(key: "decision", priority: .decision, draw: DecisionPage.draw, area: .home, content: { AnyView(EmptyView()) }, onClose: {})
        host.upsert(key: "confirm", priority: .confirm, draw: .raw, area: .home, content: { AnyView(EmptyView()) }, onClose: {})
        XCTAssertEqual(MBPopupLayer.drawnKeys(host), ["decision", "confirm"])
    }

    func testAnOfferHasOneBuyButtonThatNamesThePrice() throws {
        let e = try GameEngine.showcase(wealthy: false)
        let currency: Currency = e.homeCurrency
        let lease = OfferChoice.make(DayOffer(kind: .cheapLease, companyID: 1, title: "t", detail: "d", fee: 3646, saving: 23700), currency: currency)
        XCTAssertEqual(lease.yes, "Take the offer")
        XCTAssertEqual(lease.figureLabel, "You save")
        XCTAssertEqual(lease.figure, 23700)
        XCTAssertEqual(OfferChoice.no, "No thanks")
        XCTAssertEqual(OfferChoice.warning(daysLeft: 1), "Last day: it ends when you press Next day")
        XCTAssertEqual(OfferChoice.warning(daysLeft: nil), "It waits in your Inbox until you answer")
        XCTAssertEqual(OfferChoice.warning(daysLeft: 6), "It waits in your Inbox for 6 days")
    }

    func testACompanyWithoutALogoStillHasAPictureOnItsChoice() throws {
        let e = try GameEngine.showcase(wealthy: false)
        let company = try XCTUnwrap(e.state.companies.first)
        var m = Message(raw: [:])
        m.id = 9
        m.from = company.name
        m.companyID = company.id
        m.title = "A good day due"
        m.kind = "decision"
        m.status = "open"
        XCTAssertTrue(DecisionCardSummary.make(m, in: e).hasSenderArt)
    }
}
