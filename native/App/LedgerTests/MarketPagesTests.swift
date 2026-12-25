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

    func testNoScreenOpensAShortSheetFromBelow() throws {
        let files: [URL] = (FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil)?.allObjects as? [URL]) ?? []
        XCTAssertFalse(files.isEmpty)
        var offenders: [String] = []
        for file in files where file.pathExtension == "swift" && !file.path.contains("/Gallery/") {
            let text: String = try String(contentsOf: file, encoding: .utf8)
            for line in text.components(separatedBy: "\n") where line.contains(".mbSheet(") || line.contains(".sheet(") {
                let shaped: Bool = line.contains("detent: .card") || line.contains("detent: .page") || line.contains("detent: detent)")
                if !shaped { offenders.append(file.lastPathComponent + ": " + line.trimmingCharacters(in: .whitespaces)) }
            }
        }
        XCTAssertEqual(offenders, [])
    }

    func testOnlySmallPickersAndConfirmationsStayAsCards() throws {
        let small: [String: Int] = [
            "BattlePassPage.swift": 1, "CompanyLabourCard.swift": 1, "ExpandAbroadView.swift": 1, "FounderSetupScreen.swift": 1,
            "JointVenturePartners.swift": 1, "MBInfoButton.swift": 1, "MBScreen.swift": 1, "MarketCompanies.swift": 1,
            "PartnersPage.swift": 1, "PitchPageView.swift": 1, "PlayerProfileView.swift": 1, "ProfileBadge.swift": 1,
            "PurchaseUI.swift": 2, "RewardThumb.swift": 1, "RootView.swift": 2
        ]
        let app: URL = sources.deletingLastPathComponent()
        let files: [URL] = (FileManager.default.enumerator(at: app, includingPropertiesForKeys: nil)?.allObjects as? [URL]) ?? []
        XCTAssertFalse(files.isEmpty)
        var cards: [String: Int] = [:]
        var drawers: [String] = []
        for file in files where file.pathExtension == "swift" && !file.path.contains("/Gallery/") {
            let name: String = file.lastPathComponent
            if ["MBSheet.swift", "MBConfirm.swift", "MBPopupHost.swift"].contains(name) { continue }
            let text: String = try String(contentsOf: file, encoding: .utf8)
            for line in text.components(separatedBy: "\n") {
                if line.contains("mbSheet(") && line.contains("detent: .card") { cards[name, default: 0] += 1 }
                if line.contains("draw: .drawer(") && !line.contains("detent: .page") { drawers.append(name + ": " + line.trimmingCharacters(in: .whitespaces)) }
            }
        }
        XCTAssertEqual(cards, small)
        XCTAssertEqual(drawers, [])
    }

    func testEveryNewMarketplacePageHasATitle() {
        XCTAssertEqual(MarketplaceRoute.auction("a").title, "Auction")
        XCTAssertEqual(MarketplaceRoute.trade(.picker).title, "What do you want to sell?")
        XCTAssertEqual(MarketplaceRoute.deal(id: "d", name: "Ada", toSign: false).title, "Deal with Ada")
    }
}
