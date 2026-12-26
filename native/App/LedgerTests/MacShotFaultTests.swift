import XCTest
import SwiftUI
import UIKit
import GameCore
import Countries
import Simulation
import Businesses
@testable import Ledger

@MainActor
final class MacShotFaultTests: XCTestCase {
    private func width<V: View>(_ view: V, at width: CGFloat) -> CGFloat {
        UIHostingController(rootView: view).sizeThatFits(in: CGSize(width: width, height: 10_000)).width
    }

    func testTheHairTabFitsTheNarrowestPhone() {
        let wardrobe: WardrobeSummary = WardrobeSummary.make(local: ProfileLocal.shared, season: SeasonModel.shared, avatars: AvatarModel.shared, cabinet: Cabinet(), look: AvatarLook())
        let hair = AvatarHairPicker(look: AvatarLook(), styles: wardrobe.hairStyles, colours: wardrobe.hairColours, onPick: { _ in })
        let face = AvatarFacePicker(look: AvatarLook(), skins: wardrobe.skins, faces: wardrobe.faces, onPick: { _ in })
        for screen: CGFloat in [320, 375, 402] {
            let room: CGFloat = screen - MB.Space.page * 2
            XCTAssertLessThanOrEqual(width(hair, at: room), room + 0.5, "hair at \(screen)")
            XCTAssertLessThanOrEqual(width(face, at: room), room + 0.5, "face at \(screen)")
        }
    }

    func testAHintNeverPushesThePageDown() throws {
        let app: URL = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Ledger")
        let host: String = try String(contentsOf: app.appendingPathComponent("Features/Home/CoachTourHost.swift"), encoding: .utf8)
        XCTAssertFalse(host.contains(".padding(.top, "), "the page moves when a hint shows")
    }

    func testTheTradeCardShowsTheSigningTotal() throws {
        let e = try GameEngine.newGame(countryCode: "FR", playerName: "Tester", seed: 7, story: .fresh, tutorial: true)
        let city: String = e.state.player.cityID
        let summary = FoundCompanySummary.make(e, draft: NewCompanyDraft(tradeID: "cafe", cityID: city, name: "", pick: nil), estimates: [:])
        let plan: NewCompanyPlan = try XCTUnwrap(summary.plan)
        let card: Double = try XCTUnwrap(summary.trades.first { $0.id == "cafe" }?.cost)
        XCTAssertEqual(card, plan.price, accuracy: 0.5)
        let quote = try XCTUnwrap(plan.firstRun)
        XCTAssertEqual(plan.price, quote.loan + quote.grant + quote.paidFromSavings, accuracy: 0.5)
    }

    func testNumbersFollowTheCountryNotTheDevice() {
        let kept: NumberStyle = NumberStyle.home
        defer { NumberStyle.home = kept }
        NumberStyle.home = .english
        XCTAssertEqual(1586.whole, "1,586")
        XCTAssertEqual(3.1.oneDecimal, "3.1")
        NumberStyle.home = .continental
        XCTAssertEqual(1586.whole, "1\u{00A0}586")
        XCTAssertEqual(3.1.oneDecimal, "3,1")
    }

    func testExtrasAreNotShownAsMissingThingsAndTodayNamesOnlyWhatIsRequired() throws {
        let e = try GameEngine.newGame(countryCode: "UK", playerName: "Tester", seed: 7, story: .fresh, tradeID: "cafe", companyName: "Test Cafe", tutorial: true)
        let id: Int = try XCTUnwrap(e.state.companies.first?.id)
        for station in ManageSummary.make(e, companyID: id).stations where station.id == "manage-licences" || station.id == "manage-equipment" {
            XCTAssertNotEqual(station.statusState, .bad, station.id)
        }
        let today = CompanyDashboardSummary.make(e, companyID: id)
        XCTAssertFalse(today.issues.contains { $0.id == "licences" || $0.id == "equipment" })
    }

    func testThePriceOfAnItemHasItsContentAtOnce() throws {
        let e = try GameEngine.newGame(countryCode: "UK", playerName: "Tester", seed: 7, story: .fresh, tradeID: "cafe", companyName: "Test Cafe", tutorial: true)
        let id: Int = try XCTUnwrap(e.state.companies.first?.id)
        let item: SalesItem = try XCTUnwrap(e.salesItems(companyID: id).first)
        let first = try XCTUnwrap(ItemPriceFirstLook.make(e, companyID: id, itemID: item.id))
        XCTAssertEqual(first.page.item.name, item.name)
        XCTAssertGreaterThan(first.page.unitCost, 0)
        XCTAssertNil(ItemPriceFirstLook.make(e, companyID: id, itemID: "no-such-item"))
    }

    func testAHintOverAWholePageSitsOnTheHeaderAndLeavesTheRestLit() throws {
        let page = CGRect(x: 4, y: 40, width: 390, height: 740)
        let place = CoachPlacement.fit(hole: page, bubble: 56, top: 8, bottom: 780, gap: 16)
        XCTAssertFalse(place.atBottom)
        XCTAssertGreaterThanOrEqual(try XCTUnwrap(place.hole).minY, 8 + 56 + 16)
        XCTAssertEqual(try XCTUnwrap(place.hole).maxY, page.maxY)
    }

    func testAHintSitsAboveItsTargetWhenThereIsRoomElseBelow() {
        XCTAssertFalse(CoachPlacement.fit(hole: CGRect(x: 16, y: 400, width: 360, height: 100), bubble: 56, top: 8, bottom: 780, gap: 16).atBottom)
        XCTAssertTrue(CoachPlacement.fit(hole: CGRect(x: 16, y: 50, width: 44, height: 44), bubble: 56, top: 8, bottom: 780, gap: 16).atBottom)
    }

    func testAHintWhoseTargetLeftTheScreenHasNoImpossiblePosition() throws {
        let screen = CGRect(x: 4, y: 4, width: 380, height: 800)
        XCTAssertNil(MBSpotlight.clipped(CGRect(x: 16, y: 900, width: 360, height: 50), grow: 6, to: screen))
        XCTAssertNil(MBSpotlight.clipped(CGRect.null, grow: 6, to: screen))
        XCTAssertNil(MBSpotlight.clipped(CGRect(x: 0, y: CGFloat.nan, width: 10, height: 10), grow: 6, to: screen))
        let part: CGRect = try XCTUnwrap(MBSpotlight.clipped(CGRect(x: 16, y: 780, width: 360, height: 50), grow: 6, to: screen))
        XCTAssertEqual(part.maxY, screen.maxY)
        XCTAssertTrue(MBSpotlight.bubbleTop(hole: nil, atBottom: false, bubble: 45, top: 8, height: 840, gap: 16).isFinite)
    }
}
