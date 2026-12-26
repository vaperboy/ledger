import XCTest
import GameCore
import Countries
import Businesses
import Simulation
@testable import Ledger

@MainActor
final class CompanyPagesBuild75Tests: XCTestCase {
    private func source(_ path: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Ledger")
        return try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
    }

    private func callers(of call: String) throws -> [String] {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Ledger")
        let files = try XCTUnwrap(FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil))
        var found: [String] = []
        for case let url as URL in files where url.pathExtension == "swift" {
            if try String(contentsOf: url, encoding: .utf8).contains(call) { found.append(url.lastPathComponent) }
        }
        return found.sorted()
    }

    func testThereIsOneWayToSellACompanyOrAPartOfIt() throws {
        XCTAssertEqual(try callers(of: "SellCompanyPage(companyID:"), ["GroupEntityOwners.swift"])
        XCTAssertEqual(try callers(of: "link(.sell("), ["CompanyOwnership.swift"])
        XCTAssertEqual(try callers(of: "GoPublicPage(companyID:"), ["CompanySellSheet.swift"])
        XCTAssertEqual(try callers(of: "TradeListingEditor(target: .business"), ["CompanySellSheet.swift"])
        XCTAssertEqual(try callers(of: "JVInviteSheet(companyID:"), ["CompanySellSheet.swift", "PartnersPage.swift"])
        XCTAssertEqual(try callers(of: "PartnerPickPage()"), ["GroupAddMenu.swift"])
        XCTAssertTrue(try source("Features/Company/CompanySettings.swift").contains("sells: store.tabLockReason(.group) != nil"))
    }

    func testBackFromTeamOrSalesReturnsToManageEvenWhenNothingWasRecorded() {
        for tab in [CompanyTab.team, .sales] {
            XCTAssertEqual(CompanyDetailView.stepTarget(CompanyBackSteps(), current: tab, hasManage: true)?.tab, .manage)
            XCTAssertNil(CompanyDetailView.stepTarget(CompanyBackSteps(), current: tab, hasManage: false))
        }
        for tab in [CompanyTab.dashboard, .manage, .results] {
            XCTAssertNil(CompanyDetailView.stepTarget(CompanyBackSteps(), current: tab, hasManage: true))
        }
        var steps = CompanyBackSteps()
        steps.move(from: CompanyStop(tab: .dashboard), to: .sales)
        XCTAssertEqual(CompanyDetailView.stepTarget(steps, current: .sales, hasManage: true)?.tab, .dashboard)
    }

    func testTheCompanyBarNamesTheSalesPageAndKeepsOnlyBackAndTheBrush() throws {
        let text = try source("Features/Company/CompanyDetailView.swift")
        XCTAssertTrue(text.contains("case .sales: return e.offerWords("))
        XCTAssertTrue(text.contains("\"company-page-\" + current.id"))
        XCTAssertFalse(text.contains("partSwitch("))
        XCTAssertFalse(text.contains("PictureButton(icon: .settings"))
        XCTAssertFalse(text.contains("PictureButton(icon: .group"))
    }

    func testThePapersAreOneRowOnTheSetupList() throws {
        let e = try GameEngine.newGame(countryCode: "UK", playerName: "Tester", seed: 11, story: .fresh, tradeID: "cafe", tutorial: true)
        let co = try XCTUnwrap(e.state.companies.first { $0.status == .setup })
        let s = SetupChecklistSummary.make(e, companyID: co.id)
        XCTAssertFalse(s.items.contains { $0.id.hasPrefix("doc:") })
        XCTAssertEqual(s.items.filter { $0.id == "papers" }.count, 1)
    }

    func testNoPageAsksForASignatureOnAPaper() throws {
        for path in ["Features/Company/CompanySetupScreen.swift", "Features/Company/DocumentSignSheet.swift"] {
            let text = try source(path)
            XCTAssertFalse(text.contains("DocumentSignSheet("), path)
            XCTAssertFalse(text.contains("SignPopup("), path)
            XCTAssertFalse(text.contains("Fill in"), path)
        }
        XCTAssertTrue(try source("Features/Company/PaperSignSheet.swift").contains("Circle().fill(palette.well)"))
    }

    func testThePriceFooterShowsOnlyForAChangedPrice() throws {
        let text = try source("Features/Company/ItemPriceSheet.swift")
        XCTAssertTrue(text.contains(".mbSheetFooter(when: showsUsePrice("))
        XCTAssertFalse(PriceDraft.changed(510.42, from: 510.42, range: 100...900, cent: 0.01))
        XCTAssertTrue(PriceDraft.changed(520, from: 510.42, range: 100...900, cent: 0.01))
    }

    func testThePricePageIsOnePageAgain() throws {
        XCTAssertEqual(ItemPriceSheet.managerName(.manager(name: "Piotr Henriksen")), "Piotr Henriksen")
        XCTAssertNil(ItemPriceSheet.managerName(.advisor))
        XCTAssertNil(ItemPriceSheet.managerName(.owner))
        let text = try source("Features/Company/ItemPriceSheet.swift")
        for part in ["priceControls(", "moreSection(", "stopSelling(", "item-price-parts", "item-price-all"] {
            XCTAssertTrue(text.contains(part), part)
        }
        for gone in ["morePage", "salePage", "PriceSourcePage"] {
            XCTAssertFalse(text.contains(gone), gone)
        }
    }

    func testALossKeepsItsMinusSign() throws {
        let e = try GameEngine.showcase(wealthy: false)
        let co = try XCTUnwrap(e.state.liveCompanies.first)
        let cur = e.currency(for: co)
        XCTAssertEqual(itemAmount(-23 * cur.rate, cur), "\u{2212}" + itemAmount(23 * cur.rate, cur))
    }

    func testSalesWordsArePlain() {
        XCTAssertEqual(SalesWords.pace(weeklyUnits: 0.7, numbers: NumberStyle.home), "about 1 a week")
        XCTAssertNil(SalesWords.status("Service", isService: true))
        XCTAssertEqual(BrandWords.plain(score: 15), "Few people know your name yet")
        XCTAssertEqual(SalesSummary.caption(brand: "B", bestSeller: "Cut", onSale: 1), "B")
        XCTAssertEqual(SalesSummary.caption(brand: "B", bestSeller: "Cut", onSale: 2), "B \u{00B7} best seller Cut")
        let paper = ItemRowSummary(id: "a", name: "Paper", isService: false, artKeys: [], subtitle: "", price: 1, note: "", tone: .neutral, daysLeft: 2.4)
        XCTAssertEqual(SalesSummary.firstToRunOut(rows: [paper], supplies: []), "Paper: 2 days left")
    }

    func testTheSalesPageHasNoChartWithoutHistoryAndSitsOnPlainGround() throws {
        XCTAssertTrue(SalesHistoryRead(series: [5]).points.isEmpty)
        XCTAssertTrue(try source("Features/Company/CompanySales.swift").contains("if !s.revenue.isEmpty"))
        XCTAssertTrue(try source("Features/Company/CompanyDetailView.swift").contains("if current == .team || current == .sales {"))
        XCTAssertFalse(try source("Features/Company/CompanyOfferedItems.swift").contains("CompanySlot"))
    }

    func testADayOfferNamesWhatItCosts() throws {
        let e = try GameEngine.showcase(wealthy: false)
        let co = try XCTUnwrap(e.state.liveCompanies.first)
        let offer = DayOffer(kind: .cheapLease, companyID: co.id, title: "t", detail: "d", fee: 500, saving: 900)
        XCTAssertTrue(offer.acceptWords(e.currency(for: co)).hasPrefix("Pay "))
        let text = try source("Features/Company/CompanyToday.swift")
        XCTAssertTrue(text.contains("Button(\"No thanks\")"))
    }
}
