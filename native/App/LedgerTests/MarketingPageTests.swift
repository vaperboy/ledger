import XCTest
import ImageIO
@testable import Ledger

@MainActor
final class MarketingPageTests: XCTestCase {
    private var app: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Ledger")
    }

    private func source(_ path: String) throws -> String {
        try String(contentsOf: app.appendingPathComponent(path), encoding: .utf8)
    }

    func testTheRunningPageShowsTheBuildingSceneAndNoSecondPoster() throws {
        let views: String = try source("Features/Marketing/CampaignViews.swift")
        let running: String = try XCTUnwrap(views.components(separatedBy: "struct CampaignRunning").last?.components(separatedBy: "struct CampaignResult").first)
        XCTAssertEqual(running.components(separatedBy: "CampaignStage(").count, 2)
        XCTAssertEqual(views.components(separatedBy: "CampaignPoster(").count, 2)
        XCTAssertTrue(running.contains("CampaignWeekBars("))
        XCTAssertTrue(try source("Features/Marketing/MarketingPage.swift").contains("CompanyBackdrop(backdropID: m.backdropID, tradeID: m.tradeID"))
    }

    func testThePosterPictureStaysInsideItsOwnFrame() throws {
        XCTAssertTrue(try source("Features/Marketing/CampaignViews.swift").contains("contentMode: .fit)"))
    }

    func testALooseAdLeavesAMainButtonOnThePage() throws {
        let page: String = try source("Features/Marketing/MarketingPage.swift")
        XCTAssertFalse(page.contains("Your ads are running"))
        XCTAssertTrue(page.contains("offers == nil && active(m) == nil && (m.campaign == nil || asking)"))
    }

    func testTheExtendButtonIsTheMainOneAndNamesItsPrice() throws {
        XCTAssertEqual(CampaignRunning.extendTitle("1 500 kr"), "One more week, 1 500 kr")
        let views: String = try source("Features/Marketing/CampaignViews.swift")
        let button: String = try XCTUnwrap(views.components(separatedBy: "Button(Self.extendTitle(").last?.components(separatedBy: "marketing-extend").first)
        XCTAssertTrue(button.contains("MBPrimaryButtonStyle(size: .large)"))
    }

    func testTheAgencyLineSaysWhoDoesWhat() {
        XCTAssertEqual(CampaignRunning.madeLine(channels: ["Social ads", "Search ads"]), "In social ads and search ads")
        XCTAssertEqual(CampaignRunning.madeLine(channels: []), "Your campaign")
    }

    func testTheFirstNumbersSayWhen() {
        XCTAssertEqual(CampaignRunning.firstNumbers(inDays: 1), "The first numbers come tomorrow.")
        XCTAssertEqual(CampaignRunning.firstNumbers(inDays: 4), "The first numbers come when this week is over.")
    }

    func testAResultSaysWhatTheAdEarnedOrCost() {
        XCTAssertEqual(CampaignResult.headline(net: 310, amount: { "\(Int($0)) kr" }), "Your ad earned 310 kr")
        XCTAssertEqual(CampaignResult.headline(net: -40, amount: { "\(Int($0)) kr" }), "Your ad cost 40 kr more than it brought")
    }

    func testOneAdIsNotAddedUpTwiceAndSaysWhoStartedIt() {
        XCTAssertTrue(MarketingPage.showsTotal(rows: 1))
        XCTAssertFalse(MarketingPage.showsTotal(rows: 0))
        XCTAssertEqual(MarketingPage.rowLine(amount: "1 500 kr", note: "Many people see it.", byManager: true), "1 500 kr a week. Many people see it. Started by your manager.")
        XCTAssertEqual(MarketingPage.rowLine(amount: "1 500 kr", note: "Many people see it.", byManager: false), "1 500 kr a week. Many people see it.")
    }

    func testStoppingOneAdAsksFirst() throws {
        let page: String = try source("Features/Marketing/MarketingPage.swift")
        XCTAssertFalse(page.contains("Button(\"Stop\") { stopChannel(r) }"))
        let ask: String = try XCTUnwrap(page.components(separatedBy: "private func askStop(").last?.components(separatedBy: "private func stopChannel(").first)
        XCTAssertTrue(ask.contains("PendingAction("))
        XCTAssertTrue(ask.contains("stopChannel(r)"))
    }

    func testTheTutorPictureHasNoTornTableLeft() throws {
        let file: URL = app.appendingPathComponent("Resources/Content/art/trade.tutor.webp")
        let picture = try XCTUnwrap(CGImageSourceCreateWithURL(file as CFURL, nil))
        let image = try XCTUnwrap(CGImageSourceCreateImageAtIndex(picture, 0, nil))
        for point in [CGPoint(x: 150, y: 417), CGPoint(x: 475, y: 245), CGPoint(x: 40, y: 303), CGPoint(x: 420, y: 430)] {
            XCTAssertEqual(try alpha(image, at: point), 0, "\(point)")
        }
        XCTAssertEqual(try alpha(image, at: CGPoint(x: 280, y: 330)), 255)
    }

    private func alpha(_ image: CGImage, at point: CGPoint) throws -> UInt8 {
        var pixel: [UInt8] = [0, 0, 0, 0]
        let context = try XCTUnwrap(CGContext(data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                              space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(image, in: CGRect(x: -point.x, y: point.y + 1 - CGFloat(image.height), width: CGFloat(image.width), height: CGFloat(image.height)))
        return pixel[3]
    }
}
