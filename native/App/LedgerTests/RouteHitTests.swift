import XCTest
@testable import Ledger

@MainActor
final class RouteHitTests: XCTestCase {
    func testAnOpenedLoanTalkIsOnTopSoItTakesTaps() {
        let store = GameStore()
        store.push(.loanTalk(nil), here: true)
        XCTAssertTrue(store.isOnTop(.loanTalk(nil)))
    }

    func testNoScreenPresentsARouteOutsideTheStack() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Ledger")
        let files = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)?.compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" } ?? []
        var offenders: [String] = []
        for f in files {
            let text = try String(contentsOf: f, encoding: .utf8)
            for line in text.split(separator: "\n") where line.contains("navigationDestination(") && line.contains("CompanyRouteDestination(") && !line.contains("for: NavRoute.self") {
                offenders.append(f.lastPathComponent)
            }
        }
        XCTAssertEqual(offenders, [])
    }
}
