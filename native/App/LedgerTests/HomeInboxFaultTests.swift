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

    func testTheWeatherLineOpensTheWeatherPage() throws {
        XCTAssertEqual(PhoneApp.requested(by: .newsWeather), .news)
        XCTAssertTrue(try source("Features/Home/HomeToday.swift").contains("openApp(.inbox, tab: .news, request: .newsWeather)"))
        XCTAssertTrue(try source("Features/News/NewsView.swift").contains("takeNewsWeatherRequest() { section = .weather }"))
    }

    func testAChoiceFromTheDayReportIsAskedWhereThePlayerIs() throws {
        var e = try played()
        let company = try XCTUnwrap(e.state.liveCompanies.first?.id)
        e.update { s, _, _ in
            s.addMessage(kind: "decision", from: "Maria", title: "Weekend shift?", body: "It adds a wage.", companyID: company, status: "open",
                         options: [.option("No", ""), .option("Yes", "")], expiresWeek: s.week + 2, route: .decision)
        }
        let id = try XCTUnwrap(e.state.messages.last { $0.title == "Weekend shift?" }?.id)
        let store = GameStore()
        store.engine = e
        let tab = store.tab
        store.followReport(.openMessage(id))
        XCTAssertEqual(store.decisionQueue.first, .message(id))
        XCTAssertEqual(store.tab, tab)
        XCTAssertNil(store.appRequest)
    }

    func testASeasonNotYetBegunNeverSaysStepZero() {
        XCTAssertEqual(HomeSeasonSummary.title(number: 1, tier: 0, tiers: 50), "Season 1, 50 steps")
        XCTAssertEqual(HomeSeasonSummary.title(number: 1, tier: 21, tiers: 50), "Season 1, step 21 of 50")
    }

    func testEveryHomeFeatureHasOneWayIn() throws {
        let cards = try source("Features/Home/HomeCards.swift")
        let today = try source("Features/Home/HomeToday.swift")
        let card = try source("Design/Look/HomeBankCard.swift")
        XCTAssertFalse(card.contains("Button("))
        XCTAssertFalse(cards.contains("home-all-apps"))
        XCTAssertEqual(cards.components(separatedBy: "openApp(.bank)").count, 2)
        XCTAssertEqual(cards.components(separatedBy: "request: .stats").count, 2)
        XCTAssertEqual(cards.components(separatedBy: "push(.customise)").count, 2)
        XCTAssertFalse(today.contains("openApp(.bank)"))
        XCTAssertFalse(today.contains("request: .stats"))
    }

    func testTheNetWorthLineSaysMoreOrLess() {
        XCTAssertEqual(ChangeWords.worth("48 100 kr", amount: 48_100, days: 30), "48 100 kr more than a month ago")
        XCTAssertEqual(ChangeWords.worth("5 kr", amount: -5, days: 1), "5 kr less than yesterday")
    }

    func testTheHomeHeaderHoldsTheProfileGoldLookAndBell() throws {
        let bar = try part(source("Features/Home/HomeCards.swift"), from: "struct HomeTopBar", to: "struct HomeShortcuts")
        XCTAssertFalse(bar.contains("FeedbackHeaderButton"))
        XCTAssertTrue(bar.contains("home-look"))
        XCTAssertTrue(bar.contains("home-gold"))
        XCTAssertTrue(bar.contains("home-bell"))
        let more = try part(source("Features/Home/HomeCards.swift"), from: "struct HomeShortcuts", to: "struct HomeProfitRow")
        for id in ["home-records", "home-feedback"] { XCTAssertTrue(more.contains(id), id) }
    }

    func testTheHeaderDateIsShort() throws {
        let e = try played()
        let words = HomeDateSight.words(e)
        XCTAssertFalse(words.contains(e.homeCountry.flag))
        XCTAssertEqual(words.split(separator: " ").count, 2)
        XCTAssertEqual(HomeDateSight.dayMonth("25 Oct 2026"), "25 Oct")
    }

    func testTheNeedsYouRowSitsAboveTheCompanies() throws {
        var summary = HomeSummary.make(try played(), cards: [], seasonReady: 0)
        summary.waitingDecisions = HomeWaitingSummary(count: 2, messageID: 1)
        summary.dayOffer = nil
        XCTAssertEqual(summary.bell, 2)
        summary.dayOffer = HomeDayOfferSummary(title: "t", detail: "d")
        XCTAssertEqual(summary.bell, 3)
        XCTAssertTrue(try source("Features/Home/HomeView.swift").contains("waiting: summary.bell"))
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
        XCTAssertEqual(HomeTodaySummary.tradingTitle(-601, amount: "601 kr"), "Today you lost 601 kr")
        XCTAssertEqual(HomeTodaySummary.tradingTitle(601, amount: "601 kr"), "Today you made 601 kr")
        XCTAssertEqual(HomeTodaySummary.tradingTitle(0, amount: "0 kr"), "Today you broke even")
    }

    func testBankFiguresSayWhatTheyAre() throws {
        let e = try played()
        XCTAssertFalse(HomeTodaySummary.make(e).bankDate.isEmpty)
        XCTAssertEqual(HomeTodaySummary.moneyWords(cashIn: "1 kr", cashOut: "9 kr", contracts: "6 kr", lost: true),
                       "Bank: 1 kr in, 9 kr out. 6 kr was contracts, not part of the loss.")
        XCTAssertEqual(HomeTodaySummary.moneyWords(cashIn: "1 kr", cashOut: "2 kr", contracts: nil, lost: false), "Bank: 1 kr in, 2 kr out.")
    }

    func testDeliveriesNameACompanyOnce() {
        XCTAssertEqual(HomeTodaySummary.deliveryText([(company: "Nilsen Group", goods: ["15 fabric", "4 cleaning products"])]),
                       "15 fabric and 4 cleaning products for Nilsen Group")
        XCTAssertEqual(HomeTodaySummary.deliveryText([(company: "A", goods: ["1 x", "2 y"]), (company: "B", goods: ["3 z", "4 w"])]),
                       "1 x and 2 y for A; 3 z for B and 1 more goods")
    }

    func testADeliveryInAWeighedGoodCarriesItsUnit() {
        XCTAssertEqual(HomeTodaySummary.goodWords(count: 10, unit: "kg", name: "Flour"), "10 kg flour")
        XCTAssertEqual(HomeTodaySummary.goodWords(count: 17, unit: "pcs", name: "Bread"), "17 bread")
        XCTAssertEqual(HomeTodaySummary.deliveryTitle(1), "1 delivery on the way")
        XCTAssertEqual(HomeTodaySummary.deliveryTitle(2), "2 deliveries on the way")
    }

    func testTheWeatherNumberCountsTheTouristsToo() throws {
        let words = try XCTUnwrap(HomeTodaySummary.weatherWords(company: "Cafe", weather: 1.08, tourists: 0.9))
        XCTAssertEqual(words.tone, -1)
        XCTAssertFalse(words.text.contains("visitors"))
        XCTAssertNil(HomeTodaySummary.weatherWords(company: "Cafe", weather: 1.0, tourists: 1.01))
    }

    func testTheNewsWeatherLineNeverCallsCustomersVisitors() {
        let text = WeatherSummary.effects((weather: 1.08, tourists: 0.9, workingTime: 1, kind: "rain"))
        XCTAssertFalse(text.contains("visitors"), text)
        XCTAssertTrue(text.contains("fewer tourists"), text)
    }

    func testTheStackedSegmentHighlightIsNotShorterThanItsText() {
        XCTAssertEqual(MBSegmentMetrics.thumbInset(range: true, stacked: true), 0)
        XCTAssertGreaterThan(MBSegmentMetrics.thumbInset(range: true, stacked: false), 0)
    }

    func testAPassStepSaysWhichTrackItIsOn() {
        XCTAssertTrue(StorePassShelf.stepWords(1, premium: true).contains("Premium"))
        XCTAssertTrue(StorePassShelf.stepWords(1, premium: false).contains("Free"))
    }

    func testGoldRewardsSayTheWordGold() throws {
        for file in ["Features/Home/HomeFirstSteps.swift", "Features/Goals/GoalsRows.swift"] {
            XCTAssertFalse(try source(file).contains("text: \"+\\(line.gold)\""), file)
            XCTAssertTrue(try source(file).contains(" gold\", size: 22"), file)
        }
    }

    func testTheRowsAndRingsKeepTheirPlace() throws {
        XCTAssertTrue(try source("Features/Home/HomeFirstSteps.swift").contains(".frame(width: MBRowMetrics.slot, height: MBRowMetrics.slot)"))
        XCTAssertTrue(try source("Features/Goals/MissionsPage.swift").contains("centre: \"\\(info.level)\""))
        XCTAssertTrue(try source("Design/Components/MBRow.swift").contains("leadingSize.width"))
        XCTAssertTrue(try source("Design/Look/HomeBankCard.swift").contains("type.isAccessibilitySize"))
    }

    func testHomeSaysWhatToOrderAndWhen() {
        XCTAssertEqual(HomeTodaySummary.orderTitle([(name: "Milk", orderByDays: 0)]), "Order milk today")
        XCTAssertEqual(HomeTodaySummary.orderTitle([(name: "Milk", orderByDays: 0), (name: "Cups", orderByDays: 2)]), "2 things to order today")
        XCTAssertNil(HomeTodaySummary.orderTitle([(name: String, orderByDays: Int)]()))
        XCTAssertEqual(HomeTodaySummary.dayWords(1), "tomorrow")
    }

    func testTheWorstLoserIsNeverPushedOffHomeByWinners() {
        let week: [Double] = [900, 800, -5, 700, 600, -300, 500, 400, 100, 200, 300, 50, 60, 70, 80, 90, 1000, 1100, 1200, -1]
        let shown = Array(week.sorted { HomeSummary.comesFirst($0, $1) }.prefix(HomeSummary.maxCompanies))
        XCTAssertEqual(shown, [-300, -5, -1, 1200])
    }

    func testCompanyRowsOfTheDayReportAddUpInHomeMoney() throws {
        var e = try GameEngine.showcase(wealthy: false)
        let before = e
        let out = e.nextDay()
        let r = e.dayReport(from: before, fresh: out.newMessages)
        let rows: Double = r.companies.reduce(0) { $0 + DayReportWords.homeProfit($1, report: r) }
        XCTAssertEqual(rows, r.profit, accuracy: 0.51)
    }

    func testTheDayReportShowsTheWorstThreeAndTheBestOfManyCompanies() {
        let all: [Double] = (0..<20).map { Double($0) }
        XCTAssertEqual(DayReportWords.shownCompanies(all, profit: { $0 }), [0, 1, 2, 19])
        XCTAssertEqual(DayReportWords.shownCompanies(Array(all.prefix(4)), profit: { $0 }).count, 4)
    }

    func testAQuestionShowsItsPriceAndHowLongItWaits() {
        let currency = MBSample.currency
        XCTAssertEqual(DecisionPopupCard.priceWords(cost: 100, income: 0, currency: currency), currency.amount(100))
        XCTAssertEqual(DecisionPopupCard.priceWords(cost: nil, income: 0, currency: currency), "")
        XCTAssertEqual(DecisionPopupCard.waitWords(weeksLeft: 3), "It waits for 3 weeks")
        XCTAssertEqual(DecisionPopupCard.waitWords(weeksLeft: nil), "It waits in your Inbox")
    }

    func testTheQuarterHeadlineAndTargetButtonSayWhatHappened() {
        XCTAssertEqual(GroupReviewSheet.headline(sales: 10, salesBefore: 9, profit: 3, profitBefore: 2), "A good quarter: you sold more and kept more.")
        XCTAssertEqual(GroupReviewSheet.headline(sales: 10, salesBefore: nil, profit: -1, profitBefore: nil), "A hard quarter: you lost money.")
        XCTAssertEqual(GroupReviewSheet.setWords(1), "Set 1 target")
        XCTAssertEqual(GroupReviewSheet.setWords(2), "Set 2 targets")
    }

    func testTheDebtBlockSaysHowLongAndWhatHappensThen() {
        let grace = HomeDebtSummary(title: "t", pill: "3 weeks left", warning: "w", isSellingDown: false, weeksUsed: 1, until: "29 Mar")
        XCTAssertEqual(grace.timeTitle, "3 weeks left to pay")
        XCTAssertEqual(grace.because, "You spent more than you had.")
        let selling = HomeDebtSummary(title: "t", pill: "Selling down", warning: "w", isSellingDown: true, weeksUsed: 4)
        XCTAssertEqual(selling.timeTitle, "The 4 weeks are over")
    }

    func testNothingScrolledCanBeReadThroughTheHomeTopBar() throws {
        XCTAssertEqual(HomeScreen.headerShown, 1)
        let view = try part(source("Features/Home/HomeView.swift"), from: "MBScroll(lazy: false)", to: ".mbClearsTabBar")
        XCTAssertTrue(view.contains(".mask { Rectangle().ignoresSafeArea(edges: [.bottom, .horizontal]) }"), "the list is cut off at the bar")
    }

    func testTheBestFigureNeverReadsAsAnOldFigureAgo() {
        for range in HomeProfitRange.allCases {
            let unit = HomeResultsSummary.unit(range, daily: true)
            for points: [Double] in [[1, 9, 2], [1, 2, 9]] {
                let text = HomeResultsSummary.bestTitle(unit: unit, points: points) + " " + HomeResultsSummary.startWords(range, points: points.count)
                XCTAssertFalse(text.contains("ago, best"), text)
            }
            XCTAssertEqual(HomeResultsSummary.bestTitle(unit: unit, points: [1, 2, 9]), "Your best \(unit) yet")
        }
    }

    func testADayReportRowNamesTheReasonFirst() {
        XCTAssertEqual(DayReportWords.wholeDayDetail(lines: 9, week: true), "All 9 money lines and the last 7 days")
        XCTAssertEqual(DayReportWords.wholeDayDetail(lines: 1, week: false), "1 money line")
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
        XCTAssertTrue(header.contains("InboxOverviewLine(headline: headline"))
        let chip = try part(header, from: "struct InboxChip", to: "struct InboxChipFill")
        XCTAssertTrue(chip.contains(".mbText(.buttonS"))
    }
}
