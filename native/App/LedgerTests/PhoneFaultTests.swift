import XCTest
import SwiftUI
import GameCore
import Events
import Simulation
import Countries
import Businesses
@testable import Ledger

@MainActor
final class PhoneFaultTests: XCTestCase {
    private func order(id: Int = 930) -> Message {
        var m = Message(raw: [:])
        m.id = id
        m.from = "Ottoline Varga"
        m.title = "Ottoline Varga wants a special order"
        m.body = "A big order."
        m.status = "open"
        m.kind = "ask"
        m.actionID = DailyOrders.action
        m.raw["opts"] = .array(["Accept", "Not now"].map { (l: String) -> JSONValue in .object(["l": .string(l)]) })
        return m
    }

    func testAMadeUpCustomerHasTheSameFaceEveryTimeAndCountsAsAPerson() throws {
        let e = try GameEngine.showcase(wealthy: false)
        let m = order()
        let first = m.inboxFace(e)
        XCTAssertNotNil(first)
        XCTAssertEqual(first, m.inboxFace(e))
        XCTAssertEqual(InboxRowSummary.category(m), .person)
        let card = DecisionCardSummary.make(m, in: e)
        XCTAssertTrue(card.hasSenderArt)
        XCTAssertNil(card.trailingMark)
    }

    func testTheWholeEffectOfAnAnswerIsGivenItsHeight() {
        func height(_ words: Int) -> CGFloat {
            let effect = String(repeating: "costs a lot of money ", count: words)
            let options = [DecisionOptionSummary(id: 0, title: "Yes", effect: effect, holds: false, refusal: nil),
                           DecisionOptionSummary(id: 1, title: "No", effect: "Free", holds: false, refusal: nil)]
            let boxes = InboxAnswerBoxes(options: options, stacked: false, onAnswer: { _ in })
            return UIHostingController(rootView: boxes).sizeThatFits(in: CGSize(width: 340, height: 4000)).height
        }
        XCTAssertGreaterThan(height(24), height(8) + 40)
    }

    func testTheHomeSentenceCountsWhatWaits() {
        XCTAssertEqual(PhoneHomeWords.headline(waiting: 0), "All quiet today")
        XCTAssertEqual(PhoneHomeWords.headline(waiting: 3), "3 questions need you")
        XCTAssertEqual(PhoneHomeWords.line(waiting: 3, dueToday: 1), "One is due today. The other two are in the Inbox.")
    }

    func testEveryPhoneAppHasItsWhiteAndBrassPicture() {
        for app in PhoneLayout.standard {
            XCTAssertTrue(ArtIndex.has(MBAppIcon.picture(app)), app.rawValue)
        }
    }
}

@MainActor
final class PhoneRankWordsTests: XCTestCase {
    func testTheWaitIsSaidInPlainNumbers() {
        XCTAssertEqual(RankCount.until(weeksLeft: 9), "game weeks until you are counted")
        XCTAssertEqual(RankCount.played(weeksLeft: 9, daysLeft: 0), "17 of 26 game weeks played, 7 real days done")
        XCTAssertEqual(RankChoice.title(RankPick.netWorth), "Richest")
    }
}

@MainActor
final class PhoneStayWordsTests: XCTestCase {
    func testTheNoteForAPlaceNobodyCanUseIsTwoShortSentences() {
        let note: String = StayWords.needsCompany(type: "Shop / retail unit", city: "Oslo")
        XCTAssertEqual(note, "This is a shop in Oslo. None of your companies can use it.")
        XCTAssertFalse(note.contains("/"))
        for sentence in note.components(separatedBy: ". ") { XCTAssertLessThanOrEqual(sentence.count, 60) }
    }

    func testTwoNeighbouringPlacesDoNotShowTheSamePicture() throws {
        let currency = try GameEngine.newGame(countryCode: "NO", playerName: "Tester", seed: 7, story: .fresh, tradeID: "cafe").homeCurrency
        func card(_ id: String, _ picture: String) -> StayCard {
            StayCard(id: id, title: id, line: "", amount: 1, isSale: false, currency: currency, photo: .catalogue(picture), fits: nil)
        }
        let shown: [StayCard] = StayWords.apart([card("a", "one"), card("b", "one"), card("c", "two")])
        XCTAssertEqual(shown.map(\.id), ["a", "c", "b"])
        XCTAssertEqual(PlaceMarket.priceWord(perMetre: 100, among: [90, 100, 110]), "normal price")
        XCTAssertNil(PlaceMarket.priceWord(perMetre: 100, among: [100]))
    }
}

