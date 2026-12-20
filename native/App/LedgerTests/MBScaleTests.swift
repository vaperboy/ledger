import XCTest
import SwiftUI
@testable import Ledger

@MainActor
final class MBScaleTests: XCTestCase {
    func testSizes() {
        XCTAssertEqual(MBTextRole.displayFigure.size, 28)
        XCTAssertEqual(MBTextRole.heroFigure.size, 22)
        XCTAssertEqual(MBTextRole.cardFigure.size, 16)
        XCTAssertEqual(MBTextRole.screenTitle.size, 16)
        XCTAssertEqual(MBTextRole.cardTitle.size, 15)
        XCTAssertEqual(MBTextRole.body.size, 14)
        XCTAssertEqual(MBTextRole.caption.size, 12)
        XCTAssertEqual(MBTextRole.micro.size, 12)
        for role in MBTextRole.allCases { XCTAssertGreaterThanOrEqual(role.size, 12, "\(role)") }
        for role in MBTextRole.allCases { XCTAssertGreaterThanOrEqual(role.lineHeight, role.size, "\(role)") }
    }

    func testMetrics() {
        XCTAssertEqual(MB.Space.page, 16)
        XCTAssertEqual(MB.Space.gutter, 10)
        XCTAssertEqual(MB.Space.l, 12)
        XCTAssertEqual(MB.Space.xl, 24)
        XCTAssertEqual(MB.Space.row, 44)
        XCTAssertEqual(MB.Radius.card, 14)
        XCTAssertEqual(MBButtonSize.large.height, 44)
        XCTAssertEqual(MBButtonSize.regular.height, 32)
        XCTAssertEqual(MBRowMetrics.slot, 34)
        XCTAssertEqual(MB.Icon.m, 16)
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
