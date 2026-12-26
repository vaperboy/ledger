import XCTest
@testable import Ledger

@MainActor
final class NavSecondRoundTests: XCTestCase {
    private func source(_ path: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Ledger")
        return try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
    }

    func testBackAfterSwitchingCompanyFromTeamReturnsToManage() throws {
        var steps = CompanyBackSteps()
        steps.move(from: CompanyStop(tab: .manage, offset: 300), to: .team)
        let store = GameStore()
        store.tab = .company
        store.setPath([.company(1)], for: .company)
        store.switchCompany(to: CompanyDetailView.switched(to: 2, segment: .team, salesPart: .sales), carrying: steps)
        XCTAssertNil(store.takeCarriedSteps(for: 1))
        var carried = try XCTUnwrap(store.takeCarriedSteps(for: 2))
        XCTAssertEqual(carried.back(), CompanyStop(tab: .manage, offset: 0))
        XCTAssertNil(store.takeCarriedSteps(for: 2))
        XCTAssertTrue(try source("Features/Company/CompanyDetailView.swift").contains("store.takeCarriedSteps(for: companyID)"))
    }

    func testALaterLinkDoesNotInheritTheStepsOfASwitch() {
        let store = GameStore()
        store.tab = .company
        store.setPath([.company(1)], for: .company)
        store.switchCompany(to: .company(2), carrying: CompanyBackSteps())
        store.push(.companyAt(3, .staff))
        XCTAssertNil(store.takeCarriedSteps(for: 2))
    }

    func testEscapeOnAPageOutsideTheTabPathLeavesOnlyThatPage() {
        let store = GameStore()
        store.tab = .company
        store.tab = .build
        var left = 0
        store.escapeBack(shownPage: { left += 1; return true })
        XCTAssertEqual(left, 1)
        XCTAssertEqual(store.tab, .build)
        store.setPath([.rentPlaces], for: .build)
        store.escapeBack(shownPage: { true })
        XCTAssertEqual(store.path(for: .build), [.rentPlaces])
    }

    func testEscapeTakesAnInPageStepBeforeItLeavesAPage() async {
        let steps = SwipeBackSteps()
        var popped = 0
        var stepped = 0
        let page = UUID()
        steps.set(page, canStep: { stepped == 0 }, step: { stepped += 1 }, pop: { popped += 1; return true })
        XCTAssertTrue(steps.leaveOne())
        await Task.yield()
        let ran = expectation(description: "step")
        DispatchQueue.main.async { ran.fulfill() }
        await fulfillment(of: [ran], timeout: 2)
        XCTAssertEqual(stepped, 1)
        XCTAssertEqual(popped, 0)
        XCTAssertTrue(steps.leaveOne())
        XCTAssertEqual(popped, 1)
        steps.remove(page)
        XCTAssertFalse(steps.leaveOne())
    }

    func testThePlanOpensABuildingAboveItselfWhenTheBuildingIsBehindIt() throws {
        let store = GameStore()
        store.tab = .build
        let before: [NavRoute] = [.building(3), .factory(7), .productionPlan("bread")]
        for count in 1...before.count { store.setPath(Array(before.prefix(count)), for: .build) }
        store.openFromPlan(.building(3))
        XCTAssertEqual(store.path(for: .build), before + [.building(3)])
        store.setPath(before, for: .build)
        store.openFromPlan(.factory(7))
        XCTAssertEqual(store.path(for: .build), before + [.factory(7)])
        let plan: String = try source("Features/Build/ProductionPlanScreen.swift")
        XCTAssertFalse(plan.contains("store.push("))
        XCTAssertTrue(plan.contains("Next: put a business in it"))
        XCTAssertFalse(plan.contains("Back to the building"))
    }

    func testTheSignInGateOverTheGameHasAWayBackToTheStartMenu() throws {
        let root: String = try source("Features/Root/RootView.swift")
        XCTAssertTrue(root.contains("StartRule.showsSignInGate("))
        XCTAssertTrue(root.contains("AppleStartGate(close: { LaunchState.shared.note(.asked) })"))
    }

