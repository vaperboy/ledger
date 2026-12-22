import XCTest
@testable import Ledger

final class MBEventPaintingTests: XCTestCase {
    func testEveryEventPaintingHasAFileTheArtLoaderReads() {
        let art = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Ledger/Resources/Content/art")
        for id in MBEventCatalog.paintingIDs {
            let file = art.appendingPathComponent("\(id).webp")
            XCTAssertTrue(FileManager.default.fileExists(atPath: file.path), id)
        }
    }

    func testEveryEventPaintingIsFoundInTheBundle() {
        for id in MBEventCatalog.paintingIDs {
            XCTAssertTrue(MBEventCatalog.paintingExists(id), id)
        }
    }
}
