import XCTest
@testable import Ledger

@MainActor
final class NavigationRoutingTests: XCTestCase {

    private var sampleRoutes: [NavRoute] {
        [
            .company(1), .newCompany, .market, .companyAt(1, .staff), .companyPart(1, .finances, "Ownership"), .ops(1, "Supply"),
            .companyCustomise(1), .dealerAddons(1), .companySettings(1), .hire(1), .app(.bank), .app(.store), .app(.profile),
            .entity("co1", .overview), .suppliers, .supplier(1, "line"), .chain(1), .franchising(1), .startup("s1"),
            .galleryEmpire("e"), .cabinet, .customise, .seasonPass, .gallery, .saves, .galleryStates, .decisionChat(1),
            .abroad(1), .loanTalk(nil), .bankerTalk(1), .box(.cabinet), .trophies, .storeShelf, .franchises
        ]
    }

    func testEveryRouteHasOneHomeTabAndItsTrailStartsThere() {
        for route in sampleRoutes {
            XCTAssertEqual(route.trail.first, route.canonical.homeTab.title, "\(route)")
        }
    }

    func testEveryPhoneAppLivesOnThePhoneExceptTheStore() {
        for app in PhoneApp.allCases {
            XCTAssertEqual(app.homeTab, app == .store ? .custom : .phone, app.rawValue)
            XCTAssertEqual(NavRoute.app(app).homeTab, app.homeTab)
        }
    }

