import XCTest
import GameCore
import Countries
@testable import Businesses
@testable import Simulation

final class FirstRunFundingTests: XCTestCase {
    private func figures(_ e: GameEngine) -> (cash: Double, loan: Double, grant: Double, status: CompanyStatus?, start: [String: Double]) {
        let start = e.state.rest["start"]
        let keys = ["cash", "own", "grant", "loan", "weeks"]
        return (e.state.cash, e.state.loans.filter { $0.name == OpeningLoan.label }.reduce(0) { $0 + $1.balance }, StartGrant.amount(e.state),
                e.state.companies.first?.status, Dictionary(uniqueKeysWithValues: keys.map { ($0, start?[$0].double ?? -1) }))
    }

    func testFoundingCafeThroughTheSharedFlowGivesTheOldFreshStartMoney() throws {
        for country in ["UK", "NO"] {
            let old = try GameEngine.newTestGame(countryCode: country, playerName: "T", seed: 9, story: .fresh, tradeID: "cafe", companyName: "Test Cafe", tutorial: true)
            var new = try GameEngine.newTestGame(countryCode: country, playerName: "T", seed: 9, story: .fresh, tutorial: true)
            XCTAssertTrue(new.state.companies.isEmpty)
            let city = new.state.player.cityID
            guard case .success = new.startCompanyChoosingPremises(tradeID: "cafe", cityID: city, size: new.affordableStartSize(tradeID: "cafe", cityID: city), name: "Test Cafe", pick: nil) else {
                return XCTFail("\(country): cafe was not founded")
            }
            let a = figures(old), b = figures(new)
            XCTAssertEqual(b.cash, a.cash, accuracy: 1, "\(country) cash")
            XCTAssertEqual(b.loan, a.loan, accuracy: 1, "\(country) loan")
            XCTAssertEqual(b.grant, a.grant, accuracy: 1, "\(country) grant")
            XCTAssertEqual(b.status, a.status, country)
            XCTAssertEqual(b.status, .open, country)
            XCTAssertEqual(b.start, a.start, country)
            XCTAssertGreaterThan(a.loan, 0, country)
            XCTAssertFalse(LifeStories.firstRunPending(new.state), "\(country) the pending mark ends with the founding")
        }
    }

    func testCafeIsAffordableInTheFirstRunPickerAndNoMoneyIsLentBeforeFounding() throws {
        for country in ["UK", "NO"] {
            let e = try GameEngine.newTestGame(countryCode: country, playerName: "T", seed: 9, story: .fresh, tutorial: true)
            let row = try XCTUnwrap(e.tradePickerRows().first { $0.tradeID == "cafe" })
            XCTAssertNil(row.blocked, country)
            XCTAssertTrue(row.isFunded, country)
            XCTAssertTrue(e.state.loans.isEmpty, country)
            XCTAssertGreaterThan(e.state.cash, 0, country)
        }
    }

    private func firstRun(_ country: String = "UK") throws -> GameEngine {
        try GameEngine.newTestGame(countryCode: country, playerName: "T", seed: 9, story: .fresh, tutorial: true)
    }

    private func recommended(_ e: GameEngine, _ trade: String = "cafe") -> Double? {
        e.affordableStartSize(tradeID: trade, cityID: e.state.player.cityID)
    }

    private func found(_ e: inout GameEngine, size: Double?, pick: NewCompanyPlan.Pick? = nil, choices: SetupChoices = SetupChoices()) -> Result<NewCompanyOutcome, CompanySetup.StartError> {
        e.startCompanyChoosingPremises(tradeID: "cafe", cityID: e.state.player.cityID, size: size, name: "Test Cafe", pick: pick, choices: choices)
    }

    func testDefaultChoicesReproduceTheClassicCafeNumbers() throws {
        var e = try firstRun()
        guard case .success = found(&e, size: recommended(e)) else { return XCTFail("not founded") }
        let f = figures(e)
        XCTAssertEqual(f.start["own"] ?? 0, 94_810, accuracy: 1)
        XCTAssertEqual(f.loan, 436_000, accuracy: 1)
        XCTAssertEqual(f.grant, 17_900, accuracy: 1)
    }

    func testThePlanShowsTheRealOpeningNumbersAndMatchesWhatFoundingDoes() throws {
        var e = try firstRun()
        let size = try XCTUnwrap(recommended(e))
        let plan = try XCTUnwrap(e.newCompanyPlan(tradeID: "cafe", cityID: e.state.player.cityID, size: size))
        let quote = try XCTUnwrap(plan.firstRun)
        XCTAssertTrue(quote.isAffordable)
        guard case .success = found(&e, size: size) else { return XCTFail("not founded") }
        let f = figures(e)
        XCTAssertEqual(quote.loan, f.loan, accuracy: 1)
        XCTAssertEqual(quote.grant, f.grant, accuracy: 1)
        XCTAssertEqual(quote.savings, f.start["own"] ?? 0, accuracy: 1)
        XCTAssertEqual(quote.cashAfter, f.cash, accuracy: 1)
    }

