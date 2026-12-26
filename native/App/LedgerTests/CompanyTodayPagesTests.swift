import XCTest
import GameCore
import Simulation
import Businesses
import Countries
@testable import Ledger

@MainActor
final class CompanyTodayPagesTests: XCTestCase {
    private func showcase() throws -> GameEngine {
        try GameEngine.showcase(wealthy: true, extraTrades: ["kiosk", "bakery", "cleaning", "hotel", "farm"])
    }

    private func today(_ e: GameEngine, _ id: Int) -> CompanyTodaySummary {
        CompanyTodaySummary.make(e, companyID: id, page: CompanyDashboardSummary.make(e, companyID: id))
    }

    func testTodayHomeResultsAndSalesShowTheSameWeekMoney() throws {
        let e = try showcase()
        for co in e.state.liveCompanies where co.status == .open {
            let week = try XCTUnwrap(today(e, co.id).week, co.type)
            let results = try XCTUnwrap(e.businessResults(companyID: co.id), co.type).lastSevenDays
            XCTAssertEqual(week.cameIn, results.sales, accuracy: 0.001, co.type)
            XCTAssertEqual(week.left, results.estimatedProfit, accuracy: 0.001, co.type)
            XCTAssertEqual(SalesSummary.make(e, companyID: co.id).week, week.cameIn, accuracy: 0.001, co.type)
            XCTAssertEqual(CompanyIdentity.mine(e, co).weekProfit ?? 0, week.left, accuracy: 0.001, co.type)
        }
    }

    func testOneMainButtonPrefersAnOfferThenALossThenSupplies() {
        let loss = CompanyDashboardSummary.Issue(id: "a", icon: .warning, tone: .loss, title: "A", sub: "", action: "Go", target: .results)
        let ask = CompanyDashboardSummary.Issue(id: "b", icon: .inbox, tone: .caution, title: "B", sub: "", action: "Decide", target: .results)
        let short = SupplyShortage(names: ["Milk"], days: 1)
        let offer = CompanyDashboardSummary.Offer(title: "O", detail: "", accept: "Take")
        XCTAssertEqual(CompanyTodaySummary.main(offer: offer, issues: [ask, loss], shortage: short, growth: nil), .offer(offer))
        XCTAssertEqual(CompanyTodaySummary.main(offer: nil, issues: [ask, loss], shortage: short, growth: nil), .issue(loss))
        XCTAssertEqual(CompanyTodaySummary.main(offer: nil, issues: [ask], shortage: short, growth: nil), .supplies(short))
        XCTAssertEqual(CompanyTodaySummary.main(offer: nil, issues: [ask], shortage: nil, growth: nil), .issue(ask))
        XCTAssertEqual(CompanyTodaySummary.main(offer: nil, issues: [], shortage: nil, growth: nil), .none)
    }

    func testTheIssueOnTheCardIsNotListedAgainBelowIt() {
        let loss = CompanyDashboardSummary.Issue(id: "a", icon: .warning, tone: .loss, title: "a", sub: "", action: "Go", target: .results)
        let ask = CompanyDashboardSummary.Issue(id: "b", icon: .inbox, tone: .caution, title: "b", sub: "", action: "Go", target: .results)
        XCTAssertEqual(CompanyTodaySummary.rest([loss, ask], after: .issue(loss)), [ask])
        XCTAssertEqual(CompanyTodaySummary.rest([loss, ask], after: .none), [loss, ask])
    }

    func testEveryKindOfBusinessGetsAPricesRowThatFitsIt() throws {
        let e = try showcase()
        for co in e.state.liveCompanies where co.status == .open && !FarmFactory.handles(co.type) {
            guard CompanyDetailView.availableSections(co, e).contains(.operations) else { continue }
            XCTAssertEqual(today(e, co.id).offers?.title, e.offerWords(companyID: co.id).title, co.type)
        }
    }

    func testACompanyPageKeepsTheTabItWasOpenedFrom() throws {
        for tab in [AppTab.company, .group] {
            let store = GameStore()
            store.engine = try GameEngine.showcase(wealthy: true)
            store.selectTab(tab)
            let id: Int = try XCTUnwrap(store.engine?.state.companies.first?.id)
            guard store.tab == tab else { continue }
            store.push(.company(id))
            XCTAssertEqual(store.tab, tab)
            XCTAssertEqual(store.path(for: tab).last, .company(id))
        }
    }

    func testBackFromCustomersOpenedInManageReturnsToManage() {
        var steps = CompanyBackSteps()
        steps.move(from: CompanyStop(tab: .manage), to: .sales)
        XCTAssertEqual(CompanyDetailView.stepTarget(steps, current: .sales, hasManage: true)?.tab, .manage)
        XCTAssertEqual(CompanyDetailView.stepTarget(CompanyBackSteps(), current: .sales, hasManage: true)?.tab, .manage)
    }

    func testMoreShowsAtMostTwoCompanyCards() {
        XCTAssertEqual(CompanySettingsScreen.cards(current: 1, others: []), [1])
        XCTAssertEqual(CompanySettingsScreen.cards(current: 1, others: Array(2...20)), [1, 2])
    }

    func testAQuestionIsNotSignedByTheCompanyItself() throws {
        let e = try showcase()
        let co = try XCTUnwrap(e.state.liveCompanies.first)
        var m = Message(raw: ["id": .number(1), "from": .string(co.name)])
        XCTAssertEqual(CompanyDashboardSummary.askLine(e, co, m), "Waiting for your answer")
        m.raw["from"] = .string("Your landlord")
        XCTAssertEqual(CompanyDashboardSummary.askLine(e, co, m), "From Your landlord")
        m.actionID = DayMoves.action
        m.raw["opts"] = .array([.object(["l": .string("Print flyers")]), .object(["l": .string("Stay open late")])])
        XCTAssertEqual(CompanyDashboardSummary.askLine(e, co, m), "Print flyers or Stay open late?")
    }

    func testACompanyWithNoTradingDayDoesNotTalkAboutTheFirstWeek() throws {
        let e = try showcase()
        for co in e.state.liveCompanies where co.status == .open {
            XCTAssertNotEqual(CompanyDashboardSummary.make(e, companyID: co.id).reason, "Shows after the first trading week", co.type)
        }
    }

    func testProfitBarsAreNamedByWeekday() throws {
        let e = try showcase()
        let days: Set<String> = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
        for co in e.state.liveCompanies {
            guard let chart = CompanyDashboardSummary.make(e, companyID: co.id).chart, chart.kind == .profit else { continue }
            XCTAssertTrue(chart.labels.allSatisfy { days.contains($0) }, co.type)
            XCTAssertTrue(CompanyDashboardSummary.chartWords(chart, currency: e.currency(for: co)).total.contains("in "), co.type)
        }
    }

    func testTheTeamCountMatchesTheWorriedFaces() throws {
        let e = try showcase()
        for co in e.state.liveCompanies {
            guard let wall = TeamWallSummary.make(e, companyID: co.id) else { continue }
            let worried: Int = (wall.toCheck + wall.everyone).filter { $0.worried }.count
            let issue = CompanyDashboardSummary.make(e, companyID: co.id).issues.first { $0.id == "people" }
            XCTAssertEqual(issue?.title.hasPrefix("\(worried) ") ?? (worried == 0), true, co.type)
        }
    }
}
