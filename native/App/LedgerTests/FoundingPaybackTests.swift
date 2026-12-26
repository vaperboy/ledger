import XCTest
import GameCore
@testable import Simulation
import Businesses
@testable import Ledger

@MainActor
final class FoundingPaybackTests: XCTestCase {
    private func draft() -> NewCompanyDraft { NewCompanyDraft(tradeID: "", cityID: "city", name: "", pick: nil) }

    func testTheRebuildKeyFollowsWhatTheEstimatorShows() {
        XCTAssertEqual(FoundingRefresh.key(draft: draft(), cash: 90_000, shown: "a"), FoundingRefresh.key(draft: draft(), cash: 90_000, shown: "a"))
        XCTAssertNotEqual(FoundingRefresh.key(draft: draft(), cash: 90_000, shown: "a"), FoundingRefresh.key(draft: draft(), cash: 90_000, shown: "b"))
    }

    func testEveryChoosableTradeCardShowsAPaybackOnceItsEstimateIsDone() async throws {
        let e = try GameEngine.newGame(countryCode: "UK", playerName: "Tester", seed: 7, story: .fresh, tutorial: true)
        let estimator = StartEstimator()
        let city: String = e.state.player.cityID
        let funded: [String] = e.startableRows(cityID: city).filter { $0.isFunded }.map { $0.tradeID }
        XCTAssertFalse(funded.isEmpty)
        for id in funded { _ = await estimator.estimate(e, tradeID: id, cityID: city) }
        let summary = FoundCompanySummary.make(e, draft: NewCompanyDraft(tradeID: "", cityID: city, name: "", pick: nil), estimates: estimator.done)
        for t in summary.trades where t.choosable {
            XCTAssertNotNil(t.payback, "\(t.id) still reads Working out payback")
        }
    }

    func testChoosingBuyDoesNotCloseThePlaceStepWhenNothingRefusesIt() throws {
        let e = try GameEngine.newGame(countryCode: "UK", playerName: "Tester", seed: 7, story: .fresh, tutorial: true)
        let city: String = e.state.player.cityID
        var draft = NewCompanyDraft(tradeID: "cafe", cityID: city, name: "", pick: nil)
        let standard: Int = try XCTUnwrap(draft.plan(e)).standardIndex
        draft.pick = NewCompanyPlan.Pick(listingIndex: standard, buy: true)
        let size: Double = try XCTUnwrap(draft.size(e))
        let pick = try XCTUnwrap(draft.plan(e)?.pick ?? draft.pick)
        let refusal = e.premisesChoiceRefusal(FoundingOrder(tradeID: "cafe", cityID: city, size: size, name: nil, pick: pick, choices: draft.choices))
        let summary = FoundCompanySummary.make(e, draft: draft, estimates: [:])
        XCTAssertEqual(summary.placeBlocks, refusal != nil && refusal != .notEnoughCash)
    }

    func testAVeryLongPaybackIsSaidInPlainWords() {
        XCTAssertEqual(StartText.weeks(1030, 3674), "over 5 years")
        XCTAssertEqual(StartText.weeks(200, 400), "200 weeks to over 5 years")
        XCTAssertEqual(StartText.weeks(20, 30), "20 to 30 weeks")
    }

    func testWarmComputesTheChosenTradeAndAtMostTwelve() async throws {
        let e = try GameEngine.newGame(countryCode: "UK", playerName: "Tester", seed: 7, story: .fresh, tutorial: true)
        let estimator = StartEstimator()
        let city: String = e.state.player.cityID
        let chosen = try XCTUnwrap(e.startableRows(cityID: city).filter { $0.isFunded }.last?.tradeID)
        estimator.warm(e, cityID: city, chosen: chosen)
        var waited = 0
        while !estimator.shown.hasSuffix("true") && waited < 900 {
            try await Task.sleep(nanoseconds: 100_000_000)
            waited += 1
        }
        XCTAssertNotNil(estimator.cached(e, chosen, city))
        XCTAssertLessThanOrEqual(estimator.done.count, StartWarm.most)
    }

