import XCTest
import GameCore
import Simulation
import Businesses
@testable import Ledger

struct ReportNeverClosed: Error { let kind: ReportKind }

@MainActor
final class RecapSummaryTests: XCTestCase {
    private func closing(_ kind: ReportKind, once ready: (GameState) -> Bool = { _ in true }) throws -> (GameEngine, ReportDigest) {
        var e = try GameEngine.showcase(wealthy: false)
        for _ in 0..<420 {
            _ = e.nextDay()
            guard let p = e.pendingReportPrompt() else { continue }
            if p.kind == kind, ready(e.state) { return (e, e.reportDigest(p)) }
            e.dismissReportPrompt(p)
        }
        throw ReportNeverClosed(kind: kind)
    }

    func testWeekHasFourToSixCards() throws {
        let (e, d) = try closing(.week)
        let s = RecapSummary.make(e, digest: d)
        XCTAssertTrue((4...6).contains(s.cards.count))
        XCTAssertTrue(s.chapters.isEmpty)
    }

    func testMonthAddsChapters() throws {
        let (e, d) = try closing(.month)
        let s = RecapSummary.make(e, digest: d)
        let hasMonth: Bool = s.chapters.contains { if case .month = $0 { return true } else { return false } }
        let hasDigest: Bool = s.chapters.contains { if case .digest = $0 { return true } else { return false } }
        XCTAssertTrue(hasMonth)
        XCTAssertTrue(hasDigest)
    }

    func testYearHasAnnual() throws {
        let (e, d) = try closing(.year, once: Gates.reviewOpen)
        let s = RecapSummary.make(e, digest: d)
        XCTAssertNotNil(s.annual)
    }
}
