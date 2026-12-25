import XCTest
import GameCore
import Businesses
import Finance
import Simulation
@testable import Ledger

@MainActor
final class PhoneOneWayInTests: XCTestCase {
    private var root: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Ledger")
    }

    private func source(_ path: String) throws -> String {
        try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
    }

    private func filesHolding(_ text: String) throws -> [String] {
        let files = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)?.compactMap { $0 as? URL } ?? []
        return try files.filter { $0.pathExtension == "swift" }
            .filter { try String(contentsOf: $0, encoding: .utf8).contains(text) }
            .map(\.lastPathComponent)
            .sorted()
    }

    private func question(id: Int) -> Message {
        var m = Message(raw: [:])
        m.id = id
        m.from = "Maria Lopez, shop manager"
        m.title = "Repair the freezer?"
        m.body = "It broke down."
        m.status = "open"
        m.kind = "decision"
        m.raw["opts"] = .array(["Yes", "No"].map { (l: String) -> JSONValue in .object(["l": .string(l)]) })
        return m
    }

    func testRankingsHasOneTabAndNoReviews() throws {
        XCTAssertEqual(PhoneTab.allCases.filter { $0.app == .rankings }, [.board])
        XCTAssertFalse(try source("Features/Rankings/RankHeader.swift").contains("Reviews"))
        XCTAssertFalse(try source("Features/Rankings/RankingsBoards.swift").contains("Reviews"))
        XCTAssertEqual(PhoneLink(key: "competition")?.app, .rankings)
    }

    func testTheRankingsOpenBelowTheirLevelForTheFriendRace() throws {
        let e = try GameEngine.showcase(wealthy: false)
        XCTAssertEqual(PhoneApp.rankings.visibility(e), .open)
        XCTAssertNil(PhoneTab.board.feature)
    }

    func testTheFriendRaceIsDrawnOnlyInTheRankings() throws {
        XCTAssertEqual(try filesHolding("FriendRaceBoard("), ["RankingsApp.swift", "RankingsBoards.swift"])
        let friends = try source("Features/Friends/FriendPlayViews.swift") + source("Features/Friends/FriendsScreen.swift")
        XCTAssertFalse(friends.contains("claimRace"))
        XCTAssertFalse(friends.contains("GiftFlight"))
        XCTAssertFalse(friends.contains("giftChoices"))
    }

    func testLastWeeksRacePrizeIsKeptWhenTheRaceCannotBeLoaded() throws {
        XCTAssertNil(FriendPlayModel.lastWeek(nil, average: 0.5))
        let won = try XCTUnwrap(FriendPlayModel.lastWeek([RaceEntry(id: "a", name: "Ada", growth: 0.1)], average: 0.5))
        XCTAssertEqual(won.place, 1)
        XCTAssertEqual(won.reward, FriendRace.rewardGold[0])
        XCTAssertEqual(try XCTUnwrap(FriendPlayModel.lastWeek([], average: 0.5)).reward, 0)
        let board = try source("Features/Rankings/FriendRaceBoard.swift")
        XCTAssertFalse(board.contains("friends())?.friends ?? []"))
    }

    func testChoosingToBorrowOnTheCashWarningOpensTheLoans() throws {
        var m = Message(raw: [:])
        m.actionID = "emg37"
        m.set("data", .object(["kind": .string(CashWatch.kind), "codes": .array([.string("borrow"), .string("wait")])]))
        XCTAssertTrue(DecisionPopupCard.opensLoans(m, option: 0))
        XCTAssertFalse(DecisionPopupCard.opensLoans(m, option: 1))
        XCTAssertFalse(DecisionPopupCard.opensLoans(question(id: 7), option: 0))
        XCTAssertTrue(try source("Features/Decisions/DecisionPopup.swift").contains("store.openBank(tab: .loans)"))
    }

    func testAReviewStillSaysTheAgeOfTheCustomer() throws {
        XCTAssertTrue(try source("Features/Company/CompanyCustomers.swift").contains("line.age"))
    }

    func testOtherPlayersPagesDoNotInvite() throws {
        XCTAssertEqual(try filesHolding("FriendInviteSheet(").contains("PlayerProfileView.swift"), false)
    }

    func testSettingsDoesNotOpenTheProfile() throws {
        XCTAssertFalse(try source("Features/Settings/SettingsPages.swift").contains("openProfile"))
        XCTAssertFalse(try source("Features/Settings/SettingsView.swift").contains("openProfile"))
    }

    func testThePlanIsManagedInTheStoreOnceItIsOpen() throws {
        XCTAssertFalse(SettingsPlanRule.keepsActions(storeOpen: true))
        XCTAssertTrue(SettingsPlanRule.keepsActions(storeOpen: false))
        XCTAssertFalse(try source("Features/Settings/SettingsPlanCard.swift").contains("See plans"))
    }

    func testTheNewsDoesNotOpenACountry() throws {
        XCTAssertEqual(try filesHolding("countryPageEntry"), [])
        XCTAssertFalse(try source("Features/News/NewsView.swift").contains("CountryPage("))
    }

    func testACountryPageDoesNotStartACompany() throws {
        let page = try source("Features/World/WorldCountries.swift")
        XCTAssertFalse(page.contains("Open a company here"))
        XCTAssertFalse(page.contains("AbroadOptionsView("))
    }

    func testThePhoneMoneyRowsAreNotDoorsToInvest() throws {
        let home = try source("Features/Phone/PhoneHome.swift")
        XCTAssertFalse(home.contains("open(.market)"))
        XCTAssertFalse(home.contains("PhoneLink(app: .market)"))
    }

    func testAQuestionIsAnsweredOnOnePage() throws {
        XCTAssertEqual(try filesHolding("home-decision-option-"), ["DecisionPopup.swift"])
        XCTAssertEqual(try filesHolding("DecisionAnswering.applyOnCard("), ["DecisionPopup.swift"])
        let e = try GameEngine.showcase(wealthy: false)
        let m = question(id: 9_901)
        XCTAssertTrue(m.hasAnswerPage)
        XCTAssertEqual(DecisionCardSummary.make(m, in: e).options.count, 2)
        var answered = m
        answered.status = "done"
        XCTAssertFalse(answered.hasAnswerPage)
        var bill = m
        bill.actionID = PersonalFinance.dueAction
        XCTAssertFalse(bill.hasAnswerPage)
    }

    func testOpeningAQuestionPutsItFirstOnTheAnswerPage() throws {
        let store = GameStore()
        var e = try GameEngine.showcase(wealthy: false)
        let messages: [Message] = [question(id: 9_901), question(id: 9_902)]
        e.update { s, _, _ in s.messages = messages }
        store.engine = e
        store.decisionQueue = [.message(9_901), .message(9_902)]
        store.openMessage(9_902)
        XCTAssertEqual(store.decisionQueue, [.message(9_902), .message(9_901)])
        XCTAssertEqual(store.decisionTotal, 2)
    }

    func testNoRouteLeadsToASecondMarketOrDealChat() throws {
        let routes = try source("Design/Navigation/NavigationRoutes.swift")
        XCTAssertFalse(routes.contains("case market"))
        XCTAssertFalse(routes.contains("case dealChat"))
    }

    func testReviewsAreNewOnlyAfterTheyWereSeenOnce() {
        XCTAssertNotEqual(ReviewMarks.key(1), ReviewMarks.key(2))
        XCTAssertFalse(ReviewMarks.hasNew([], week: 5, seen: 4))
        XCTAssertFalse(ReviewMarks.reviewed(family: "fin"))
        XCTAssertTrue(ReviewMarks.reviewed(family: "food"))
    }

    func testARentedPlaceSaysWhenItRenewsOrEnds() {
        XCTAssertEqual(StayWords.leaseLabel(ends: false), "Lease renews")
        XCTAssertEqual(StayWords.leaseLabel(ends: true), "Lease ends")
        XCTAssertEqual(StayWords.shortDay(0), "5 Oct")
        XCTAssertEqual(StayWords.monthYear(0), "Oct 2026")
    }

    func testAReportSaysItsAge() {
        XCTAssertEqual(AdminReportWords.age(720), "12 min")
        XCTAssertEqual(AdminReportWords.age(3_600), "1 h")
        XCTAssertEqual(AdminReportWords.age(100_000), "Yesterday")
        XCTAssertEqual(AdminReportWords.age(200_000), "2 days")
    }

    func testAMachineReceiptShowsWhatIsPaidNow() {
        let quote = MachineQuote(price: 1_000, downPayment: 300, loanAmount: 700, financeMonthly: 25, leaseMonthly: 40, termMonths: 36, buyout: 100,
                                 financeRefusal: nil, leaseRefusal: nil)
        func receipt(_ payment: MachinePayment) -> MachineReceipt {
            MachineReceipt.make(title: "Oven", price: 1_000, shipping: 50, count: 1, quote: quote, payment: payment, money: { "\(Int($0))" })
        }
        let expected: [(MachinePayment, Double)] = [(.cash, 1_050), (.finance, 350), (.lease, 90)]
        for (payment, now) in expected {
            XCTAssertEqual(receipt(payment).now, now, accuracy: 0.01)
            XCTAssertEqual(receipt(payment).lines.reduce(0) { $0 + $1.amount }, now, accuracy: 0.01)
        }
        XCTAssertEqual(MachineReceipt.ways(quote, count: 2), [.cash])
        XCTAssertEqual(MachineReceipt.ways(quote, count: 1).count, 3)
    }
}