    private func cafePlan(_ choices: SetupChoices = SetupChoices()) throws -> NewCompanyPlan {
        let e = try GameEngine.newGame(countryCode: "NO", playerName: "T", seed: 4, story: .loan, computerPlayers: .none)
        let city: String = e.state.player.cityID
        let size: Double = try XCTUnwrap(e.openingSize(tradeID: "cafe", cityID: city))
        return try XCTUnwrap(e.newCompanyPlan(tradeID: "cafe", cityID: city, size: size, choices: choices))
    }

    func testTheRowsUnderToOpenAddUpToToOpen() throws {
        let plan: NewCompanyPlan = try cafePlan()
        XCTAssertNil(plan.firstRun)
        let rows = FoundingPriceWords.openRows(plan)
        XCTAssertEqual(rows.reduce(0) { $0 + $1.amount }, plan.price, accuracy: 0.5)
        XCTAssertEqual(rows.first { $0.id == "capital" }?.amount, plan.estimate.shareCapital)
    }

    private func firstCafePlan() throws -> (cash: Double, rate: Double, plan: NewCompanyPlan) {
        let e = try GameEngine.newGame(countryCode: "UK", playerName: "Tester", seed: 7, story: .fresh, tutorial: true)
        let city: String = e.state.player.cityID
        let size: Double = try XCTUnwrap(e.openingSize(tradeID: "cafe", cityID: city))
        return (e.state.cash, e.homeCurrency.rate, try XCTUnwrap(e.newCompanyPlan(tradeID: "cafe", cityID: city, size: size)))
    }

    func testTheFirstFoundingRowsAddUpToToOpenToo() throws {
        let plan: NewCompanyPlan = try firstCafePlan().plan
        XCTAssertNotNil(plan.firstRun)
        XCTAssertEqual(FoundingPriceWords.openRows(plan).reduce(0) { $0 + $1.amount }, plan.price, accuracy: try firstCafePlan().rate)
    }

    func testTheFirstFoundingSaysTheMoneyThePlayerReallyHas() throws {
        let made = try firstCafePlan()
        XCTAssertEqual(FoundingPriceWords.haveNow(made.plan), made.cash, accuracy: 0.5)
    }

    func testNoTradeMarkedLowCostCostsMoreThanOneThatIsNot() throws {
        let e = try GameEngine.newGame(countryCode: "UK", playerName: "Tester", seed: 7, story: .fresh, tutorial: true)
        let city: String = e.state.player.cityID
        let trades = FoundCompanySummary.make(e, draft: NewCompanyDraft(tradeID: "", cityID: city, name: "", pick: nil), estimates: [:]).trades.filter { $0.choosable }
        let dearestLow: Double = try XCTUnwrap(trades.filter { $0.lowCost }.compactMap { $0.cost }.max())
        let cheapestOther: Double = try XCTUnwrap(trades.filter { !$0.lowCost }.compactMap { $0.cost }.min())
        XCTAssertLessThanOrEqual(dearestLow, cheapestOther)
    }

    func testTheCardSaysLowCostByThePriceItShows() throws {
        let e = try GameEngine.newGame(countryCode: "UK", playerName: "Tester", seed: 7, story: .fresh, tutorial: true)
        let summary = FoundCompanySummary.make(e, draft: NewCompanyDraft(tradeID: "", cityID: e.state.player.cityID, name: "", pick: nil), estimates: [:])
        var choice: TradeChoice = try XCTUnwrap(summary.trades.first { $0.choosable })
        choice.pill = .lowCost
        choice.lowCost = false
        XCTAssertEqual(TradeCardWords.tag(choice), "Needs care")
        choice.pill = .care
        choice.lowCost = true
        XCTAssertEqual(TradeCardWords.tag(choice), "Low cost")
        choice.pill = .easier
        XCTAssertEqual(TradeCardWords.tag(choice), "Easier start")
        choice.pill = nil
        XCTAssertNil(TradeCardWords.tag(choice))
    }

