import XCTest
import Foundation
import GameCore
import Countries
import Finance
@testable import Businesses
@testable import Simulation

final class LaterFeaturesTests: XCTestCase {
    private var app: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../../App/Ledger").standardizedFileURL
    }

    private func game(ladder: Bool = false) throws -> GameEngine { try ScenarioTests.engine("UK", ladder: ladder) }

    private func pass(_ e: inout GameEngine, weeks: Int) {
        ScenarioTests.play(&e, days: weeks * 7)
    }

    private func openCafe(_ e: inout GameEngine) -> Int {
        let cafe = ScenarioTests.start(&e, "cafe")
        e.update { s, _, _ in s.companies[s.companyIndex(cafe)!].status = .open }
        return cafe
    }

    private let entrances: [(file: String, entrance: String, guardedBy: String)] = [
        ("Features/Profile/ProfileBento.swift", "{ trophies }", "offers(.trophiesAndCollections)"),
        ("Features/Group/GroupHome.swift", "group-trophies", "offers(.trophiesAndCollections)"),
        ("Features/Trophies/TrophyShowcase.swift", "Text(\"Year trophies\")", "offers(.trophiesAndCollections)"),
        ("Features/Trophies/ProfileShelf.swift", "profile-collections", "offers(.trophiesAndCollections)"),
        ("Features/Luxury/MuseumPages.swift", "items: rooms(read)", ""),
        ("Features/Staff/ManagerPage.swift", "manager-assistant", "showsAssistantManager"),
        ("Features/Company/CompanyManagement.swift", "OrgNode(id: \"a\"", "showsAssistantManager"),
        ("Features/Founding/FoundCompanySteps.swift", "new-company-franchise", "offers(.franchise)"),
        ("Features/Franchise/CompanyFranchise.swift", "store.push(.franchising(companyID))", "showsFranchising"),
        ("Features/Company/EntityExpansion.swift", "FranchiseeCard(engine: e", "offers(.franchise)"),
        ("Features/Group/GroupHome.swift", "Figures.counted(units, \"franchise unit\"", "offers(.franchise)"),
        ("Features/Company/GrowthBrandResearch.swift", "openRow\n", "showsMarketResearch"),
        ("Features/Company/CompanySales.swift", "allPrices(words) }", "offers(.allPrices)"),
        ("Features/Company/CompanySales.swift", "CompanyDiscountCard(", "offers(.discounts)"),
        ("Features/Company/ItemPriceSheet.swift", "item-price-all", "offers(.allPrices)"),
        ("Features/Company/ItemPriceSheet.swift", "promotion(promotions(pg.item)", ""),
        ("Features/Company/NewItemSheet.swift", "{ ownName }", "offers(.ownProducts)"),
        ("Features/Company/CompanyOwnership.swift", "owners-pause", "offers(.closeForAWhile)"),
        ("Features/Company/PremisesUpgradePage.swift", "premises-looks", "showsBuildingLooks"),
        ("Features/Build/BuildingFloorsPage.swift", "building-change-style", "showsBuildingStyles"),
        ("Features/Build/BuildHereScreen.swift", "HouseLookPicker(plotID", "offers(.buildingCustomising)"),
        ("Features/Build/BuildHereScreen.swift", "identifier: \"build-style\"", "offers(.buildingCustomising)"),
        ("Features/Suppliers/CompanySuppliers.swift", "suppliers-warehouse", "offers(.harbourWarehouse)"),
        ("Features/Suppliers/CompanySuppliers.swift", "CompanyVansCard(", "offers(.deliveryVans)"),
        ("Features/Wardrobe/CompanyLookModel.swift", "var parts: [BuildingLookPart]", "showsBuildingLooks"),
        ("Features/Build/PlaceLandSection.swift", "city-protect", "offers(.placeProtection)"),
        ("Features/Build/PlotScreen.swift", "plot-protect", "offers(.placeProtection)"),
        ("Features/Build/CityPlaceCard.swift", "city-filter", "offers(.placeProtection)"),
        ("Features/Build/CityPlaceCard.swift", "city-contest-ask", "offers(.placeContests)"),
        ("Features/Build/CityPlaceCard.swift", "out.append(.contest)", "offers(.placeContests)"),
        ("Features/Build/CityNeighbourActions.swift", "city-contests-open", "offers(.placeContests)"),
        ("Features/Build/CityNeighbourActions.swift", "city-contest-ask", "offers(.placeContests)"),
        ("Features/Build/CityNeighbourActions.swift", "city-records-contests", "offers(.placeContests)"),
        ("Features/Build/CityContestPages.swift", "city-contest-again", "offers(.placeContests)"),
        ("Features/Build/CityMapSearch.swift", "city-layer-vans", "offers(.deliveryVans)"),
        ("Features/Wardrobe/CompanyLookPage.swift", ".companyShows(companyID)", "offers(.companyShowcase)"),
        ("Features/Wardrobe/CompanyLookPage.swift", "company-card-share", "offers(.companyShowcase)"),
    ]

    func testEveryWayInAsksTheOneList() throws {
        for way in entrances {
            let source = try String(contentsOf: app.appendingPathComponent(way.file), encoding: .utf8)
            let found = try XCTUnwrap(source.range(of: way.entrance), "\(way.file): \(way.entrance)")
            guard !way.guardedBy.isEmpty else { continue }
            XCTAssertTrue(source[..<found.upperBound].suffix(1000).contains(way.guardedBy), "\(way.file): \(way.entrance) is not behind \(way.guardedBy)")
        }
    }

    func testTheCompanyLookHasNoCompanySwitcher() throws {
        for name in ["CompanyLookPage.swift", "CompanyLookPages.swift"] {
            let source = try String(contentsOf: app.appendingPathComponent("Features/Wardrobe/" + name), encoding: .utf8)
            XCTAssertFalse(source.contains("company-switch"), name)
            XCTAssertFalse(source.contains("CompanyWhichPage"), name)
        }
    }

    func testEveryFeatureTheOwnerNamedIsOnTheList() {
        XCTAssertEqual(LaterFeatures.hidden, Set(LaterFeature.allCases))
    }

    func testLevelListsAndNewAtLevelPromiseNothingHidden() throws {
        let gone: [LevelFeature] = [.research, .franchise]
        for level in 1...60 {
            XCTAssertFalse(FeatureUnlocks.unlocks(atLevel: level).contains { gone.contains($0.feature) })
        }
        XCTAssertFalse(LevelGates.ladder().flatMap(\.unlocks).contains { gone.contains($0.feature) })
        var e = try game(ladder: true)
        e.update { s, _, _ in PlayerLevel.award(&s, PlayerLevel.threshold(40)) }
        XCTAssertFalse(e.pendingNotices().contains { $0.id == "level.research" || $0.id == "level.franchise" })
        e = try game(ladder: true)
        while let next = FeatureUnlocks.nextUnlock(e.state) {
            XCTAssertFalse(gone.contains(next.feature))
            e.update { s, _, _ in PlayerLevel.award(&s, PlayerLevel.threshold(next.level) - PlayerLevel.info(s).xp) }
        }
    }

    func testGoalsAskForNothingHidden() throws {
        let e = try game()
        let words = ["franchis", "research", "assistant", "trophy", "trophies", "collection", "football", "discount"]
        for path in Ambitions.paths {
            for tier in 0..<6 {
                for goal in Ambitions.milestones(e.state, e.data, path: path.id, tier: tier) {
                    let line = String(describing: goal).lowercased()
                    XCTAssertFalse(words.contains { line.contains($0) }, "\(path.id) \(tier): \(line)")
                }
            }
        }
    }

    func testStoreAndBoxesOfferNoBuildingStyleButOwnedOnesStay() {
        XCTAssertFalse(GoldCosmetics.storeItems.contains { $0.item.kind == .buildingStyle })
        for rarity in BoxRarity.allCases {
            XCTAssertFalse(GoldCosmetics.boxPool(rarity, owned: []).contains { $0.item.kind == .buildingStyle })
        }
        XCTAssertNotNil(GoldCosmetics.cosmetic("style.paris"))
    }

    func testAFootballClubCannotBeStartedAndOneOwnedKeepsRunning() throws {
        var e = try game()
        let club = try XCTUnwrap(e.data.catalog["club"])
        XCTAssertTrue(SpecialFamilies.isRetired(club))
        guard case .ok(let id) = e.foundClub(countryCode: "UK", allowRetired: true) else { return XCTFail("no club") }
        pass(&e, weeks: 4)
        XCTAssertEqual(e.state.company(id)?.status.isLive, true)
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
    }

    func testAnAssistantAlreadyHiredStaysAndCanBeReached() throws {
        var e = try game()
        let cafe = ScenarioTests.start(&e, "cafe")
        XCTAssertFalse(e.showsAssistantManager(companyID: cafe))
        e.update { s, _, _ in
            let i = s.companyIndex(cafe)!
            s.companies[i].set(CompanyKey.assistant, .object(["npc": 900002, "wage": 2500]))
        }
        XCTAssertTrue(e.showsAssistantManager(companyID: cafe))
    }

    func testARunningFranchiseKeepsRunningWithoutAnyFranchisePage() throws {
        var e = try game()
        let cafe = ScenarioTests.start(&e, "cafe")
        XCTAssertFalse(e.showsFranchising(companyID: cafe))
        XCTAssertFalse(e.showsFranchiseAlerts)
        e.update { s, _, _ in
            let i = s.companyIndex(cafe)!
            s.companies[i].status = .open
            PlayerLevel.award(&s, PlayerLevel.threshold(LevelGates.level(.franchise)))
        }
        XCTAssertEqual(e.startFranchise(companyID: cafe), .ok)
        pass(&e, weeks: 4)
        XCTAssertFalse(e.showsFranchising(companyID: cafe))
        XCTAssertFalse(e.showsFranchiseAlerts)
        XCTAssertTrue(e.isFranchisor(companyID: cafe))
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
    }

    func testAFranchiseShopKeepsRunningWithoutAnyFranchisePage() throws {
        var e = try game()
        let cafe = ScenarioTests.start(&e, "cafe")
        e.update { s, _, _ in
            let i = s.companyIndex(cafe)!
            s.companies[i].status = .open
            s.companies[i].set(CompanyKey.franchisee, .object(["brandId": "x", "brandName": "X"]))
        }
        XCTAssertFalse(e.showsFranchiseAlerts)
        pass(&e, weeks: 1)
        XCTAssertFalse(try XCTUnwrap(e.state.company(cafe)).value(CompanyKey.franchisee).isNull)
    }

    func testAPaidResearchOrderStillArrives() throws {
        var e = try game()
        let cafe = openCafe(&e)
        XCTAssertFalse(e.showsMarketResearch(companyID: cafe))
        let option = try XCTUnwrap(e.researchOptions(companyID: cafe).first)
        XCTAssertEqual(e.buyResearch(companyID: cafe, optionID: option.id), .applied)
        XCTAssertTrue(e.showsMarketResearch(companyID: cafe))
        pass(&e, weeks: option.weeks + 1)
        XCTAssertEqual(e.research(companyID: cafe).count, 1)
        XCTAssertTrue(e.showsMarketResearch(companyID: cafe))
    }

    func testADecoratedBuildingKeepsItsLookPages() throws {
        var e = try game()
        guard case .success(let out) = e.startCompanyChoosingPremises(tradeID: "cafe", cityID: e.state.player.cityID, size: 1, name: nil, pick: .init(listingIndex: 2, buy: false)) else { return XCTFail("not started") }
        let id = out.companyID
        XCTAssertFalse(e.showsBuildingLooks(companyID: id))
        let building = try XCTUnwrap(e.premisesLookRead(companyID: id)?.building)
        XCTAssertFalse(e.showsBuildingStyles(of: building))
        XCTAssertEqual(e.usePremisesLook(companyID: id, itemID: "wall.plaster.1"), .applied)
        XCTAssertTrue(e.showsBuildingLooks(companyID: id))
        XCTAssertTrue(e.showsBuildingStyles(of: building))
        XCTAssertEqual(e.premisesLookRead(companyID: id)?.look.chosen["wall"], "wall.plaster.1")
    }

    func testAnOpenFranchiseQuestionIsClosedOnLoad() throws {
        var e = try game()
        let cafe = openCafe(&e)
        var id = 0
        e.update { s, _, _ in
            id = s.postEvent(kind: "ask", from: "Investor", title: "An investor wants one", body: "", companyID: cafe,
                             options: [JSONValue.option("Look at franchising", ""), JSONValue.option("Not yet", "")],
                             data: .object(["id": .string("g_franinq")]), event: "g_franinq")
        }
        XCTAssertTrue(e.openDecisions.contains { $0.id == id })
        let loaded = GameEngine(state: e.state, data: e.data, events: e.events, marketing: e.marketing)
        XCTAssertFalse(loaded.openDecisions.contains { $0.id == id })
        XCTAssertTrue(loaded.state.messages.contains { $0.id == id })
        XCTAssertEqual(loaded.state.cash, e.state.cash)
    }

    func testHalfAYearBringsNoWeeklyPlanAndNoInventedOffer() throws {
        var e = try game()
        let cafe = openCafe(&e)
        var offers = 0, possible = 0
        for _ in 0..<(26 * 7) {
            e.orderWhatIsShort()
            _ = e.nextDay()
            if DailyOrders.offer(e.state, data: e.data) != nil { possible += 1 }
            if e.dayOffer != nil { offers += 1 }
        }
        XCTAssertEqual(e.state.company(cafe)?.status, .open)
        XCTAssertGreaterThanOrEqual(e.state.week, 25)
        XCTAssertEqual(offers, 0)
        XCTAssertGreaterThan(possible, 0)
        XCTAssertFalse(e.state.messages.contains { $0.actionID == DailyOrders.action })
        XCTAssertFalse(e.state.messages.contains { $0.actionID == WeeklyFocus.action })
        XCTAssertFalse(FeatureUnlocks.listed.contains { $0.feature == .weeklyPlan })
    }

    func testAnOpenWeeklyPlanAndOfferAreClosedOnLoad() throws {
        var e = try game()
        _ = openCafe(&e)
        e.update { s, data, _ in
            WeeklyFocus.offer(&s, data: data)
            let offer = DayOffer(kind: .bulkOrder, companyID: s.companies[0].id, title: "Bulk order", detail: "", revenue: 900, cost: 300, fee: 0, saving: 0)
            DayLoop.edit(&s) { (v: inout JSONValue) -> Void in v["offer"] = DayOffers.json(offer) }
            s.postEvent(kind: "ask", from: "Ava Brown", title: "Special order", body: "", companyID: s.companies[0].id, tone: "n", status: "open",
                        options: [.option("Accept", ""), .option("Not now", "")], action: DailyOrders.action, data: .object([:]), expiresWeek: s.week + 1)
        }
        XCTAssertTrue(e.openDecisions.contains { $0.actionID == WeeklyFocus.action })
        XCTAssertTrue(e.openDecisions.contains { $0.actionID == DailyOrders.action })
        XCTAssertNotNil(e.dayOffer)
        let loaded = GameEngine(state: e.state, data: e.data, events: e.events, marketing: e.marketing)
        XCTAssertFalse(loaded.openDecisions.contains { $0.actionID == WeeklyFocus.action })
        XCTAssertNil(loaded.dayOffer)
        XCTAssertFalse(loaded.openDecisions.contains { $0.actionID == DailyOrders.action })
        XCTAssertEqual(loaded.state.cash, e.state.cash)
        XCTAssertEqual(PlayerLevel.info(loaded.state).xp, PlayerLevel.info(e.state).xp)
    }

    func testAnOwnProductStaysOnSale() throws {
        var e = try game()
        let cafe = openCafe(&e)
        for item in e.salesItems(companyID: cafe).prefix(3) { _ = e.setItemOffered(companyID: cafe, itemID: item.id, on: false) }
        XCTAssertEqual(e.addSalesItem(companyID: cafe, name: "Plum tart", isService: false), .applied)
        pass(&e, weeks: 2)
        XCTAssertTrue(e.salesItems(companyID: cafe).contains { $0.name == "Plum tart" })
    }

    func testADiscountAlreadySetRunsItsWeeksAndEnds() throws {
        var e = try game()
        let cafe = openCafe(&e)
        let percent = try XCTUnwrap(e.discountRead(companyID: cafe)?.options.first)
        XCTAssertEqual(e.startDiscount(companyID: cafe, percent: percent, weeks: 2), .applied)
        XCTAssertEqual(e.discountRead(companyID: cafe)?.percent, percent)
        pass(&e, weeks: 4)
        XCTAssertEqual(e.discountRead(companyID: cafe)?.percent, 0)
    }
}
