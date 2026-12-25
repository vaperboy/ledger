import XCTest
@testable import Ledger

@MainActor
final class NavigationRoutingTests: XCTestCase {

    private var sampleRoutes: [NavRoute] {
        [
            .company(1), .newCompany, .market, .companyAt(1, .staff), .companyPart(1, .results, "Ownership"), .ops(1, "Supply"),
            .wardrobeBusiness(1), .dealerAddons(1), .companySettings(1), .hire(1), .app(.bank), .appTab(.news), .app(.profile),
            .entity("co1", .overview), .franchising(1),
            .galleryEmpire("e"), .customise, .gallery, .galleryStates,
            .abroad(1), .loanTalk(nil), .dealChat("d1", "Ada"), .box(.cabinet), .trophies, .franchises, .plot(1), .buildProject(1), .building(1), .companyShows(1), .goldPacks,
            .storePage(.pass), .storeLook("card.navy"), .boxChances(.cabinet)
        ]
    }

    func testEveryRouteHasOneHomeTabAndItsTrailStartsThere() {
        for route in sampleRoutes {
            XCTAssertEqual(route.trail.first, route.canonical.homeTab.title, "\(route)")
        }
    }

    func testEveryPhoneAppAndAppTabLivesOnThePhone() {
        for app in PhoneApp.allCases {
            XCTAssertEqual(NavRoute.app(app).homeTab, app == .goals ? .company : .phone, app.rawValue)
        }
        for tab in PhoneTab.allCases {
            XCTAssertEqual(NavRoute.appTab(tab).homeTab, .phone, tab.rawValue)
            XCTAssertEqual(NavRoute.appTab(tab).trail, ["Phone"])
        }
    }

    func testAncestorsLiveOnTheSameTabAndNeedNoAncestorsOfTheirOwnOutsideTheChain() {
        for route in sampleRoutes {
            var seen: [NavRoute] = []
            for ancestor in route.ancestors {
                XCTAssertEqual(ancestor.homeTab, route.homeTab, "\(route)")
                XCTAssertEqual(Set(ancestor.ancestors.map(\.key)).subtracting(seen.map(\.key)), [], "\(route)")
                seen.append(ancestor)
            }
        }
    }

    func testTheTableNamesTheParentInTheTrail() {
        XCTAssertEqual(NavRoute.app(.bank).trail, ["Phone"])
        XCTAssertEqual(NavRoute.loanTalk(nil).trail, ["Phone", "Bank"])
        XCTAssertEqual(NavRoute.customise.trail, ["Phone", "Profile"])
        XCTAssertEqual(NavRoute.galleryStates.trail, ["Phone", "Settings", "Gallery"])
        XCTAssertEqual(NavRoute.company(1).trail, ["Home"])
        XCTAssertEqual(NavRoute.box(.cabinet).trail, ["Store"])
        XCTAssertEqual(NavRoute.entity("e", .overview).trail, ["Group"])
    }

    func testOpeningAnotherAreasPageStaysOnThisTabAndPushesOnce() {
        let store = GameStore()
        store.tab = .group
        store.setPath([.entity("co1", .overview)], for: .group)
        store.push(.app(.bank))
        XCTAssertEqual(store.tab, .group)
        XCTAssertEqual(store.path(for: .group), [.entity("co1", .overview), .app(.bank)])
        XCTAssertTrue(store.phonePath.isEmpty)
        store.push(.app(.bank))
        XCTAssertEqual(store.path(for: .group), [.entity("co1", .overview), .app(.bank)], "a second tap does not push a second copy")
    }

    func testOpeningTheSamePageAgainLaterDoesNotStackACopy() {
        let store = GameStore()
        store.tab = .company
        store.setPath([.company(1)], for: .company)
        store.push(.company(1))
        XCTAssertEqual(store.path(for: .company), [.company(1)])
    }

    func testBackFromAPageOpenedFromAnotherAreaReturnsToTheScreenItWasOpenedFrom() {
        let store = GameStore()
        store.setPath([.company(1), .companyAt(1, .market)], for: .company)
        store.tab = .phone
        store.setPath([.app(.bank)], for: .phone)
        store.push(.company(2))
        XCTAssertEqual(store.tab, .phone)
        XCTAssertEqual(store.phonePath, [.app(.bank), .company(2)])
        store.setPath([.app(.bank)], for: .phone)
        XCTAssertEqual(store.phonePath, [.app(.bank)])
        XCTAssertEqual(store.path(for: .company), [.company(1), .companyAt(1, .market)], "the other tab keeps its own stack")
    }

    func testOpeningOnTheHomeTabStacksOnTopOfTheOpenPages() {
        let store = GameStore()
        store.setPath([.company(1)], for: .company)
        store.push(.company(2))
        XCTAssertEqual(store.path(for: .company), [.company(1), .company(2)])
        XCTAssertEqual(store.tab, .company)
    }

    func testPagesOfAnAppOpenedFromAnotherTabStandOnTheScreenTheyCameFrom() {
        let store = GameStore()
        store.tab = .custom
        store.push(.customise)
        XCTAssertEqual(store.tab, .custom)
        XCTAssertEqual(store.path(for: .custom), [.customise])
        store.tab = .group
        store.setPath([.entity("co1", .overview)], for: .group)
        store.push(.loanTalk(nil))
        XCTAssertEqual(store.path(for: .group), [.entity("co1", .overview), .loanTalk(nil)])
        XCTAssertTrue(store.phonePath.isEmpty)
    }

