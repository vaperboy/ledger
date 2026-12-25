import XCTest
@testable import Ledger

@MainActor
final class NavigationBackPhoneTests: XCTestCase {
    private var sources: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Ledger")
    }

    private func source(_ path: String) throws -> String {
        try String(contentsOf: sources.appendingPathComponent(path), encoding: .utf8)
    }

    func testALinkInAMessageClosesTheMessageBeforeItOpensAnything() {
        var steps: [String] = []
        MessageDetail.follow({ steps.append("open") }, leaving: { steps.append("close") })
        XCTAssertEqual(steps, ["close", "open"])
    }

    func testBackOnABankSubPageChosenFromTheAccountReturnsToTheAccount() {
        XCTAssertTrue(BankApp.backGoesToAccount(.loans, linked: nil))
        XCTAssertTrue(BankApp.backGoesToAccount(.tax, linked: nil))
        XCTAssertTrue(BankApp.backGoesToAccount(.statements, linked: nil))
        XCTAssertFalse(BankApp.backGoesToAccount(.account, linked: nil))
    }

    func testBackOnABankSubPageReachedByALinkLeavesTheBank() {
        XCTAssertFalse(BankApp.backGoesToAccount(.tax, linked: BankApp.linkedTab(.tax, alreadyShown: false)))
        XCTAssertTrue(BankApp.backGoesToAccount(.tax, linked: BankApp.linkedTab(.tax, alreadyShown: true)))
    }

    func testBackFromACompanyPickedInAtlasReturnsToTheCompanyList() throws {
        XCTAssertTrue(AtlasApp.stepsBackToCompanies(pickedFromList: true, companies: 2))
        XCTAssertFalse(AtlasApp.stepsBackToCompanies(pickedFromList: false, companies: 2))
        XCTAssertFalse(AtlasApp.stepsBackToCompanies(pickedFromList: true, companies: 1))
        let atlas = try source("Features/Insurance/AtlasApp.swift")
        XCTAssertTrue(atlas.contains(".mbBack(stepsToCompanies"), "the back button")
        XCTAssertTrue(atlas.contains("step: { reopenCompanies() }"), "the edge swipe")
    }

    func testTheBankTaxTabStepsBackByButtonAndBySwipe() throws {
        let account = try source("Features/Bank/BankAccountView.swift")
        XCTAssertTrue(account.contains(".mbBack(stepsToAccount"), "the back button")
        XCTAssertTrue(account.contains(".swipeBackEnabled(canStep: { tabActive && stepsToAccount }"), "the edge swipe")
    }

    func testNewsChosenInTheInboxStepsBackToTheMessages() {
        let selection = PhoneTabSelection(app: .inbox, tab: nil, memory: [:])
        selection.tab = .news
        XCTAssertTrue(selection.stepsBackToInbox)
        let remembered = PhoneTabSelection(app: .inbox, tab: nil, memory: selection.memory(.inbox))
        XCTAssertTrue(remembered.stepsBackToInbox)
    }

    func testNewsReachedByALinkGoesBackWhereItCameFrom() {
        let selection = PhoneTabSelection(app: .inbox, tab: .news, memory: [:])
        XCTAssertFalse(selection.stepsBackToInbox)
        selection.tab = .inbox
        selection.tab = .news
        XCTAssertTrue(selection.stepsBackToInbox)
    }

    func testYourLoansKeepsTheMoneyPageUnderneath() {
        let store = GameStore()
        store.tab = .phone
        store.setPath([.app(.bank)], for: .phone)
        store.setPath([.app(.bank), .moneyTrouble], for: .phone)
        store.push(.bankLoans, here: true)
        XCTAssertEqual(store.path(for: .phone), [.app(.bank), .moneyTrouble, .bankLoans])
        store.setPath(Array(store.path(for: .phone).dropLast()), for: .phone)
        XCTAssertEqual(store.path(for: .phone), [.app(.bank), .moneyTrouble], "back leaves one level")
    }

    func testTheHomeDesignsStayUnderFindLand() {
        let before: [NavRoute] = [.app(.marketplace), .homeDesigns]
        XCTAssertEqual(GameStore.pushed(before, .findLand(.house)), before + [.findLand(.house)])
    }

    func testAnotherTabKeepsItsStackWhileThePhoneGoesBack() {
        let store = GameStore()
        store.setPath([.company(1)], for: .company)
        store.setPath([.app(.bank)], for: .phone)
        store.setPath([], for: .phone)
        XCTAssertEqual(store.path(for: .company), [.company(1)])
    }

    func testEveryPagePresentedByThePhoneAppsHasASharedWayOut() throws {
        let pages: [(file: String, page: String, control: String)] = [
            ("Features/Bank/MoneyTroublePage.swift", "struct BankLoansPage", ".mbScreen("),
            ("Features/Bank/MoneyTroublePage.swift", "struct MoneyTroublePage", ".mbScreen("),
            ("Features/Bank/BankAccountView.swift", "struct BankAccountScreen", ".mbScreen("),
            ("Features/Homes/HouseScreen.swift", "struct HomesForSalePage", ".mbScreen("),
            ("Features/Homes/HouseScreen.swift", "struct HouseListPage", ".mbScreen("),
            ("Features/Homes/HomePages.swift", "struct HomeOfferPage", ".mbScreen("),
            ("Features/Homes/HomeDesigns.swift", "struct HomeDesignsPage", ".mbScreen("),
            ("Features/Contracts/ContractPaperKit.swift", "struct ContractDesk", "MBAppBack("),
            ("Features/Market/MarketApp.swift", "private struct PitchNewPage", "MBTaskPage("),
            ("Features/Market/MarketInvest.swift", "struct MarketSellPick", "MBTaskPage("),
            ("Features/News/NewsView.swift", "private struct NewsHeader", "InboxTitleBar("),
            ("Features/Inbox/InboxHeader.swift", "struct InboxTitleBar", "MBAppBack(")
        ]
        for p in pages {
            let text: String = try source(p.file)
            guard let start = text.range(of: p.page) else {
                XCTFail("\(p.page) is not in \(p.file)")
                continue
            }
            let rest: Substring = text[start.upperBound...]
            let end: String.Index = rest.range(of: "\n}\n")?.upperBound ?? rest.endIndex
            XCTAssertTrue(rest[..<end].contains(p.control), "\(p.page) has no \(p.control)")
        }
    }

    func testTheStepsInsideAPageAreWiredToTheHeaderBack() throws {
        XCTAssertTrue(try source("Features/Homes/HouseScreen.swift").contains(".mbBack(choosing ?"))
        XCTAssertTrue(try source("Features/Market/MarketApp.swift").contains(".mbBack(trade == nil ?"))
        XCTAssertTrue(try source("Features/Bank/BankAccountView.swift").contains(".mbBack(stepsToAccount ?"))
        XCTAssertTrue(try source("Features/News/NewsView.swift").contains(".mbBack(selection.stepsBackToInbox ?"))
    }

    func testSigningFromAListingOrAnOfferKeepsThatPageUntilItIsSigned() throws {
        XCTAssertFalse(try source("Features/AirStay/AirStayApp.swift").contains("store.push(.contractDeal("))
        XCTAssertFalse(try source("Features/Homes/HouseScreen.swift").contains("store.push(.contractDeal("))
    }
}
