import XCTest
import Events
import GameCore
@testable import Ledger

final class MBEventFamilyTests: XCTestCase {
    private func library() throws -> [GameEvent] {
        let events = Array(try EventLibrary.bundled().events.values)
        XCTAssertFalse(events.isEmpty)
        return events
    }

    func testEveryLibraryEventHasAFamilyIcon() throws {
        for event in try library() {
            XCTAssertNotNil(MBEventCatalog.family(eventID: event.id), event.id)
        }
    }

    func testEverySeriousLibraryEventHasAPainting() throws {
        let serious = try library().filter { $0.severity == .serious }
        XCTAssertFalse(serious.isEmpty)
        for event in serious {
            let family = try XCTUnwrap(MBEventCatalog.family(eventID: event.id), event.id)
            XCTAssertTrue(MBEventCatalog.paintingExists(MBEventCatalog.painting(family: family)), event.id)
        }
    }

    func testASuffixedIDUsesItsRoot() {
        XCTAssertEqual(MBEventCatalog.family(eventID: "g_lawsuit.again"), .law)
        XCTAssertNil(MBEventCatalog.family(eventID: "not_an_event"))
    }
}