    func testPagesOpenedFromTheirAppKeepTheStackUnderThem() {
        let store = GameStore()
        store.tab = .phone
        store.setPath([.app(.bank)], for: .phone)
        store.push(.loanTalk(nil))
        XCTAssertEqual(store.phonePath, [.app(.bank), .loanTalk(nil)])
        store.push(.customise)
        XCTAssertEqual(store.phonePath, [.app(.bank), .loanTalk(nil), .customise], "back from another app's page returns to this one")
    }

    func testPhoneHomeGoesToTheAppGridFromAnyTab() {
        let store = GameStore()
        store.tab = .company
        store.setPath([.company(1), .app(.bank), .loanTalk(nil)], for: .company)
        store.setPath([.app(.rankings)], for: .phone)
        store.goPhoneHome()
        XCTAssertEqual(store.tab, .phone)
        XCTAssertTrue(store.phonePath.isEmpty)
        XCTAssertTrue(store.path(for: .company).isEmpty)
        store.setPath([.app(.bank), .loanTalk(nil)], for: .phone)
        store.goPhoneHome()
        XCTAssertTrue(store.phonePath.isEmpty)
    }

    func testTheLeftPageStaysUntilTheSlideToThePhoneIsOver() {
        let store = GameStore()
        store.tab = .company
        store.holdsLeftPages = true
        store.setPath([.company(1), .app(.bank)], for: .company)
        store.goPhoneHome()
        XCTAssertEqual(store.tab, .phone)
        XCTAssertEqual(store.path(for: .company), [.company(1), .app(.bank)])
        store.clearLeftPages()
        XCTAssertTrue(store.path(for: .company).isEmpty)
    }

    func testResettingATabAlreadyAtItsRootDoesNotRebuildIt() {
        let store = GameStore()
        store.tab = .phone
        let token = store.rootToken(.company)
        store.selectTab(.company, resetRoot: true)
        XCTAssertEqual(store.rootToken(.company), token)
    }

    func testProfilePagesAreRoutesAndOpenUnderTheProfile() {
        let store = GameStore()
        store.tab = .phone
        for route in [NavRoute.customise, .trophies] {
            store.setPath([.app(.profile)], for: .phone)
            store.push(route)
            XCTAssertEqual(store.phonePath, [.app(.profile), route])
        }
    }

    func testTheStoreOpensAtItsRootFromAnywhere() {
        let store = GameStore()
        store.tab = .phone
        store.setPath([.box(.cabinet), .trophies], for: .custom)
        let token = store.rootToken(.custom)
        store.openStore()
        XCTAssertEqual(store.tab, .custom)
        XCTAssertTrue(store.path(for: .custom).isEmpty)
        XCTAssertEqual(store.rootToken(.custom), token + 1)
        XCTAssertTrue(store.phonePath.isEmpty)
    }

    func testTheStoreOpenedWhileOnTheStoreGoesBackToItsRoot() {
        let store = GameStore()
        store.tab = .custom
        store.push(.box(.cabinet))
        XCTAssertEqual(store.path(for: .custom), [.box(.cabinet)])
        StoreFocus.shared.target = "store-gold"
        store.openStore()
        XCTAssertEqual(store.tab, .custom)
        XCTAssertTrue(store.path(for: .custom).isEmpty)
        XCTAssertEqual(StoreFocus.shared.target, "store-gold")
        StoreFocus.shared.target = nil
    }

    func testStorePagesOpenOverTheScreenTheyCameFrom() {
        let store = GameStore()
        store.tab = .phone
        store.push(.box(.grand))
        XCTAssertEqual(store.tab, .phone)
        XCTAssertEqual(store.phonePath, [.box(.grand)])
    }

    func testAnAppRequestSurvivesTheOpening() {
        let store = GameStore()
        store.tab = .group
        store.openBank()
        XCTAssertEqual(store.tab, .group)
        XCTAssertNotNil(store.takeBankRequest())
        let later = GameStore()
        later.tab = .build
        later.openMarket(companyID: 3)
        XCTAssertEqual(later.path(for: .build), [.app(.market)])
        XCTAssertEqual(later.takeMarketRequest(), 3)
    }

    func testAPushNeverDropsTheScreensUnderIt() {
        XCTAssertEqual(GameStore.pushed([], .customise), [.customise])
        XCTAssertEqual(GameStore.pushed([.app(.settings)], .customise), [.app(.settings), .customise])
        XCTAssertEqual(GameStore.pushed([.company(5)], .company(1)), [.company(5), .company(1)])
        XCTAssertEqual(GameStore.pushed([], .market), [.app(.market)])
    }

    func testAnOperationsPartOpensOverItsSection() {
        let route: NavRoute = .companyPart(1, .operations, OpsPart.equipment.rawValue)
        let next: [NavRoute] = GameStore.pushed([], route)
        XCTAssertEqual(next, [.companyAt(1, .operations), .ops(1, OpsPart.equipment.rawValue)])
    }

    func testReplacingTheTopOfAnEmptyStackOpensTheRouteOnThisTab() {
        let store = GameStore()
        store.tab = .group
        store.replaceTop(with: .company(3))
        XCTAssertEqual(store.tab, .group)
        XCTAssertEqual(store.path(for: .group), [.company(3)])
    }
}