    func testAWayThatIsNotEnoughCannotBePicked() throws {
        let plan: NewCompanyPlan = try cafePlan()
        let usable: Double = plan.usable(keepingReserve: true)
        let dear = PlanAlternative(id: "dear", title: "Dear", detail: "", needed: usable, saving: 0, price: usable + 1000, size: nil, monthlyRent: nil)
        let fine = PlanAlternative(id: "fine", title: "Fine", detail: "", needed: 1, saving: 0, price: usable, size: nil, monthlyRent: nil)
        XCTAssertFalse(FoundingPriceWords.canPick(dear, plan, keepingReserve: true))
        XCTAssertTrue(FoundingPriceWords.canPick(fine, plan, keepingReserve: true))
    }

    func testAPlayerWhoCanFundNoTradeIsNotLeftWaitingForPrices() {
        XCTAssertFalse(TradeListWords.loading([]))
    }

    func testStartSmallerSendsThePlayerBackToPickAPlace() throws {
        let screen: String = try source("FoundCompanyScreen.swift")
        XCTAssertTrue(screen.contains("withAnimation(MBMotion.enter) { step = .place }"))
        XCTAssertTrue(screen.contains("blockedReason != nil || needsPlacePick"))
    }

    private func source(_ path: String) throws -> String {
        let app: URL = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Ledger")
        return try String(contentsOf: app.appendingPathComponent("Features/Founding/" + path), encoding: .utf8)
    }

    func testEveryStepAfterTheFirstHasTheHeaderArrowAndTheSwipe() throws {
        let screen: String = try source("FoundCompanyScreen.swift")
        XCTAssertTrue(screen.contains("showsBack: true)"))
        XCTAssertTrue(screen.contains(".mbBack(backMove == .leave ? nil : { back() })"))
        XCTAssertTrue(screen.contains(".swipeBackEnabled(canStep: { backMove != .leave }, step: { back() })"))
        for step in [FoundCompanyScreen.Step.about, .place, .look, .ready] {
            XCTAssertNotEqual(FoundingBack.from(step, seeingAll: false, hasFirstChoices: false), .leave)
        }
    }

    func testEveryStepHasOneLookAndTheBarBelongsToThePage() throws {
        let screen: String = try source("FoundCompanyScreen.swift")
        XCTAssertTrue(screen.contains(".mbPageLook(MBAppLook.city)"))
        XCTAssertFalse(screen.contains("MB.groundDeep"))
        XCTAssertFalse(screen.contains("MBHairline()"))
    }

    func testOnlyABusinessWithPremisesIsAskedForAShopSign() {
        XCTAssertFalse(ShopLook.asksForSign("home"))
        XCTAssertFalse(ShopLook.asksForSign("none"))
        XCTAssertFalse(ShopLook.asksForSign(nil))
        XCTAssertTrue(ShopLook.asksForSign("shop"))
    }

    func testThePreviewIsAPictureWithTheCompanySign() throws {
        let steps: String = try source("FoundCompanySteps.swift")
        XCTAssertTrue(steps.contains("CompanySign("))
        XCTAssertTrue(steps.contains("MBPictureBand("))
        XCTAssertFalse(steps.contains("Rectangle().fill(MB.well)"))
        XCTAssertFalse(steps.contains("shop-colour-"))
        XCTAssertTrue(steps.contains("Text(\"Backdrop\")"))
        XCTAssertTrue(steps.contains("Kind of sign"))
    }

