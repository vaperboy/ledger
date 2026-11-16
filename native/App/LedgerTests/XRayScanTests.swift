import XCTest
import Simulation
@testable import Ledger

final class XRayScanTests: XCTestCase {
    func testScanAnswerBecomesTheBoxResult() throws {
        let json: String = #"{"kind":"grand","rarity":"epic","guaranteed":true,"content":{"type":"artifact","defID":"x1"},"price":75}"#
        let x = try JSONDecoder().decode(ServerXRay.self, from: Data(json.utf8))
        XCTAssertEqual(x.price, 75)
        XCTAssertEqual(x.result.rarity, .epic)
        XCTAssertTrue(x.result.guaranteed)
        XCTAssertEqual(x.result.content, .artifact(ArtifactItem(defID: "x1", serial: 1)))
    }

    func testStaleScanAnswerIsRecognised() throws {
        let json: String = #"{"kind":"grand","stale":true,"results":[],"completed":[]}"#
        let o = try JSONDecoder().decode(ServerBoxOpening.self, from: Data(json.utf8))
        XCTAssertEqual(o.stale, true)
        XCTAssertTrue(o.results.isEmpty)
    }

    func testOpeningWithoutStaleFlagStillDecodes() throws {
        let json: String = #"{"kind":"grand","results":[],"completed":[]}"#
        XCTAssertNil(try JSONDecoder().decode(ServerBoxOpening.self, from: Data(json.utf8)).stale)
    }
}