    func testTheStoreAppIsTheRootOfTheStoreTabAndEveryOtherRouteIsAStackPage() {
        XCTAssertEqual(NavRoute.app(.store).placement, .tabRoot(.custom))
        for route in sampleRoutes where route != .app(.store) {
            XCTAssertEqual(route.placement, .stack(route.canonical.homeTab), "\(route)")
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
        XCTAssertEqual(NavRoute.cabinet.trail, ["Phone", "Profile"])
        XCTAssertEqual(NavRoute.galleryStates.trail, ["Phone", "Settings", "Gallery"])
        XCTAssertEqual(NavRoute.company(1).trail, ["Home"])
        XCTAssertEqual(NavRoute.box(.cabinet).trail, ["Store"])
        XCTAssertEqual(NavRoute.startup("s").trail, ["Startups"])
        XCTAssertEqual(NavRoute.entity("e", .overview).trail, ["Group"])
    }

    func testOpeningFromAnotherTabSwitchesAndPushesOnce() {
        let store = GameStore()
        store.tab = .group
        store.setPath([.entity("co1", .overview)], for: .group)
        store.push(.app(.bank))
        XCTAssertEqual(store.tab, .phone)
        XCTAssertEqual(store.phonePath, [.app(.bank)])
        XCTAssertEqual(store.previousTab, .group)
        XCTAssertEqual(store.path(for: .group), [.entity("co1", .overview)], "the tab left keeps its own stack")
        store.push(.app(.bank))
        XCTAssertEqual(store.phonePath, [.app(.bank)], "a second tap does not push a second copy")
    }

    func testOpeningTheSamePageAgainLaterDoesNotStackACopy() {
        let store = GameStore()
        store.setPath([.company(1)], for: .company)
        store.tab = .phone
        store.push(.company(1))
        XCTAssertEqual(store.tab, .company)
        XCTAssertEqual(store.path(for: .company), [.company(1)])
    }

    func testOpeningFromAnotherTabReplacesTheStackOfTheHomeTab() {
        let store = GameStore()
        store.setPath([.company(1), .companyAt(1, .market)], for: .company)
        store.tab = .phone
        store.push(.company(2))
        XCTAssertEqual(store.tab, .company)
        XCTAssertEqual(store.path(for: .company), [.company(2)])
    }

    func testOpeningOnTheHomeTabStacksOnTopOfTheOpenPages() {
        let store = GameStore()
        store.setPath([.company(1)], for: .company)
        store.push(.company(2))
        XCTAssertEqual(store.path(for: .company), [.company(1), .company(2)])
        XCTAssertEqual(store.tab, .company)
    }

    func testPagesOfAnAppOpenedFromAnotherTabStandOnTheApp() {
        let store = GameStore()
        store.tab = .custom
        store.push(.cabinet)
        XCTAssertEqual(store.tab, .phone)
        XCTAssertEqual(store.phonePath, [.app(.profile), .cabinet])
        store.tab = .group
        store.push(.loanTalk(nil))
        XCTAssertEqual(store.phonePath, [.app(.bank), .loanTalk(nil)])
        XCTAssertEqual(store.tab, .phone)
    }

    func testPagesOpenedFromTheirAppKeepTheStackUnderThem() {
        let store = GameStore()
        store.tab = .phone
        store.setPath([.app(.bank)], for: .phone)
        store.push(.loanTalk(nil))
        XCTAssertEqual(store.phonePath, [.app(.bank), .loanTalk(nil)])
        store.push(.bankerTalk(4))
        XCTAssertEqual(store.phonePath, [.app(.bank), .loanTalk(nil), .bankerTalk(4)])
        store.push(.cabinet)
        XCTAssertEqual(store.phonePath, [.app(.profile), .cabinet], "another app's page starts from its own app")
    }

    func testProfilePagesAreRoutesAndOpenUnderTheProfile() {
        let store = GameStore()
        store.tab = .phone
        for route in [NavRoute.customise, .cabinet, .trophies] {
            store.setPath([.app(.profile)], for: .phone)
            store.push(route)
            XCTAssertEqual(store.phonePath, [.app(.profile), route])
        }
    }

    func testTheStoreOpensAtItsRootFromAnywhere() {
        let store = GameStore()
        store.tab = .phone
        store.setPath([.box(.cabinet), .storeShelf], for: .custom)
        let token = store.rootToken(.custom)
        store.openApp(.store)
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
        store.openStoreGold()
        XCTAssertEqual(store.tab, .custom)
        XCTAssertTrue(store.path(for: .custom).isEmpty)
        XCTAssertEqual(StoreFocus.shared.target, "store-gold")
        StoreFocus.shared.target = nil
    }

    func testStorePagesOpenOnTheStoreTab() {
        let store = GameStore()
        store.tab = .phone
        store.push(.box(.grand))
        XCTAssertEqual(store.tab, .custom)
        XCTAssertEqual(store.path(for: .custom), [.box(.grand)])
        store.push(.storeShelf)
        XCTAssertEqual(store.path(for: .custom), [.box(.grand), .storeShelf])
    }

    func testTheSeasonPassOpensUnderGoalsOnThePhone() {
        let store = GameStore()
        store.tab = .custom
        store.push(.seasonPass)
        XCTAssertEqual(store.tab, .phone)
        XCTAssertEqual(store.phonePath, [.app(.season), .seasonPass])
    }

    func testAnAppRequestSurvivesTheTabSwitch() {
        let store = GameStore()
        store.tab = .group
        store.openBank(.personal)
        XCTAssertEqual(store.tab, .phone)
        XCTAssertNotNil(store.takeBankRequest())
        store.tab = .projects
        store.openMarket(companyID: 3)
        XCTAssertEqual(store.tab, .phone)
        XCTAssertEqual(store.takeMarketRequest(), 3)
    }

    func testTheOpenedStackForARouteIsBuiltOnceWhateverTheStartingPoint() {
        XCTAssertEqual(GameStore.opened(.cabinet, in: [], crossTab: false), [.app(.profile), .cabinet])
        XCTAssertEqual(GameStore.opened(.cabinet, in: [.app(.profile)], crossTab: false), [.app(.profile), .cabinet])
        XCTAssertEqual(GameStore.opened(.cabinet, in: [.app(.profile), .customise], crossTab: false), [.app(.profile), .customise, .cabinet])
        XCTAssertEqual(GameStore.opened(.cabinet, in: [.app(.profile)], crossTab: true), [.app(.profile), .cabinet])
        XCTAssertEqual(GameStore.opened(.company(1), in: [.company(5)], crossTab: true), [.company(1)])
        XCTAssertEqual(GameStore.opened(.company(1), in: [.company(5)], crossTab: false), [.company(5), .company(1)])
        XCTAssertEqual(GameStore.opened(.market, in: [], crossTab: true), [.app(.market)])
    }

    func testAnOperationsPartOpensOverItsSection() {
        let route: NavRoute = .companyPart(1, .operations, OpsPart.supply.rawValue)
        let next: [NavRoute] = GameStore.opened(route, in: [], crossTab: false)
        XCTAssertEqual(next, [.companyAt(1, .operations), .ops(1, OpsPart.supply.rawValue)])
    }

    func testReplacingTheTopOfAnEmptyStackOpensTheRouteOnItsHomeTab() {
        let store = GameStore()
        store.tab = .group
        store.replaceTop(with: .company(3))
        XCTAssertEqual(store.tab, .company)
        XCTAssertEqual(store.path(for: .company), [.company(3)])
    }
}
