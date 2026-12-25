import XCTest
import SwiftUI
import Employees
@testable import Ledger

@MainActor
final class DesignKitTests: XCTestCase {
    func testCasualFacesAreCutInsideTheirOwnPhoto() {
        let wanted: [(Int, CGFloat, CGFloat)] = [(57, 2093, 2254), (116, 1932, 2093)]
        for (cell, left, right) in wanted {
            let cut: CGRect = FaceSheet.cropRect(sheet: .casual, cell: cell, sheetWidth: 2576, sheetHeight: 1438)
            XCTAssertGreaterThanOrEqual(cut.minX, left, "cell \(cell)")
            XCTAssertLessThanOrEqual(cut.maxX, right, "cell \(cell)")
        }
    }

    func testAPortraitWithoutARingFillsItsDiameter() {
        let bare = MBPortrait(face: nil, mood: nil, size: .s, label: "", ring: .none)
        XCTAssertEqual(bare.faceDiameter, MBPortrait.Size.s.rawValue)
        let ringed = MBPortrait(face: nil, mood: 0.5, size: .s, label: "")
        XCTAssertLessThan(ringed.faceDiameter, MBPortrait.Size.s.rawValue)
        XCTAssertLessThanOrEqual(MBPortrait.faceLift, 0.05)
    }
}
