import XCTest
@testable import Ledger

@MainActor
final class NavigationStackTests: XCTestCase {

    func testLinkToTheSameSectionDoesNotStackACopy() {
        let old: [CompanyRoute] = [.companyAt(1, .operations)]
        XCTAssertEqual(GameStore.collapse(old, pushing: .companyAt(1, .operations)), old)
    }

    func testLinkToAnotherSectionOfTheCompanyAlreadyOpenReplacesItInsteadOfStacking() {
        let old: [CompanyRoute] = [.company(1)]
        XCTAssertEqual(GameStore.collapse(old, pushing: .companyAt(1, .staff)), [.companyAt(1, .staff)])
        XCTAssertEqual(GameStore.collapse([.companyAt(1, .staff)], pushing: .company(1)), [.company(1)])
    }

    func testAPageOfItsOwnIsPushedOnTopOfTheCompanyAndALinkToTheCompanyGoesBack() {
        let old: [CompanyRoute] = [.company(1), .companyAt(1, .market)]
        XCTAssertEqual(GameStore.collapse([.company(1)], pushing: .companyAt(1, .market)), old)
        XCTAssertEqual(GameStore.collapse(old, pushing: .companyAt(1, .operations)), [.companyAt(1, .operations)])
    }

    func testLinkToAnotherPartOfTheSectionAlreadyShownReplacesIt() {
        let old: [CompanyRoute] = [.companyAt(1, .results)]
        XCTAssertEqual(GameStore.collapse(old, pushing: .companyPart(1, .results, "Ownership")), [.companyPart(1, .results, "Ownership")])
    }

    func testLinkToAnotherCompanyIsPushed() {
        let old: [CompanyRoute] = [.company(1)]
        XCTAssertEqual(GameStore.collapse(old, pushing: .company(2)), [.company(1), .company(2)])
    }

    func testFinishedNewCompanyFormIsNotKeptBehindAPush() {
        XCTAssertEqual(GameStore.collapse([.newCompany], pushing: .company(3)), [.company(3)])
    }

    func testNavigationLinkAppendingASecondCopyIsCollapsed() {
        let store = GameStore()
        store.setPath([.company(1)], for: .group)
        store.setPath([.company(1), .company(1)], for: .group)
        XCTAssertEqual(store.path(for: .group), [.company(1)])
    }

    func testALinkOpensOnTheCurrentTabAndTheOtherStackIsKept() {
        let store = GameStore()
        store.tab = .company
        store.push(.companyAt(2, .staff))
        XCTAssertEqual(store.path(for: .company), [.companyAt(2, .staff)])
        store.push(.entity("co2", .overview))
        XCTAssertEqual(store.tab, .company)
        XCTAssertEqual(store.path(for: .company), [.companyAt(2, .staff), .entity("co2", .overview)])
        XCTAssertTrue(store.path(for: .group).isEmpty)
        store.setPath([.companyAt(2, .staff)], for: .company)
        XCTAssertEqual(store.depth(.company), 1, "back goes exactly one screen")
    }

    func testAPhoneAppOpenedFromAnotherTabIsPushedThere() {
        let store = GameStore()
        store.tab = .group
        store.openApp(.bank)
        XCTAssertEqual(store.tab, .group)
        XCTAssertEqual(store.path(for: .group), [.app(.bank)])
        XCTAssertTrue(store.phonePath.isEmpty)
    }

    func testMarketRouteBecomesTheMarketApp() {
        let store = GameStore()
        store.tab = .group
        store.push(.market)
        XCTAssertEqual(store.path(for: .group), [.app(.market)])
        XCTAssertEqual(store.takeMarketRequest(), 0, "no company chosen: all markets")
        store.openCompany(7, section: .market)
        XCTAssertEqual(store.path(for: .group), [.app(.market)], "already open: not stacked twice")
        XCTAssertEqual(store.takeMarketRequest(), 7)
        XCTAssertNil(store.takeMarketRequest(), "a request is taken once")
    }

    func testTheSwitcherSwapsTheTopScreenAndBackReturnsUnderIt() {
        let store = GameStore()
        store.tab = .group
        store.setPath([.entity("co1", .overview), .company(1)], for: .group)
        store.replaceTop(with: .company(2))
        XCTAssertEqual(store.path(for: .group), [.entity("co1", .overview), .company(2)])
        store.replaceTop(with: .companyAt(1, .operations))
        XCTAssertEqual(store.path(for: .group), [.entity("co1", .overview), .companyAt(1, .operations)])
        store.setPath([.company(3), .company(4)], for: .group)
        store.replaceTop(with: .company(3))
        XCTAssertEqual(store.path(for: .group), [.company(3)], "a company already under it is gone back to")
    }