    func testThereAreFourStepsAndSigningIsOnTheLastOne() throws {
        XCTAssertEqual(FoundCompanyScreen.stepTotal, 4)
        XCTAssertEqual(FoundCompanyScreen.stepLine(.ready), "Step 4 of 4")
        XCTAssertEqual(FoundCompanyScreen.stepLine(.trade), "Step 1 of 4")
        XCTAssertTrue(try source("FoundCompanySteps.swift").contains("FoundingTotalCard("))
        XCTAssertFalse(try source("FoundCompanyScreen.swift").contains("case .sign"))
    }

    func testASizeThatChangesNothingIsNotOffered() throws {
        let e = try GameEngine.newGame(countryCode: "UK", playerName: "Tester", seed: 7, story: .fresh, tutorial: true)
        let draft = NewCompanyDraft(tradeID: "tutor", cityID: e.state.player.cityID, name: "", pick: nil)
        var options = OpeningOptions(try XCTUnwrap(draft.plan(e)))
        options.stock = false
        options.team = false
        options.equipment = false
        XCTAssertEqual(options.sizes, [])
        options.equipment = true
        XCTAssertEqual(options.sizes, [.standard, .all])
        options.stock = true
        XCTAssertEqual(options.sizes, [.small, .standard, .all])
    }

    func testAServiceTradeDoesNotPromiseBulkOrders() {
        for id in ["cleaning", "security", "staffing", "plumber", "electrician", "webdev", "mktg"] {
            let words: String = SalesChannelWords.pitch(.business, tradeID: id).lowercased()
            XCTAssertFalse(words.contains("bulk"), id)
            XCTAssertFalse(words.contains("deliver"), id)
        }
    }

    func testTheOpeningChoicesSayWhatTheyGive() {
        XCTAssertEqual(OpeningOptions.teamLine(heads: 3, monthly: "12 000 kr", hiredLater: false), "3 people, 12 000 kr a month")
        XCTAssertEqual(OpeningOptions.teamLine(heads: 0, monthly: "0 kr", hiredLater: false), "Only you")
        XCTAssertEqual(OpeningOptions.stockLine(.half, amount: "450 kr"), "Half shelves: 450 kr, bought the day you open.")
        XCTAssertEqual(OpeningOptions.stockLine(.none, amount: "0 kr"), "Nothing to sell until you buy goods.")
        XCTAssertEqual([SetupChoices.Stock.full, .half, .none].map(OpeningOptions.next), [.half, .none, .full])
    }

    func testARowWithNothingToChooseIsNotShown() throws {
        let e = try GameEngine.newGame(countryCode: "UK", playerName: "Tester", seed: 7, story: .fresh, tutorial: true)
        let draft = NewCompanyDraft(tradeID: "tutor", cityID: e.state.player.cityID, name: "", pick: nil)
        let plan = try XCTUnwrap(draft.plan(e))
        let options = OpeningOptions(plan)
        XCTAssertEqual(options.stock, plan.estimate.stock > 0)
        XCTAssertEqual(options.equipment, options.equipmentCost > 0)
        XCTAssertEqual(options.team, plan.estimate.firstPayroll > plan.estimate.minimumPayroll)
    }

    func testTheSignStepIsOneSheetWithThePadAndNoRiskEssay() throws {
        let sheet: String = try source("FoundingTotalCard.swift")
        XCTAssertTrue(sheet.contains("MBSignaturePad("))
        XCTAssertTrue(sheet.contains("Sign here"))
        XCTAssertTrue(sheet.contains("Costs each month about"))
        XCTAssertFalse(sheet.contains(".displayFigure"))
        let steps: String = try source("FoundCompanySteps.swift")
        XCTAssertFalse(steps.contains("Text(\"Risks\")"))
        XCTAssertFalse(steps.contains("MBSignaturePad("))
        XCTAssertTrue(try source("FoundCompanyScreen.swift").contains("FoundingSignStrip("))
        XCTAssertTrue(try source("FoundingDetailsSheet.swift").contains("MBCardSection(\"Risks\")"))
    }
}