    func testASmallerSetupBorrowsLessAndALargerOneBorrowsMoreAndHiresMore() throws {
        let base = try XCTUnwrap(recommended(try firstRun()))
        let probe = try firstRun()
        let cheapest = try XCTUnwrap(probe.newCompanyPlan(tradeID: "cafe", cityID: probe.state.player.cityID, size: base)?.options.min { $0.rentUpfront < $1.rentUpfront })
        let setups: [(String, Double, NewCompanyPlan.Pick?, SetupChoices)] = [
            ("default", base, nil, SetupChoices()),
            ("small", base, .init(listingIndex: cheapest.index, buy: false), SetupChoices(stock: .none)),
            ("large", base + 0.5, nil, SetupChoices())]
        var loans: [Double] = [], staff: [Int] = []
        for (name, size, pick, choices) in setups {
            var e = try firstRun()
            guard case .success(let out) = found(&e, size: size, pick: pick, choices: choices) else { return XCTFail("\(name) not founded") }
            let f = figures(e)
            loans.append(f.loan)
            staff.append(e.state.payrollMembers(of: try XCTUnwrap(e.state.company(out.companyID))).count)
            print("FIRSTRUN", name, "loan", f.loan, "grant", f.grant, "staff", staff.last ?? 0, "own", f.start["own"] ?? 0)
        }
        XCTAssertLessThan(loans[1], loans[0])
        XCTAssertGreaterThan(loans[2], loans[0])
        XCTAssertGreaterThan(staff[2], staff[0])
    }

    func testChosenPremisesAndStockAreBuiltAndFinanced() throws {
        var base = try firstRun()
        let size = try XCTUnwrap(recommended(base))
        let city = base.state.player.cityID
        let options = try XCTUnwrap(base.newCompanyPlan(tradeID: "cafe", cityID: city, size: size)).options
        XCTAssertGreaterThan(options.count, 1)
        let cheapest = try XCTUnwrap(options.min { $0.rentUpfront < $1.rentUpfront })
        let dearest = try XCTUnwrap(options.max { $0.rentUpfront < $1.rentUpfront })
        var a = try firstRun(), b = try firstRun(), c = try firstRun()
        guard case .success(let cheap) = found(&a, size: size, pick: .init(listingIndex: cheapest.index, buy: false)),
              case .success = found(&b, size: size, pick: .init(listingIndex: dearest.index, buy: false)),
              case .success = found(&c, size: size, choices: SetupChoices(stock: .none)) else { return XCTFail("not founded") }
        XCTAssertEqual(cheap.premises, .ok)
        XCTAssertLessThan(figures(a).loan, figures(b).loan)
        guard case .success = found(&base, size: size) else { return XCTFail("not founded") }
        XCTAssertLessThan(figures(c).loan, figures(base).loan, "no opening stock needs less borrowing")
    }

    func testAnOverLargeChoiceIsRefusedAndNoMoneyMoves() throws {
        var e = try firstRun()
        let city = e.state.player.cityID
        let size = try XCTUnwrap(e.data.catalog["cafe"]).maxSize
        let plan = try XCTUnwrap(e.newCompanyPlan(tradeID: "cafe", cityID: city, size: size))
        let quote = try XCTUnwrap(plan.firstRun)
        XCTAssertFalse(quote.isAffordable)
        XCTAssertNotNil(quote.refusal)
        let before = e.state
        let result = found(&e, size: size)
        guard case .failure = result else { return XCTFail("an over-large setup was founded") }
        XCTAssertEqual(e.state.cash, before.cash)
        XCTAssertTrue(e.state.loans.isEmpty)
        XCTAssertTrue(e.state.companies.isEmpty)
        XCTAssertTrue(LifeStories.firstRunPending(e.state))
    }

    func testASaveTakenWhileTheStartIsPendingStillFoundsWithTheClassicNumbers() throws {
        let original = try firstRun()
        XCTAssertTrue(original.state.companies.isEmpty)
        let bytes = try JSONEncoder().encode(original.state)
        let restored = try JSONDecoder().decode(GameState.self, from: bytes)
        XCTAssertTrue(LifeStories.firstRunPending(restored))
        var e = GameEngine(state: restored, data: original.data, events: original.events, marketing: original.marketing)
        guard case .success = found(&e, size: recommended(e)) else { return XCTFail("not founded") }
        let f = figures(e)
        XCTAssertEqual(f.start["own"] ?? 0, 94_810, accuracy: 1)
        XCTAssertEqual(f.loan, 436_000, accuracy: 1)
        XCTAssertEqual(f.grant, 17_900, accuracy: 1)
        XCTAssertFalse(LifeStories.firstRunPending(e.state))
    }

    func testTheMonthlyCostsComeFromTheQuoteAndMatchTheBuiltCompany() throws {
        var e = try firstRun()
        let size = try XCTUnwrap(recommended(e))
        let quote = try XCTUnwrap(e.newCompanyPlan(tradeID: "cafe", cityID: e.state.player.cityID, size: size)?.firstRun)
        let monthly = try XCTUnwrap(quote.monthly)
        XCTAssertEqual(monthly.lines.first { $0.id == "loan" }?.amount ?? 0, quote.monthlyPayment, accuracy: 1)
        XCTAssertEqual(monthly.total, monthly.lines.reduce(0) { $0 + $1.amount }, accuracy: 0.01)
        guard case .success(let out) = found(&e, size: size) else { return XCTFail("not founded") }
        let co = try XCTUnwrap(e.state.company(out.companyID))
        XCTAssertEqual(monthly.staffCount, e.state.payrollMembers(of: co).count)
    }
}
