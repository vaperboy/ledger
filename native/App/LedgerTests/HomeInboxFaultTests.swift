import XCTest
import SwiftUI
import GameCore
import Simulation
@testable import Ledger

@MainActor
final class HomeInboxFaultTests: XCTestCase {
    private func source(_ path: String) throws -> String {
        let app = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Ledger")
        return try String(contentsOf: app.appendingPathComponent(path), encoding: .utf8)
    }

    private func part(_ text: String, from: String, to: String) throws -> Substring {
        let start = try XCTUnwrap(text.range(of: from), from)
        let end = try XCTUnwrap(text.range(of: to, range: start.upperBound..<text.endIndex), to)
        return text[start.lowerBound..<end.lowerBound]
    }

    private func played() throws -> GameEngine {
        var e = try GameEngine.showcase(wealthy: false)
        let before = e
        let out = e.nextDay()
        _ = e.dayReportKept(from: before, fresh: out.newMessages)
        return e
    }

    func testTheHomeHeaderHoldsOnlyTheProfileTheLookAndTheBell() throws {
        let bar = try part(source("Features/Home/HomeCards.swift"), from: "struct HomeTopBar", to: "struct HomeShortcuts")
        XCTAssertFalse(bar.contains("FeedbackHeaderButton"))
        XCTAssertFalse(bar.contains("MBGoldPill"))
        XCTAssertFalse(bar.contains("MBLevelAvatar"))
        XCTAssertFalse(bar.contains("MBBadge"))
        XCTAssertFalse(bar.contains(".fixedSize()"))
        XCTAssertTrue(bar.contains("home-look"))
        XCTAssertTrue(bar.contains("home-bell"))
    }

    func testTheHeaderDateIsShort() throws {
        let e = try played()
        let words = HomeDateSight.words(e)
        XCTAssertFalse(words.contains(e.homeCountry.flag))
        XCTAssertEqual(words.split(separator: " ").count, 2)
        XCTAssertEqual(HomeDateSight.dayMonth("25 Oct 2026"), "25 Oct")
    }

    func testTheNeedsYouRowSitsAboveTheCompanies() throws {
        let section = try part(source("Features/Home/HomeView.swift"), from: "case .businesses:", to: "case .today:")
        let needs = try XCTUnwrap(section.range(of: "waiting(look)"))
        let companies = try XCTUnwrap(section.range(of: "businesses(look)"))
        XCTAssertLessThan(needs.lowerBound, companies.lowerBound)
    }

    func testACompanyTileSaysOnePlainLine() throws {
        let tile = try part(source("Features/Home/HomeCards.swift"), from: "struct HomeCompanyTile", to: "struct HomeCompaniesSection")
        XCTAssertFalse(tile.contains("MBSparkline"))
        XCTAssertFalse(tile.contains("summary.customers"))
        XCTAssertTrue(tile.contains("home-company-payback-"))
        for kind: SalesLimit.Kind in [.unknown, .demand, .capacity, .stopped, .held] {
            for name: String? in [nil, "Stock", "Members", "Sales"] {
                let line = HomeSummary.plainLine(kind, name: name)
                XCTAssertFalse(line.isEmpty)
                XCTAssertLessThanOrEqual(line.count, 32, line)
                XCTAssertFalse(line.localizedCaseInsensitiveContains("capacity"), line)
                XCTAssertFalse(line.localizedCaseInsensitiveContains("demand"), line)
            }
        }
    }

    func testTheNetWorthChangeIsOneShortSentence() {
        XCTAssertEqual(ChangeWords.line("100 kr", amount: 100, days: 23), "Up 100 kr in 23 days")
        XCTAssertEqual(ChangeWords.line("100 kr", amount: -100, days: 1), "Down 100 kr since yesterday")
    }

    func testNewsStaysOffHome() throws {
        let e = try played()
        XCTAssertFalse(HomeTodaySummary.make(e).lines.contains { $0.kind.rawValue == "news" })
        XCTAssertFalse(try source("Features/Home/HomeAlive.swift").contains("In the news"))
    }

    func testTheTradingLineNeverCallsALossMore() {
        XCTAssertEqual(HomeTodaySummary.tradingTitle(-601, amount: "601 kr"), "Yesterday you lost 601 kr")
        XCTAssertEqual(HomeTodaySummary.tradingTitle(601, amount: "601 kr"), "Yesterday you made 601 kr")
        XCTAssertEqual(HomeTodaySummary.tradingTitle(0, amount: "0 kr"), "Yesterday you broke even")
    }

    func testBankFiguresSayWhatTheyAre() throws {
        let e = try played()
        XCTAssertFalse(HomeTodaySummary.make(e).bankDate.isEmpty)
        let card = try source("Features/Home/HomeToday.swift")
        XCTAssertFalse(card.contains("\"Money in\""))
        XCTAssertTrue(card.contains("\"Paid in\""))
    }

    func testDeliveriesNameACompanyOnce() {
        XCTAssertEqual(HomeTodaySummary.deliveryText([(company: "Nilsen Group", goods: ["15 fabric", "4 cleaning products"])]),
                       "15 fabric and 4 cleaning products for Nilsen Group")
        XCTAssertEqual(HomeTodaySummary.deliveryText([(company: "A", goods: ["1 x", "2 y"]), (company: "B", goods: ["3 z", "4 w"])]),
                       "1 x and 2 y for A; 3 z for B and 1 more")
    }

    func testAReadyGoalCanBeClaimedOnHome() throws {
        let card = try part(source("Features/Home/HomeToday.swift"), from: "struct HomeGoalCard", to: "struct HomeSeasonCard")
        XCTAssertTrue(card.contains("store.claimMission"))
        XCTAssertTrue(card.contains("home-goal-claim"))
        let e = try played()
        guard var goal = HomeGoalSummary.make(e) else { return }
        goal.ready = true
        XCTAssertTrue(goal.heading.hasPrefix("Goal done: "))
        XCTAssertEqual(goal.detail, goal.reward)
    }

    func testTheSeasonRowNamesTheKindOfReward() {
        var season = HomeSeasonSummary(number: 1, tier: 21, tiers: 50, fraction: 0.4, daysLeft: 94, nextTier: 22,
                                       nextID: "x", nextTitle: "Silver leaf", nextKind: "Company card")
        XCTAssertEqual(season.detail, "Next reward: Silver leaf company card. 94 real days left")
        season.nextTitle = "5 gold"
        season.nextKind = ""
        XCTAssertEqual(season.detail, "Next reward: 5 gold. 94 real days left")
    }

    func testTheInboxOpensOnNeedsYouWithTheSelectedChipInView() throws {
        XCTAssertEqual(InboxView.opening, .needsYou)
        let header = try source("Features/Inbox/InboxHeader.swift")
        XCTAssertTrue(header.contains("proxy.scrollTo(selected)"))
        XCTAssertTrue(header.contains(".mbText(titleBelow ? .dashFigure : .screenTitle)"))
        let chip = try part(header, from: "struct InboxChip", to: "struct InboxChipFill")
        XCTAssertTrue(chip.contains(".mbText(.buttonS"))
    }
}
