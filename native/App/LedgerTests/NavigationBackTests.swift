import XCTest
@testable import Ledger

@MainActor
final class NavigationBackTests: XCTestCase {
    private func source(_ path: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Ledger")
        return try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
    }

    func testBackFromTeamOrSalesReturnsToTheSegmentItWasOpenedFrom() {
        XCTAssertEqual(CompanyDetailView.remembered(nil, leaving: .manage, for: .team), .manage)
        XCTAssertEqual(CompanyDetailView.remembered(nil, leaving: .dashboard, for: .sales), .dashboard)
        XCTAssertEqual(CompanyDetailView.remembered(.manage, leaving: .team, for: .sales), .manage)
        XCTAssertNil(CompanyDetailView.remembered(nil, leaving: .team, for: .sales))
        XCTAssertNil(CompanyDetailView.remembered(.manage, leaving: .team, for: .manage))
    }

    func testSoftwareIsPushedOnTopOfTheCompany() {
        XCTAssertEqual(GameStore.collapse([.company(1)], pushing: .companyAt(1, .software)), [.company(1), .companyAt(1, .software)])
    }

    func testALinkToASegmentOfTheOpenCompanyKeepsThePageAndAsksItEveryTime() {
        let store = GameStore()
        store.tab = .company
        store.setPath([.company(1)], for: .company)
        store.push(.companyAt(1, .customers), now: Date())
        XCTAssertEqual(store.path(for: .company), [.company(1)])
        XCTAssertEqual(store.segmentRequest, SegmentRequest(route: .companyAt(1, .customers), count: 1))
        store.push(.companyAt(1, .customers), now: Date().addingTimeInterval(2))
        XCTAssertEqual(store.segmentRequest?.count, 2)
    }

    func testALinkFromAPageLyingOverTheCompanyStillReplacesTheCompanyPage() {
        let store = GameStore()
        store.tab = .company
        store.setPath([.company(1)], for: .company)
        store.coveredCompanies = [1]
        store.push(.companyAt(1, .customers))
        XCTAssertEqual(store.path(for: .company), [.companyAt(1, .customers)])
        XCTAssertNil(store.segmentRequest)
    }

    func testAnOperationsPageOpensOneLevelAboveTheOpenCompany() {
        let store = GameStore()
        store.tab = .company
        store.setPath([.company(1)], for: .company)
        store.push(.companyPart(1, .operations, OpsPart.equipment.rawValue))
        XCTAssertEqual(store.path(for: .company), [.company(1), .ops(1, OpsPart.equipment.rawValue)])
    }

    func testSwitchingCompanyKeepsTheSection() {
        XCTAssertEqual(CompanyDetailView.switched(to: 2, segment: .dashboard, salesPart: .sales), .company(2))
        XCTAssertEqual(CompanyDetailView.switched(to: 2, segment: .results, salesPart: .sales), .companyPart(2, .results, CompanyTab.results.rawValue))
        XCTAssertEqual(CompanyDetailView.switched(to: 2, segment: .manage, salesPart: .sales), .companyPart(2, .operations, CompanyTab.manage.rawValue))
        XCTAssertEqual(CompanyDetailView.switched(to: 2, segment: .sales, salesPart: .customers), .companyPart(2, .customers, CompanyLanding.customers.rawValue))
    }

    func testEscapeLeavesExactlyOnePage() {
        let store = GameStore()
        store.tab = .company
        store.setPath([.company(1), .companySettings(1)], for: .company)
        store.escapeBack()
        XCTAssertEqual(store.tab, .company)
        XCTAssertEqual(store.path(for: .company), [.company(1)])
    }

    func testAGroupListStaysUnderTheCompanyOpenedFromIt() {
        let store = GameStore()
        store.tab = .group
        store.push(.groupPage(.companies))
        store.push(.company(3))
        XCTAssertEqual(store.path(for: .group), [.groupPage(.companies), .company(3)])
        store.setPath([.groupPage(.companies)], for: .group)
        XCTAssertEqual(store.path(for: .group), [.groupPage(.companies)])
    }