    func testChoosingTheOpenTabPopsItToItsRoot() {
        let store = GameStore()
        store.push(.company(1))
        store.push(.companyAt(1, .market))
        XCTAssertEqual(store.depth(.company), 2)
        let token = store.rootToken(.company)
        store.selectTab(.company)
        XCTAssertEqual(store.depth(.company), 0)
        XCTAssertEqual(store.rootToken(.company), token, "the screen on show is not rebuilt while its pages pop")
    }

    func testSectionsOfOneCompanyShareAKeyAndPagesOfTheirOwnDoNot() {
        XCTAssertEqual(CompanyRoute.companyAt(1, .results).key, CompanyRoute.companyPart(1, .results, "Ownership").key)
        XCTAssertEqual(CompanyRoute.company(1).key, CompanyRoute.companyAt(1, .overview).key)
        XCTAssertNotEqual(CompanyRoute.company(1).key, CompanyRoute.companyAt(1, .market).key)
        XCTAssertEqual(CompanyRoute.make(1, .properties, nil), .companyPart(1, .operations, "Premises"))
        XCTAssertEqual(NavRoute.entity("ch1", .overview).key, NavRoute.entity("ch1", .owners).key)
        XCTAssertNotEqual(NavRoute.entity("co1", .overview).key, NavRoute.company(1).key)
    }

    func testSpammingDifferentAppsOpensOnlyTheFirst() {
        let store = GameStore()
        store.tab = .phone
        let t0 = Date()
        store.push(.app(.bank), now: t0)
        store.push(.app(.market), now: t0.addingTimeInterval(0.1))
        store.push(.app(.inbox), now: t0.addingTimeInterval(0.2))
        XCTAssertEqual(store.phonePath, [.app(.bank)])
    }

    func testAnotherAppOpensOnceTheFirstHasSettled() {
        let store = GameStore()
        store.tab = .phone
        let t0 = Date()
        store.push(.app(.bank), now: t0)
        store.push(.app(.market), now: t0.addingTimeInterval(GameStore.appOpenSettle + 0.1))
        XCTAssertEqual(store.phonePath, [.app(.bank), .app(.market)])
    }

    func testRefusedAppOpenLeavesNoStaleRequest() {
        let store = GameStore()
        store.tab = .phone
        store.openApp(.bank)
        store.openApp(.market, request: .market(companyID: 7))
        XCTAssertEqual(store.phonePath, [.app(.bank)])
        XCTAssertNil(store.takeMarketRequest())
    }

    func testCompanyOpenedLaterDoesNotLandOnATabTheUserLeft() async {
        let store = GameStore()
        store.tab = .company
        store.openCompany(3)
        store.tab = .phone
        await Task.yield()
        XCTAssertTrue(store.phonePath.isEmpty)
        XCTAssertTrue(store.path(for: .company).isEmpty)
    }

    func testPushWhileASheetIsOpenWaitsUntilItIsGone() async {
        MBSheetWatch.shared.reset()
        MBSheetWatch.settle = 0.05
        let store = GameStore()
        store.tab = .company
        MBSheetWatch.shared.opened()
        store.push(.company(1))
        XCTAssertTrue(store.path(for: .company).isEmpty)
        MBSheetWatch.shared.closed()
        try? await Task.sleep(for: .milliseconds(300))
        XCTAssertEqual(store.path(for: .company), [.company(1)])
        MBSheetWatch.settle = 0.45
    }

    func testAScreenThatWasPoppedIsNoLongerOnTop() {
        let store = GameStore()
        store.tab = .company
        store.push(.company(1))
        XCTAssertTrue(store.isOnTop(.company(1)))
        store.setPath([], for: .company)
        XCTAssertFalse(store.isOnTop(.company(1)))
    }

    func testChangingTheStackLocksTapsBriefly() {
        MBInputGate.shared.unlock()
        let store = GameStore()
        store.tab = .company
        store.push(.company(1))
        XCTAssertTrue(MBInputGate.shared.locked)
        MBInputGate.shared.unlock()
    }
}
