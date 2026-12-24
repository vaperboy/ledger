import XCTest
@testable import Ledger

@MainActor
final class MarketPagesTests: XCTestCase {
    private var sources: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Ledger/Features")
    }

    func testNothingSlidesUpFromBelowInMarketplaceAuctionsOrAirStay() throws {
        var offenders: [String] = []
        for folder in ["Marketplace", "Auctions", "AirStay"] {
            let root: URL = sources.appendingPathComponent(folder)
            let names: [String] = try FileManager.default.contentsOfDirectory(atPath: root.path)
            XCTAssertFalse(names.isEmpty)
            for name in names where name.hasSuffix(".swift") {
                let text: String = try String(contentsOf: root.appendingPathComponent(name), encoding: .utf8)
                for line in text.components(separatedBy: "\n") where line.contains(".mbSheet(") || line.contains(".sheet(") {
                    if !line.contains("detent: .card") { offenders.append(name + ": " + line.trimmingCharacters(in: .whitespaces)) }
                }
            }
        }
        XCTAssertEqual(offenders, [])
    }

    func testEveryNewMarketplacePageHasATitle() {
        XCTAssertEqual(MarketplaceRoute.auction("a").title, "Auction")
        XCTAssertEqual(MarketplaceRoute.trade(.picker).title, "What do you want to sell?")
        XCTAssertEqual(MarketplaceRoute.deal(id: "d", name: "Ada", toSign: false).title, "Deal with Ada")
    }
}