    func testEachTabKeepsItsStackAndTappingTheOpenTabReturnsToItsFirstPage() {
        let store = GameStore()
        store.tab = .group
        store.push(.groupPage(.results))
        store.tab = .company
        store.push(.company(1))
        store.tab = .group
        XCTAssertEqual(store.path(for: .group), [.groupPage(.results)])
        XCTAssertEqual(store.path(for: .company), [.company(1)])
        store.selectTab(.group)
        XCTAssertTrue(store.path(for: .group).isEmpty)
        XCTAssertEqual(store.path(for: .company), [.company(1)])
    }

    func testTheCompanyPageAppliesItsOpeningSectionOnce() throws {
        let text = try source("Features/Company/CompanyDetailView.swift")
        XCTAssertTrue(text.contains("@State private var segment: CompanyTab"))
        XCTAssertTrue(text.contains("guard !appliedPart else { return }"))
    }

    func testStepFlowsGiveSwipeBackOneStepOnTheShownTabOnly() throws {
        XCTAssertTrue(try source("Features/Company/CompanyDetailView.swift").contains(".swipeBackEnabled(canStep: { returnSegment != nil }"))
        XCTAssertTrue(try source("Features/Founding/FoundCompanyScreen.swift").contains(".swipeBackEnabled(canStep: { backMove != .leave }"))
        XCTAssertTrue(try source("Features/Staff/ManagerPage.swift").contains(".swipeBackEnabled(canStep: { page != .main }"))
        XCTAssertTrue(try source("Design/Navigation/SwipeBack.swift").contains("context.environment.mbTabActive"))
    }

    func testLinksInsidePopupsCloseThemFirstAndAssistantHiringClosesItsSheet() throws {
        XCTAssertTrue(try source("Features/Inbox/InboxMailRow.swift").contains("popupClose?(); link.run()"))
        XCTAssertTrue(try source("Features/Decisions/DecisionPanel.swift").contains("popupClose?()"))
        XCTAssertTrue(try source("Features/Company/CompanyManagement.swift").contains("talkRequest = nil"))
    }

    func testTheMapLeavesItsRoadPageWhenItsTabIsTappedAgain() throws {
        XCTAssertTrue(try source("Features/Build/CityMapView.swift").contains(".closesOnRetap(of: .build) { roadPage = nil }"))
    }

    func testEveryPageOfTheShellDrawsASharedBackControl() throws {
        let pages: [String: String] = [
            "GroupPeoplePage": "Features/Group/GroupPeoplePage.swift", "GroupResultsPage": "Features/Group/GroupHome.swift",
            "GroupBrandPage": "Features/Group/GroupHome.swift", "GroupChainPage": "Features/Group/GroupChain.swift",
            "GroupHeadOfficePage": "Features/Group/GroupHeadOffice.swift", "GroupDirectorHirePage": "Features/Group/GroupHeadOffice.swift",
            "GroupDirectorPage": "Features/Group/GroupHeadOffice.swift", "GroupOfficePickerPage": "Features/Group/GroupHeadOffice.swift",
            "GroupRightHandPage": "Features/Group/GroupHeadOffice.swift", "GroupGoalsPage": "Features/Group/GroupGoals.swift",
            "GroupCompaniesPage": "Features/Group/CompaniesView.swift", "GroupGrowPage": "Features/Group/GroupAddMenu.swift",
            "GroupGrowScreen": "Features/Group/GroupEntityPage.swift", "GroupEntityPage": "Features/Group/GroupEntityPage.swift",
            "PartnersPage": "Features/JointVentures/PartnersPage.swift", "GivingView": "Features/Company/GivingView.swift",
            "CompanyDetailView": "Features/Company/CompanyDetailView.swift", "ManagerPage": "Features/Staff/ManagerPage.swift",
            "FoundCompanyScreen": "Features/Founding/FoundCompanyScreen.swift", "PaperSignPage": "Features/Contracts/ContractPaperKit.swift",
        ]
        let controls: [String] = ["LookPage(", ".mbScreen(", "MBHeader(", "MBAppBack(", "PictureButton(icon: .back", "ContractDesk("]
        for (name, path) in pages {
            let text = try source(path)
            let start = try XCTUnwrap(text.range(of: "struct " + name), name)
            let rest = text[start.lowerBound...]
            let body = rest[..<(rest.range(of: "\n}\n")?.upperBound ?? rest.endIndex)]
            XCTAssertTrue(controls.contains { body.contains($0) }, "\(name) draws no shared back control")
        }
    }
}
