import XCTest
import GameCore
import Simulation
@testable import Ledger

@MainActor
final class OneWayLookTests: XCTestCase {

    private var app: URL { URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Ledger") }

    private func source(_ path: String) throws -> String {
        try String(contentsOf: app.appendingPathComponent(path), encoding: .utf8)
    }

    private func files(containing text: String) throws -> Set<String> {
        let walker = try XCTUnwrap(FileManager.default.enumerator(at: app, includingPropertiesForKeys: nil))
        var found: Set<String> = []
        for case let url as URL in walker where url.pathExtension == "swift" {
            if try String(contentsOf: url, encoding: .utf8).contains(text) { found.insert(url.lastPathComponent) }
        }
        return found
    }

    func testMyLookOpensFromTheProfileOnly() throws {
        let rewards: Set<String> = ["RewardThumb.swift", "WardrobeView.swift"]
        XCTAssertEqual(try files(containing: "push(.customise").subtracting(rewards), ["ProfileView.swift", "TestHookRunner.swift"])
        let profile = try source("Features/Profile/ProfileView.swift")
        XCTAssertEqual(profile.components(separatedBy: "push(.customise").count, 2)
        XCTAssertTrue(profile.contains("profile-customise"))
    }

    func testCompanyLookOpensFromTheBrushOnly() throws {
        let pointers: Set<String> = ["WardrobeView.swift", "CompanySettings.swift"]
        XCTAssertEqual(try files(containing: "push(.wardrobeBusiness(").subtracting(pointers), ["CompanyDetailView.swift"])
        XCTAssertEqual(try files(containing: " CompanyLookPage("), ["CompanyRouteDestinations.swift", "PremisesUpgradePage.swift"])
        XCTAssertEqual(try files(containing: " CompanyBuildingLookPage("), ["CompanyLookPage.swift"])
        XCTAssertEqual(try source("Features/Company/CompanyDetailView.swift").components(separatedBy: "push(.wardrobeBusiness(").count, 2)
    }

    func testAThingForACompanyIsShownInCompanyLook() throws {
        let all: [SeasonReward] = SeasonRewards.all + GoldCosmetics.all.map { (g: GoldCosmetic) -> SeasonReward in g.item }
        let banner = try XCTUnwrap(all.first { (r: SeasonReward) -> Bool in r.kind == .backdrop && !r.fitsPlayerCard })
        XCTAssertEqual(BoxPrizeBar.keptText(.wear(banner), companies: 1).place, .company)
        XCTAssertNil(BoxPrizeBar.keptText(.wear(banner), companies: 0).place)
        XCTAssertTrue(try source("Design/RewardThumb.swift").contains("case .company: openCompanyLook()"))
        XCTAssertTrue(try source("Features/Wardrobe/WardrobeView.swift").contains("in .wardrobeBusiness(c.id) }"))
    }

    func testCompanySettingsLeadsToTheLookOnlyWhenTheBrushIsGone() throws {
        let settings = try source("Features/Company/CompanySettings.swift")
        XCTAssertEqual(settings.components(separatedBy: "push(.wardrobeBusiness(").count, 2)
        let row = try XCTUnwrap(settings.range(of: "settings-look"))
        XCTAssertTrue(settings[..<row.lowerBound].suffix(170).contains("if s.isClosed {"))
        XCTAssertTrue(try source("Features/Company/CompanyDetailView.swift").contains("if co.status == .open || co.status == .setup { lookBrush }"))
    }

    func testACompanyBeingSetUpHasTheBrushToo() throws {
        let page = try source("Features/Company/CompanyDetailView.swift")
        XCTAssertTrue(page.contains("title: \"Getting ready\", subtitle: co.name) { lookBrush }"))
    }

    func testTheProfileHoldsNoSecondWayIntoOtherPages() throws {
        let folder = ["ProfileView", "ProfileHeader", "ProfileBento", "ProfileSettingsCard"]
        for name in folder {
            let page = try source("Features/Profile/\(name).swift")
            for door in ["YourCardView", "PlayerCardShareButton", "usernameChange", "SignInButtons", "ProfileAccountCard", "openApp(.settings", "LevelLadder", "levelLadder"] {
                XCTAssertFalse(page.contains(door), "\(name) has \(door)")
            }
        }
        XCTAssertFalse(try source("Design/Components/ProfileFront.swift").contains("onName"))
    }

    func testTheNameChangesOnOnePage() throws {
        XCTAssertEqual(try files(containing: ".usernameChange(isPresented"), ["MyLookPages.swift"])
        let profile = try source("Features/Profile/ProfileView.swift")
        XCTAssertTrue(profile.contains("profile-fix-name"))
        XCTAssertTrue(profile.contains("$fixingName) { MyNamePage() }"))
    }

    func testACompanyIsRenamedOnOnePage() throws {
        XCTAssertEqual(try files(containing: "renameCompany(companyID"), ["CompanyRename.swift"])
        XCTAssertTrue(try source("Features/Wardrobe/CompanyLookPage.swift").contains("CompanyNamePage(companyID: companyID)"))
    }

    func testTheGroupNameStandsOnTheProfileOnlyWhileGroupIsLocked() throws {
        let profile = try source("Features/Profile/ProfileView.swift")
        XCTAssertTrue(profile.contains("store.tabLockReason(.group) != nil { GroupNameRow("))
    }

    func testYearTrophiesOpenNothingAndTrophiesSaysYearsAndDate() throws {
        let page = try source("Features/Trophies/TrophyShowcase.swift")
        XCTAssertFalse(page.contains("push(.trophies)"))
        XCTAssertTrue(page.contains("\"Won \\(t.times) years\""))
        XCTAssertTrue(page.contains("n.firstWon"))
    }

    func testWhichCompanyOnlyPicksACompany() throws {
        let page = try source("Features/Wardrobe/CompanyLookPages.swift")
        XCTAssertFalse(page.contains("company-which-mylook"))
        XCTAssertFalse(page.contains("company-which-settings"))
    }

    func testMyLookHoldsNoCompanyLook() throws {
        for path in ["Features/Wardrobe/WardrobeView.swift", "Features/Wardrobe/MyLookPages.swift"] {
            let page = try source(path)
            XCTAssertFalse(page.contains("CompanyLookPage("))
            XCTAssertFalse(page.contains("wardrobe-companies"))
        }
    }

    func testMyLookHoldsEveryPartOfThePlayer() throws {
        let front = try source("Features/Wardrobe/WardrobeView.swift")
        XCTAssertTrue(front.contains("[.outfit, .hair, .face, .extras]"))
        XCTAssertTrue(front.contains("cosmeticTryOn"))
        let more = try source("Features/Wardrobe/MyLookPages.swift")
        for row in ["wardrobe-name", "wardrobe-picture", "wardrobe-bankcard", "wardrobe-backdrop", "wardrobe-things", "wardrobe-share"] {
            XCTAssertTrue(more.contains("\"" + row + "\""), row)
        }
    }

    func testAGuestCanSignInWithEveryChoiceInSettingsAndReachesFriends() throws {
        let settings = try source("Features/Account/AccountSettingsGroup.swift")
        XCTAssertTrue(settings.contains("SignInButtons()"))
        XCTAssertTrue(settings.contains("friend code"))
        let links = try source("Features/Profile/ProfileBento.swift")
        XCTAssertEqual(links.components(separatedBy: "NavigationLink { FriendsScreen() }").count, 3)
        XCTAssertTrue(PhoneApp.everyday.contains(.settings))
    }

    func testTheCardListsASentOfferOnlyWhileItIsLive() throws {
        let e = try GameEngine.newGame(countryCode: "UK", playerName: "Tester", seed: 11, story: .fresh, tradeID: "cafe", tutorial: false)
        let card = PlayerCardData(name: "Tester", avatar: AvatarLook())
        func offer(_ id: String, selling: Bool, status: String) -> PrivateOffer {
            PrivateOffer(id: id, kind: "company", target: "1", title: "Harbour Coffee", selling: selling, status: status, currency: "GBP", amount: 1_000, counter: nil, otherName: "Mara", daysLeft: 3)
        }
        let places = CardSeenPlace.of(e, card: card, rank: 4, offers: [offer("a", selling: false, status: "open"), offer("b", selling: true, status: "open"), offer("c", selling: false, status: "declined")])
        XCTAssertEqual(places.map(\.id), ["rankings", "offer-a", "friends"])
        XCTAssertEqual(places.first?.line, "Rank #4 in Rankings")
        XCTAssertEqual(places[1].line, "Your offer to Mara")
    }
}