    func testAllHomesAndAHomeFromTheListArePagesOfTheTabSoFindLandStacksOnTheDesigns() throws {
        let store = GameStore()
        store.tab = .build
        store.setPath([.house("h1")], for: .build)
        store.openAllHomes()
        XCTAssertEqual(store.path(for: .build), [.house("h1"), .house("")])
        XCTAssertTrue(store.openHomesPage(.designs))
        store.push(.findLand(.house))
        XCTAssertEqual(store.path(for: .build), [.house("h1"), .house(""), .homeDesigns, .findLand(.house)])
        store.setPath([.house("")], for: .build)
        store.openListedHome("h2")
        XCTAssertEqual(store.path(for: .build), [.house(""), .house("h2")])
        let pages: String = try source("Features/Homes/HomePages.swift")
        XCTAssertFalse(pages.contains("HouseListPage("))
        let screen: String = try source("Features/Homes/HouseScreen.swift")
        XCTAssertFalse(screen.contains("opened = .designs"))
        XCTAssertFalse(screen.contains("opened = .home("))
    }

    func testABoughtListingIsClosedBeforeTheHouseIsPushed() throws {
        let screen: String = try source("Features/Homes/HouseScreen.swift")
        XCTAssertTrue(screen.contains("await MBMotion.sleep(MBMotion.medium)\n            store.openHouse(key)"))
    }

    func testAPageThatIsNotInTheTabPathShowsTheGoldPacksItself() throws {
        for path in ["Features/Company/CompanyBuildingLookPage.swift", "Features/Company/CompanyRename.swift", "Features/Profile/UsernameChange.swift"] {
            let text: String = try source(path)
            XCTAssertFalse(text.contains("store.openStoreGold()"), path)
            XCTAssertTrue(text.contains(".goldPacksPage(isPresented: $showPacks)"), path)
        }
    }

    func testALinkToACompanySectionFromAPageOverTheCompanyKeepsThatPageBehind() {
        let store = GameStore()
        store.tab = .company
        store.setPath([.company(1)], for: .company)
        store.setPath([.company(1), .companyAt(1, .marketing)], for: .company)
        store.push(.companyAt(1, .customers))
        XCTAssertEqual(store.path(for: .company), [.company(1), .companyAt(1, .marketing), .companyAt(1, .customers)])
        XCTAssertFalse(GameStore.linksBackToACompanyUnder([.company(1)], .companyAt(1, .staff)))
        XCTAssertFalse(GameStore.linksBackToACompanyUnder([.company(1), .ops(1, "licences")], .company(1)))
        XCTAssertFalse(GameStore.linksBackToACompanyUnder([.company(2), .ops(2, "licences")], .companyAt(1, .staff)))
    }

    func testTheShadowStepsAreOnTheSwipeAsWellAsTheHeader() throws {
        XCTAssertTrue(try source("Features/World/ShadowScreen.swift").contains(".swipeBackEnabled(canStep: { step != .list }, step: { goBack() })"))
    }

    func testTheFranchiseStartFormStaysUnderItsContract() throws {
        let page: String = try source("Features/Franchise/FranchiseBrandsView.swift")
        XCTAssertFalse(page.contains("store.push(.contractDeal("))
        XCTAssertTrue(page.contains(".navigationDestination(item: $deal)"))
    }

    func testARentedHomeIsPushedOnlyAfterTheRentalPageHasClosed() throws {
        XCTAssertTrue(try source("Features/AirStay/AirStayApp.swift").contains("await MBMotion.sleep(MBMotion.medium)\n                        store.openRentedHome(key)"))
    }

    func testEveryTapOnTheOpenTabCountsAsAReturnToItsFirstPage() {
        let store = GameStore()
        store.tab = .build
        let before: Int = store.retap(.build)
        store.setPath([.rentPlaces], for: .build)
        store.selectTab(.build)
        XCTAssertEqual(store.retap(.build), before + 1)
        store.selectTab(.build)
        XCTAssertEqual(store.retap(.build), before + 2)
        store.selectTab(.company)
        XCTAssertEqual(store.retap(.company), 0)
    }

    func testEveryLocalPageOfTheMapClosesWhenItsTabIsTappedAgain() throws {
        let pages: [(String, String)] = [
            ("Features/Build/CityMapView.swift", "roadPage = nil"),
            ("Features/Build/NewPlayerHeadStart.swift", "opened = false"),
            ("Features/Build/LandmarkPages.swift", "page = nil"),
            ("Features/Homes/HouseScreen.swift", "garageShown = false"),
            ("Features/Build/CityPlacePanel.swift", "renovating = nil"),
        ]
        for (path, reset) in pages {
            XCTAssertTrue(try source(path).contains(".closesOnRetap(of: .build) { \(reset) }"), path)
        }
    }
}
