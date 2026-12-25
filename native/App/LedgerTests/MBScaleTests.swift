import XCTest
import SwiftUI
@testable import Ledger

@MainActor
final class MBScaleTests: XCTestCase {
    func testSizes() {
        XCTAssertEqual(MBTextRole.displayFigure.size, 24)
        XCTAssertEqual(MBTextRole.heroFigure.size, 20)
        XCTAssertEqual(MBTextRole.cardFigure.size, 15)
        XCTAssertEqual(MBTextRole.screenTitle.size, 15)
        XCTAssertEqual(MBTextRole.cardTitle.size, 14)
        XCTAssertEqual(MBTextRole.body.size, 13)
        XCTAssertEqual(MBTextRole.caption.size, 11)
        XCTAssertEqual(MBTextRole.micro.size, 11)
        for role in MBTextRole.allCases { XCTAssertGreaterThanOrEqual(role.size, 11, "\(role)") }
        for role in MBTextRole.allCases { XCTAssertGreaterThanOrEqual(role.lineHeight, role.size, "\(role)") }
    }

    func testMetrics() {
        XCTAssertEqual(MB.Space.page, 16)
        XCTAssertEqual(MB.Space.card, 12)
        XCTAssertEqual(MB.Space.gutter, 10)
        XCTAssertEqual(MB.Space.l, 14)
        XCTAssertEqual(MB.Space.xl, 20)
        XCTAssertEqual(MB.Space.row, 44)
        XCTAssertEqual(MB.Radius.card, 14)
        XCTAssertEqual(MBButtonSize.large.height, 40)
        XCTAssertEqual(MBButtonSize.regular.height, 30)
        XCTAssertEqual(MBRowMetrics.slot, 30)
        XCTAssertEqual(MB.Icon.m, 16)
    }

    func testScreensAreCompact() {
        XCTAssertLessThanOrEqual(MBTextRole.pageTitle.size, 22)
        XCTAssertLessThanOrEqual(MBTextRole.storyTitle.size, 22)
        XCTAssertLessThanOrEqual(MBTextRole.dashFigure.size, 30)
        XCTAssertGreaterThanOrEqual(MB.Space.page, MBTextRole.body.size)
        XCTAssertGreaterThanOrEqual(MB.Space.l, MBTextRole.body.size)
        XCTAssertGreaterThan(MB.Space.xl, MB.Space.l)
        XCTAssertGreaterThanOrEqual(MB.Space.touch, 44)
        for size in [MBButtonSize.large, .compact] { XCTAssertGreaterThanOrEqual(size.height + size.touchInset * 2, 44) }
        XCTAssertEqual(MBTextRole.barLabel.size, 12)
    }

    func testFreeSizesStayOnTheRamp() {
        for size in stride(from: CGFloat(11), through: 72, by: 0.5) {
            XCTAssertLessThanOrEqual(MBFaceRamp.fitted(size), size)
            XCTAssertLessThanOrEqual(MBFaceRamp.fitted(size), MBFaceRamp.fitted(size + 0.5))
        }
        XCTAssertEqual(MBFaceRamp.fitted(13), 13)
        XCTAssertEqual(MBFaceRamp.fitted(17), 15)
        XCTAssertEqual(MBFaceRamp.fitted(22), 20)
        XCTAssertEqual(MBFaceRamp.fitted(42), 30)
        XCTAssertEqual(MBFaceRamp.fitted(72), 40)
    }

    func testBankCardAspect() throws {
        let home = ImageRenderer(content: MBBankCard(summary: MBSample.bankCard(amount: 16_307_103), style: .net, size: .home))
        let homeImage = try XCTUnwrap(home.uiImage)
        XCTAssertEqual(homeImage.size.height, 189, accuracy: 0.5)
        XCTAssertEqual(homeImage.size.width, 300, accuracy: 0.5)
        let bank = ImageRenderer(content: MBBankCard(summary: MBSample.bankCard(amount: 16_307_103), style: .bank, size: .bank))
        let bankImage = try XCTUnwrap(bank.uiImage)
        XCTAssertEqual(bankImage.size.height, 214, accuracy: 0.5)
        XCTAssertEqual(bankImage.size.width, 340, accuracy: 0.5)
    }
}