@MainActor
final class PhonePageWordsTests: XCTestCase {
    func testAnOfferCountsRealDays() {
        XCTAssertEqual(PrivateOfferWords.daysLeft(2), "2 real days left")
        XCTAssertEqual(PrivateOfferWords.headline(waiting: 2, count: 3), "2 offers wait for you")
        XCTAssertEqual(InboxWords.group("Pay requests", count: 2), "2 people ask for more pay")
        XCTAssertEqual(MessageDetail.dueWords(0), "Due today")
    }
}

@MainActor
final class PhoneReaderFaultTests: XCTestCase {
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

    func testOnlyTheFirstQuestionIsAFullCard() throws {
        var e = try GameEngine.showcase(wealthy: false)
        let messages: [Message] = [question(id: 901), question(id: 902)]
        e.update { s, _, _ in s.messages = messages }
        let s = InboxSummary.make(e, filter: .all, query: "", companyFilter: nil, limit: 40, pinned: [])
        let shown: [Int] = s.askingSections.flatMap { $0.rows }.map(\.id)
        XCTAssertEqual(shown.count, 2)
        XCTAssertEqual(s.featuredCardID, shown.first)
    }

    func testAFilterChosenFromNeedsYouListsWhatItCounts() throws {
        var e = try GameEngine.showcase(wealthy: false)
        var done = question(id: 903)
        done.status = "done"
        done.isRead = false
        let messages: [Message] = [question(id: 901), done]
        e.update { s, _, _ in s.messages = messages }
        let tab = InboxView.tabForFiltering(.needsYou)
        let listed = InboxSummary.make(e, filter: tab, query: "", companyFilter: nil, limit: 40, pinned: [], kind: .updates)
        XCTAssertEqual(listed.sections.flatMap { $0.rows }.count, InboxSummary.count(e, filter: tab, companyFilter: nil, kind: .updates))
        XCTAssertEqual(tab, .all)
        let needs = InboxSummary.make(e, filter: .needsYou, query: "", companyFilter: nil, limit: 40, pinned: [])
        XCTAssertEqual(needs.unread, 1)
    }

    func testOfferWordsNameTheOthersAndTheRow() {
        XCTAssertEqual(PrivateOfferWords.others(["Amara", "Jun"]), "2 more wait for Amara and Jun.")
        XCTAssertEqual(PrivateOfferWords.others(["Amara"]), "1 more waits for Amara.")
        XCTAssertEqual(PrivateOfferWords.rowTitle(count: 2, first: "Amara"), "Private offers, 2")
        XCTAssertEqual(PrivateOfferWords.rowTitle(count: 1, first: "Amara"), "Amara")
    }

    func testTheRankingListsSayWhenTheyCount() {
        XCTAssertTrue(RankChoice.line(.weekProfit).contains("26 game weeks and 7 real days"))
        XCTAssertTrue(RankChoice.line(.netWorth).contains("Counts from day one"))
        XCTAssertEqual(RankChoice.title(RankView.nearby, city: "Oslo", country: "Norway"), "Oslo")
        XCTAssertEqual(RankChoice.title(RankView.country, city: "Oslo", country: "Norway"), "Norway")
    }

    func testHomesAndACompanyAreCountedInTheStayHeadline() {
        XCTAssertEqual(StayWords.rentHeadline(2), "2 places to rent")
        XCTAssertEqual(StayWords.rentHeadline(9, company: "Nilsen Kaffe"), "9 places for Nilsen Kaffe")
    }
}

@MainActor
final class PhoneNewsTests: XCTestCase {
    func testAFrontPageOlderThanLastWeekIsNotTheTopStory() {
        XCTAssertTrue(NewsFrontSummary.fresh(week: 9, now: 10))
        XCTAssertFalse(NewsFrontSummary.fresh(week: 5, now: 10))
    }

    func testAStoryAboutNoCompanyStillHasAPicture() throws {
        let engine = try GameEngine.newGame(countryCode: "NO", playerName: "Tester", seed: 7, story: .fresh, tradeID: "cafe")
        XCTAssertEqual(NewsFrontSummary.picture(0, engine), MBArtKey.file("moment.board"))
    }
}
