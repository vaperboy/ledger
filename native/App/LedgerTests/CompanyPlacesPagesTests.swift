import XCTest
import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation
@testable import Ledger

@MainActor
final class CompanyPlacesPagesTests: XCTestCase {
    private func cafe() throws -> (GameEngine, Int) {
        let e = try GameEngine.showcase(wealthy: false)
        let co = try XCTUnwrap(e.state.liveCompanies.first { (c: Company) -> Bool in c.status == .open && !e.licences(companyID: c.id).isEmpty })
        return (e, co.id)
    }

    func testTheLicenceSubtitleCountsHeldOnesAndTheCardShowsAHeldOne() throws {
        let (e, id) = try cafe()
        let lines: [LicenceLine] = e.licences(companyID: id)
        let held: Int = lines.filter { (l: LicenceLine) -> Bool in l.form.status == "ok" }.count
        XCTAssertEqual(LicenceWords.held(lines), "\(held) of \(lines.count) held")
        XCTAssertEqual(LicenceWords.card(lines)?.form.status, held > 0 ? "ok" : nil)
    }

    func testOnlyMissingRefusedAndLapsedLicencesCanBeAppliedFor() {
        XCTAssertTrue(LicenceWords.canApply(""))
        XCTAssertTrue(LicenceWords.canApply("rejected"))
        XCTAssertTrue(LicenceWords.canApply("lapsed"))
        XCTAssertFalse(LicenceWords.canApply("ok"))
        XCTAssertFalse(LicenceWords.canApply("applied"))
    }

    func testTheBrandHeadlineFollowsHowWellTheCompanyIsKnown() {
        let none = BrandValue(reputation: 0, yearsTrading: 0, reach: 0, awards: 0)
        func summary(_ a: Double) -> BrandSummary { BrandSummary(city: "Bristol", awareness: a, brand: none, places: []) }
        XCTAssertEqual(summary(5).headline, "Few people know you yet")
        XCTAssertEqual(summary(30).headline, "Some people know you")
        XCTAssertEqual(summary(80).headline, "People here know you")
    }

    func testEveryPlaceHasARowAndTheFactsStayWithinThreeColumns() throws {
        let (e, id) = try cafe()
        let s = PlacesSummary.make(e, companyID: id)
        let lines = e.locationLines(companyID: id)
        XCTAssertEqual(s.rows.map(\.id), lines.map(\.id))
        XCTAssertEqual(s.monthlyRent, lines.reduce(0) { $0 + $1.monthlyRent }, accuracy: 0.001)
        XCTAssertLessThanOrEqual(s.facts.count, 3)
        XCTAssertTrue(s.facts.contains { (f: MBFigureItem) -> Bool in f.label == "Rent a month" })
    }

    func testAShopReachesPlacesAndGrowthFromManage() throws {
        let e = try GameEngine.showcase(wealthy: false)
        let co = try XCTUnwrap(e.state.liveCompanies.first { (c: Company) -> Bool in
            c.status == .open && e.tradeInfo(companyID: c.id)?.family != "rent" && !e.locationLines(companyID: c.id).isEmpty
                && CompanyDetailView.availableSections(c, e).contains(.operations)
        })
        let summary = ManageTilesSummary.make(e, companyID: co.id)
        XCTAssertTrue(summary.more.contains { (t: ManageTile) -> Bool in t.id == "manage-places" })
        XCTAssertEqual(summary.more.first { (t: ManageTile) -> Bool in t.id == "manage-growth" }?.target, .growth)
        XCTAssertFalse(summary.tiles.contains { (t: ManageTile) -> Bool in ManageTilesSummary.moreIDs.contains(t.id) })
    }

    private func picture(_ view: some View) throws -> Data {
        let renderer = ImageRenderer(content: view.frame(width: 361))
        renderer.scale = 2
        return try XCTUnwrap(renderer.uiImage?.pngData())
    }

    func testNothingIsDrawnBehindTheMoreLocationsWords() throws {
        let p = LevelGates.Progress(fraction: 0.25, xpToGo: 750)
        let plain = MBLockedCard(title: "More locations", requirement: LevelGates.lockLine(.chain), progress: p.fraction, progressText: "\(p.xpToGo) XP to go")
        XCTAssertEqual(try picture(BusinessLocationsSection.moreLocationsCard(p)), try picture(plain))
    }
}
