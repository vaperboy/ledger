import XCTest

final class ClockScanTests: XCTestCase {
    private let phrases = ["real day", "days left", "ends in", "closes", "expires"]
    private let marked = ["RealTimeLabel(", "RealTimeWords.", "GameDaysLabel(", "GameDaysWords.", "CityNeighbourWords.when", "JVClock."]
    private let components = ["Design/Components/ClockLabels.swift"]
    private let allowed: [String: [String]] = [
        "Core/Ads/AdProvider.swift": ["Closes in"],
        "Core/Entitlements/Entitlements.swift": ["proPassExpires"],
        "Core/Online/SupabaseWire.swift": ["expires_in", "expires_at"],
        "Core/Online/JointVentureService.swift": ["expires_at"],
        "Core/Online/SupabaseJointVenture.swift": ["expires_at"],
        "Features/JointVentures/JointVentureMeetings.swift": ["closes(m)"],
        "Features/JointVentures/JointVenturePartners.swift": ["inv.expires"],
        "Features/Reports/DayReportNext.swift": ["bidding closes on"],
        "Features/Admin/AdminSeasonSection.swift": ["days left change"],
        "Features/AirStay/AirStayLettings.swift": ["30 real days"],
        "Features/Build/BuildingFloorPage.swift": ["real days"],
                "Features/Build/CityPlacePanel.swift": ["30 real days"],
        "Features/Build/NewPlayerHeadStart.swift": ["real days after you joined"],
        "Features/Suppliers/WarehouseScreen.swift": ["30 real days"],
        "Core/Online/RoadService.swift": ["real day"],
        "Features/Build/BuildingRebuildPage.swift": ["real days"],
        "Features/Build/LandmarkPages.swift": ["real days"],
        "Features/Build/LandmarkShelf.swift": ["real days"],
        "Features/Roads/CityRoadsPage.swift": ["ast 4 real days"],
        "Features/Roads/TakingPage.swift": ["real days"],
        "Features/Suppliers/SupplyDealScreens.swift": ["real days"],
        "Design/Gallery/MBGallery.swift": ["decision expires"],
        "Design/Sound/MBSoundCue.swift": ["or expires"],
        "Features/AirStay/AirStayApp.swift": ["Notice given, ends in"],
        "Features/Build/CentrePages.swift": ["paid every 4 real days", "30 real days"],
        "Features/Build/CityAwayPanel.swift": ["closest first"],
        "Features/Build/CityRareBidPage.swift": ["Closes 24 hours after"],
        "Features/Build/FundingInviteScreen.swift": ["no friends"],
        "Features/Build/PlotScreen.swift": ["days left"],
        "Features/Build/RentBuildingScreen.swift": ["Ends in"],
        "Features/Build/RentPlotScreen.swift": ["Ends in"],
        "Features/Build/SharedBuildData.swift": ["centre closes"],
        "Features/Build/SharedPlacePanel.swift": ["It closes now"],
        "Features/Company/CompanySales.swift": ["99+ days left"],
        "Features/Company/ProjectsTabs.swift": ["Stage ends in"],
        "Features/Contracts/ContractAgreement.swift": ["Days left"],
        "Features/Gallery/GalleryCatalog.swift": ["failure warning"],
        "Features/Goals/GoalsPassStrip.swift": ["days left"],
        "Features/Home/HomeSummary.swift": ["Your line starts when"],
        "Features/Market/MarketExchange.swift": ["closeSeen"],
        "Features/Market/MarketExchangeLive.swift": ["Closes in"],
        "Features/Market/MarketOrderTicket.swift": ["price closes at or"],
        "Features/Rankings/RankingsBoards.swift": ["7 real days"],
        "Features/Season/BattlePassPage.swift": ["days left"],
        "Features/Staff/HireWorkersView.swift": ["Days left"],
        "Features/Stats/GroupReviewPopup.swift": ["closes"],
        "Features/Suppliers/SupplierListModel.swift": ["Closest", "Contract ends in"],
        "Features/World/CivicModels.swift": ["Voting closes in"],
        "Features/World/ElectionScreen.swift": ["voting closes"],
        "Features/Admin/AdminSeasonSection.swift": ["the days left change"],
        "Features/AirStay/AirStayLettings.swift": ["30 real days"],
        "Features/Build/BuildingFloorPage.swift": ["real days"],
        "Features/Build/CityPlacePanel.swift": ["30 real days"],
        "Features/Build/NewPlayerHeadStart.swift": ["real days after you joined"],
        "Features/Suppliers/WarehouseScreen.swift": ["30 real days"],
        "Features/World/ShadowScreen.swift": ["closes the company"],
    ]

    private var app: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../../App/Ledger").standardizedFileURL
    }

    private func findings(in text: String, file: String) throws -> [String] {
        let literal = try NSRegularExpression(pattern: #""(?:\\.|[^"\\])*""#)
        var out: [String] = []
        for (number, line) in text.components(separatedBy: "\n").enumerated() {
            if marked.contains(where: { line.contains($0) }) { continue }
            let range = NSRange(line.startIndex..., in: line)
            for match in literal.matches(in: line, range: range) {
                guard let r = Range(match.range, in: line) else { continue }
                let words = String(line[r])
                guard phrases.contains(where: { words.lowercased().contains($0) }) else { continue }
                if (allowed[file] ?? []).contains(where: { words.contains($0) }) { continue }
                out.append("\(file):\(number + 1) \(words)")
            }
        }
        return out
    }

    func testEveryRealTimeSentenceUsesTheSharedClockWords() throws {
        let files = try XCTUnwrap(FileManager.default.enumerator(atPath: app.path)).compactMap { $0 as? String }.filter { $0.hasSuffix(".swift") }
        XCTAssertGreaterThan(files.count, 200)
        var found: [String] = []
        for file in files.sorted() where !components.contains(file) {
            found += try findings(in: String(contentsOf: app.appendingPathComponent(file), encoding: .utf8), file: file)
        }
        XCTAssertTrue(found.isEmpty, "Use RealTimeLabel or RealTimeWords:\n" + found.joined(separator: "\n"))
    }

    func testTheScanCatchesANewBareSentence() throws {
        XCTAssertEqual(try findings(in: #"Text("The offer expires in 3 days")"#, file: "New.swift").count, 1)
        XCTAssertEqual(try findings(in: #"RealTimeLabel("The offer expires Fri 21:40")"#, file: "New.swift").count, 0)
    }
}
