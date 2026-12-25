import XCTest
import GameCore
import Simulation
import Businesses
import Finance
@testable import Ledger

@MainActor
final class NavGroupHomeTests: XCTestCase {
    private var app: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Ledger")
    }

    private func source(_ path: String) throws -> String {
        try String(contentsOf: app.appendingPathComponent(path), encoding: .utf8)
    }

    private func body(of name: String, in path: String) throws -> String {
        let text: String = try source(path)
        let start: Range<String.Index> = try XCTUnwrap(text.range(of: "struct \(name): View {") ?? text.range(of: "struct \(name)<"), "\(name) is not in \(path)")
        let rest: Substring = text[start.upperBound...]
        let end: String.Index = rest.range(of: "\n}\n")?.upperBound ?? rest.endIndex
        return String(rest[..<end])
    }

    private func engine() throws -> GameEngine {
        try GameEngine.newGame(countryCode: "UK", playerName: "Tester", seed: 4242)
    }

    func testBackFromACompanyOpenedFromAGroupPageLeavesOneLevel() {
        for page in [GroupPage.companies, .structure, .results] {
            let store = GameStore()
            store.tab = .group
            store.push(.groupPage(page))
            store.push(.entity("co1", .overview))
            XCTAssertEqual(store.path(for: .group), [.groupPage(page), .entity("co1", .overview)])
            store.setPath(Array(store.path(for: .group).dropLast()), for: .group)
            XCTAssertEqual(store.path(for: .group), [.groupPage(page)])
        }
    }

    func testChoosingTheGroupTabAgainLeavesAGroupPage() {
        let store = GameStore()
        store.tab = .group
        store.push(.groupPage(.people))
        store.selectTab(.group)
        XCTAssertTrue(store.path(for: .group).isEmpty)
    }

    func testTheGroupTabKeepsItsPagesAcrossATabSwitch() {
        let store = GameStore()
        store.tab = .group
        store.push(.groupPage(.companies))
        store.selectTab(.company)
        store.selectTab(.group)
        XCTAssertEqual(store.path(for: .group), [.groupPage(.companies)])
    }

    func testTheCompanyPageStaysWhereItIsWhenTheGameChanges() throws {
        let store = GameStore()
        store.tab = .company
        store.push(.companyAt(1, .staff))
        var e: GameEngine = try engine()
        e.update { s, _, _ in Payments.playerReceives(&s, 1_000, label: "Test funds") }
        store.engine = e
        XCTAssertEqual(store.path(for: .company), [.companyAt(1, .staff)])
    }

    func testEveryGroupPageLivesOnGroupUnderItsOwnKey() throws {
        let routes: [NavRoute] = GroupPage.allCases.map { (p: GroupPage) -> NavRoute in .groupPage(p) } + [.entityOwners("co1")]
        XCTAssertEqual(Set(routes.map { $0.key }).count, routes.count)
        for route in routes {
            XCTAssertEqual(route.homeTab, .group)
            let data: Data = try JSONEncoder().encode([route])
            XCTAssertEqual(try JSONDecoder().decode([NavRoute].self, from: data), [route])
        }
    }

    func testSellingMasterRightsSitsOnTopOfFranchising() throws {
        let old: [NavRoute] = [.entity("co1", .overview), .franchising(1)]
        XCTAssertEqual(GameStore.collapse(old, pushing: .entityOwners("co1")), old + [.entityOwners("co1")])
        XCTAssertTrue(try source("Features/Franchise/CompanyFranchise.swift").contains("store.push(.entityOwners(entity.id)"))
    }

    func testFoundingBackLeavesOneLevel() {
        XCTAssertEqual(FoundingBack.from(.trade, seeingAll: false, hasFirstChoices: true), .leave)
        XCTAssertEqual(FoundingBack.from(.trade, seeingAll: true, hasFirstChoices: true), .firstChoices)
        XCTAssertEqual(FoundingBack.from(.trade, seeingAll: true, hasFirstChoices: false), .leave)
        XCTAssertEqual(FoundingBack.from(.about, seeingAll: true, hasFirstChoices: true), .step(.trade))
        XCTAssertEqual(FoundingBack.from(.ready, seeingAll: false, hasFirstChoices: false), .step(.look))
        XCTAssertTrue((try? source("Features/Founding/FoundCompanyScreen.swift"))?.contains(".swipeBackEnabled(canStep:") == true)
    }

    func testContinueAfterFoundingDropsTheOldPageOnHome() {
        let store = GameStore()
        store.setPath([.company(1)], for: .company)
        store.tab = .group
        FoundingCenter.shared.leave(store: store)
        FoundingCenter.shared.landed()
        XCTAssertEqual(store.tab, .company)
        XCTAssertTrue(store.path(for: .company).isEmpty)
    }

    func testASignedFranchiseCountsAsAFoundedCompany() throws {
        let e: GameEngine = try engine()
        let brand = try XCTUnwrap(e.franchiseBrands().first)
        let city: String = e.state.player.cityID
        let franchise: ContractPurchase = .franchise(brand: brand.id, city: city, name: "", listing: nil, buy: false)
        XCTAssertEqual(franchise.founded(e), ContractPurchase.Founded(tradeID: brand.tradeID, cityID: city))
        XCTAssertNil(ContractPurchase.expansion(company: 1, country: "NO").founded(e))
    }

    func testEveryPageOfGroupAndFoundingHasASharedBackControl() throws {
        let pages: [(String, String)] = [
            ("GroupPeoplePage", "Features/Group/GroupPeoplePage.swift"),
            ("GroupResultsPage", "Features/Group/GroupHome.swift"),
            ("GroupBrandPage", "Features/Group/GroupHome.swift"),
            ("GroupChainPage", "Features/Group/GroupChain.swift"),
            ("GroupChainGapPage", "Features/Group/GroupChain.swift"),
            ("GroupHeadOfficePage", "Features/Group/GroupHeadOffice.swift"),
            ("GroupDirectorPage", "Features/Group/GroupHeadOffice.swift"),
            ("GroupDirectorHirePage", "Features/Group/GroupHeadOffice.swift"),
            ("GroupOfficePickerPage", "Features/Group/GroupHeadOffice.swift"),
            ("GroupRightHandPage", "Features/Group/GroupHeadOffice.swift"),
            ("GroupGoalsPage", "Features/Group/GroupGoals.swift"),
            ("GroupCompaniesPage", "Features/Group/CompaniesView.swift"),
            ("GroupGrowPage", "Features/Group/GroupAddMenu.swift"),
            ("GroupEntityPage", "Features/Group/GroupEntityPage.swift"),
            ("GroupGrowScreen", "Features/Group/GroupEntityPage.swift"),
            ("GroupNamePage", "Features/Group/GroupName.swift"),
            ("BoardMorePage", "Features/Group/GroupBoardStates.swift"),
            ("OwnershipMorePage", "Features/Company/CompanyOwnership.swift"),
            ("OwnerOfferPage", "Features/Company/CompanyOwnership.swift"),
            ("BoardMeetingScreen", "Features/Group/GroupBoardroom.swift"),
            ("GivingView", "Features/Company/GivingView.swift"),
            ("PartnersPage", "Features/JointVentures/PartnersPage.swift"),
            ("FranchisesView", "Features/Franchise/FranchiseBrandsView.swift"),
            ("BrandMeetingView", "Features/Franchise/FranchiseBrandsView.swift"),
            ("StartFranchisedView", "Features/Franchise/FranchiseBrandsView.swift"),
            ("BrandPage", "Features/Franchise/BrandPage.swift"),
            ("FranchisingScreen", "Features/Franchise/CompanyFranchise.swift"),
            ("FranchiseTermsPage", "Features/Franchise/CompanyFranchise.swift"),
            ("ChainSupplyContractPage", "Features/Contracts/ChainSupplyContract.swift"),
            ("PartnerDetailPage", "Features/JointVentures/JointVenturePartnerShares.swift"),
        ]
        let controls: [String] = ["LookPage(", ".mbScreen(", "CityPageBar(", "MBTaskPage(", "PaperSignPage("]
        for (name, path) in pages {
            let text: String = try body(of: name, in: path)
            XCTAssertTrue(controls.contains { text.contains($0) }, "\(name) draws no shared back control")
        }
        XCTAssertTrue(try source("Features/Contracts/ContractPaperKit.swift").contains("MBAppBack("))
        XCTAssertTrue(try source("Features/Founding/FoundCompanyScreen.swift").contains(".mbScreen("))
    }

    func testTheStartMenuPagesCanBeLeft() throws {
        XCTAssertTrue(try source("Features/Account/TermsView.swift").contains("CityPageBar("))
        let start: String = try source("Features/Start/StartView.swift")
        XCTAssertTrue(start.contains("close: { leaveTerms() }"))
        XCTAssertFalse(start.contains("AppleStartGate()"))
    }
}
