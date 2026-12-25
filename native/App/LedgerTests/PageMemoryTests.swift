import XCTest
@testable import Ledger

@MainActor
final class PageMemoryTests: XCTestCase {
    private func makeStore() async -> GameStore {
        let s = GameStore()
        _ = await s.newGame(name: "Memory", countryCode: "UK")
        s.tutorialFinish(quiet: true)
        return s
    }

    private func playDay(_ s: GameStore) async {
        s.nextDay()
        let deadline = Date().addingTimeInterval(10)
        while s.isDayTurning && Date() < deadline { try? await Task.sleep(nanoseconds: 50_000_000) }
        XCTAssertFalse(s.isDayTurning)
    }

    func testPagesAndSectionsStayWhileTheDayIsTheSame() {
        let s = GameStore()
        s.tab = .company
        s.setPath([.company(1)], for: .company)
        s.dayMemory["bank"] = BankTab.loans.rawValue
        s.selectTab(.group)
        s.setPath([.entity("co1", .overview)], for: .group)
        s.selectTab(.company)
        XCTAssertEqual(s.path(for: .company), [.company(1)])
        s.selectTab(.group)
        XCTAssertEqual(s.path(for: .group), [.entity("co1", .overview)])
        XCTAssertEqual(s.dayMemory["bank"], BankTab.loans.rawValue)
    }

    func testAPhoneSectionComesBackUnlessAnotherIsAskedFor() {
        let first = PhoneTabSelection(app: .inbox, tab: nil, memory: [:])
        first.tab = .news
        let memory: [String: String] = first.memory(.inbox)
        XCTAssertEqual(PhoneTabSelection(app: .inbox, tab: nil, memory: memory).tab, .news)
        XCTAssertEqual(PhoneTabSelection(app: .inbox, tab: .inbox, memory: memory).tab, .inbox)
    }

    func testAnAppLeftForTheGridOpensOnTheSamePage() {
        let s = GameStore()
        s.tab = .phone
        s.setPath([.app(.bank), .loanTalk(nil)], for: .phone)
        s.goPhoneHome()
        XCTAssertTrue(s.phonePath.isEmpty)
        s.openApp(.bank)
        XCTAssertEqual(s.phonePath, [.app(.bank), .loanTalk(nil)])
    }

    func testForgettingPagesAlsoForgetsTheAppPage() {
        let s = GameStore()
        s.tab = .phone
        s.setPath([.app(.bank), .loanTalk(nil)], for: .phone)
        s.goPhoneHome()
        s.forgetPageHistory()
        s.openApp(.bank)
        XCTAssertEqual(s.phonePath, [.app(.bank)])
    }

    func testNextDayForgetsEveryPageAndSection() async {
        let s = await makeStore()
        s.setPath([.app(.market)], for: .company)
        s.setPath([.entity("co1", .overview)], for: .group)
        s.setPath([.app(.bank)], for: .phone)
        s.dayMemory["bank"] = BankTab.loans.rawValue
        let tops: Int = s.topTap(.company)
        await playDay(s)
        for t in AppTab.allCases { XCTAssertTrue(s.path(for: t).isEmpty, t.rawValue) }
        XCTAssertTrue(s.dayMemory.isEmpty)
        XCTAssertEqual(s.tab, .company)
        XCTAssertEqual(s.topTap(.company), tops + 1)
    }

    func testForgettingPagesLeavesTheDayReportAndTheDecisionQueue() async {
        let s = await makeStore()
        await playDay(s)
        XCTAssertNotNil(s.dayReport)
        s.decisionQueue = [.message(7)]
        s.forgetPageHistory()
        XCTAssertNotNil(s.dayReport)
        XCTAssertEqual(s.decisionQueue, [.message(7)])
    }
}
