import XCTest
import GameCore
import Countries
import Finance
import Businesses
import Events
import Simulation

final class PlaytestNumbersTests: XCTestCase {
    private func playerEngine(openSecond: Bool = false) throws -> (GameEngine, Int) {
        var e = try GameEngine.newTestGame(countryCode: "NO", playerName: "Tester", seed: 4242)
        var id = 0
        e.update { s, data, ctx in
            Ledger.move(&s, 5_000_000, why: "Test funds")
            if case .success(let i) = CompanySetup.create(&s, tradeID: "cafe", cityID: s.player.cityID, data: data, context: ctx) { id = i }
            let est = CompanySetup.estimate(tradeID: "cafe", cityID: s.player.cityID, size: 1, state: s, data: data)
            Payments.injectCash(&s, companyID: id, amount: (est?.total ?? 1_000_000) * 1.6)
            _ = CompanySetup.quickSetup(&s, companyID: id, data: data)
        }
        return (e, id)
    }

    func testNetWorthSeriesEndsAtTheLiveNetWorth() throws {
        var (e, _) = try playerEngine()
        for _ in 0..<3 { e.nextDay() }
        e.update { s, _, _ in Ledger.move(&s, 12_345, why: "Gift") }
        let series = e.netWorthSeries(days: 30)
        XCTAssertEqual(try XCTUnwrap(series.last), e.netWorth.total, accuracy: 0.01)
    }

    func testNetWorthOnDayZeroIsCashPlusAssetsNotAStaleZero() throws {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: 7, story: .heir)
        e.update { s, _, _ in
            s.rest["dayHist"] = .object(["nw": .array([.number(0)]), "cash": .array([.number(0)]), "nwW": .array([.number(0)])])
        }
        let live = e.netWorth.total
        XCTAssertGreaterThan(live, 0)
        XCTAssertEqual(live, e.state.accountBalance - e.state.loans.reduce(0) { $0 + $1.balance } + e.netWorth.companies, accuracy: 1)
        XCTAssertEqual(try XCTUnwrap(e.netWorthSeries(days: 30).last), live, accuracy: 0.01)
    }

    func testAfterABankruptcyRestartNetWorthIsLiveAndTheLoanStoryStartsAtCashMinusItsLoan() throws {
        let heir = try BankruptcyRestart.restart(from: try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: 7, story: .heir))
        XCTAssertGreaterThan(heir.netWorth.total, heir.state.cash)
        XCTAssertEqual(try XCTUnwrap(heir.netWorthSeries(days: 30).last), heir.netWorth.total, accuracy: 0.01)
        let loan = try BankruptcyRestart.restart(from: try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: 7, story: .loan))
        let owed = loan.state.loans.reduce(0) { $0 + $1.balance }
        XCTAssertEqual(loan.netWorth.total, loan.state.cash - owed, accuracy: 0.01)
        XCTAssertEqual(try XCTUnwrap(loan.netWorthSeries(days: 30).last), loan.netWorth.total, accuracy: 0.01)
    }

    func testRankingsOwnRowUsesTheSameNetWorthAsEverywhereElse() throws {
        var (e, _) = try playerEngine()
        for _ in 0..<3 { e.nextDay() }
        let row = e.shownLeaderboardRow(playerID: "me")
        XCTAssertEqual(row.netWorth, e.netWorth.total, accuracy: 0.01)
        XCTAssertEqual(e.netWorthSeries(days: 30).last ?? 0, row.netWorth, accuracy: 0.01)
    }

    func testDayReportBalanceIsTheAccountBalanceAfterTheDay() throws {
        var (e, _) = try playerEngine()
        for day in 0..<21 {
            let before = e
            let out = e.nextDay()
            guard !out.gameOver else { break }
            e.update { s, _, _ in Ledger.move(&s, 7_892, why: "Reward after the day") }
            let r = e.dayReport(from: before, fresh: out.newMessages)
            XCTAssertEqual(r.cashEnd, e.state.cash, accuracy: 0.51, "day \(day)")
        }
    }

    func testDayReportProfitIsTheDayResultProfitWithACompanyAbroad() throws {
        var (e, _) = try playerEngine()
        e.update { s, data, ctx in
            guard let uk = data.countries["UK"], case .success(let id) = CompanySetup.create(&s, tradeID: "cafe", cityID: uk.cities[0].id, size: 1, name: "Abroad", countryCode: "UK", data: data, context: ctx) else { return XCTFail("abroad company") }
            let est = CompanySetup.estimate(tradeID: "cafe", cityID: uk.cities[0].id, size: 1, state: s, data: data)
            Payments.injectCash(&s, companyID: id, amount: (est?.total ?? 1_000_000) * 1.6)
            _ = CompanySetup.quickSetup(&s, companyID: id, data: data)
        }
        for day in 0..<21 {
            let before = e
            let out = e.nextDay()
            guard !out.gameOver else { break }
            let r = e.dayReport(from: before, fresh: out.newMessages)
            XCTAssertEqual(r.profit, e.dayResult?.profit ?? r.profit, accuracy: 0.51, "day \(day)")
        }
    }

    func testListingRemembersTheDayItWentOnTheMarket() throws {
        var (e, id) = try playerEngine()
        for _ in 0..<(7 * 3 + 2) { e.nextDay() }
        let day = e.state.day
        XCTAssertGreaterThan(day, 0)
        e.update { s, _, _ in XCTAssertTrue(CompanySale.startListing(&s, companyID: id)) }
        let listing = try XCTUnwrap(CompanySale.listing(e.state, companyID: id))
        XCTAssertEqual(listing.since, e.state.week)
        XCTAssertEqual(listing.sinceDay, day)
    }
}

final class GroupStateTests: XCTestCase {
    func testAnOpenCompanyInItsFirstMonthsIsNotShownAsSettingUp() throws {
        var e = try GameEngine.newTestGame(countryCode: "NO", playerName: "Tester", seed: 4242)
        var id = 0
        e.update { s, data, ctx in
            Ledger.move(&s, 5_000_000, why: "Test funds")
            if case .success(let i) = CompanySetup.create(&s, tradeID: "cafe", cityID: s.player.cityID, data: data, context: ctx) { id = i }
            let est = CompanySetup.estimate(tradeID: "cafe", cityID: s.player.cityID, size: 1, state: s, data: data)
            Payments.injectCash(&s, companyID: id, amount: (est?.total ?? 1_000_000) * 1.6)
            _ = CompanySetup.quickSetup(&s, companyID: id, data: data)
        }
        for _ in 0..<10 { e.nextDay() }
        XCTAssertEqual(e.state.company(id)?.status, .open)
        let node = try XCTUnwrap(e.structureTree().first { $0.companyID == id })
        XCTAssertNotEqual(node.health, .setup)
        XCTAssertEqual(node.health, .fresh)
    }
}

final class SoleOwnerAndSalesRuleTests: XCTestCase {
    private func carCleaning() throws -> (GameEngine, Int) {
        var e = try GameEngine.newTestGame(countryCode: "NO", playerName: "Tester", seed: 4242)
        var id = 0
        e.update { s, data, ctx in
            Ledger.move(&s, 5_000_000, why: "Test funds")
            if case .success(let i) = CompanySetup.create(&s, tradeID: "carclean", cityID: s.player.cityID, data: data, context: ctx) { id = i }
            let est = CompanySetup.estimate(tradeID: "carclean", cityID: s.player.cityID, size: 1, state: s, data: data)
            Payments.injectCash(&s, companyID: id, amount: (est?.total ?? 1_000_000) * 1.6)
            _ = CompanySetup.quickSetup(&s, companyID: id, data: data)
        }
        for _ in 0..<10 { e.nextDay() }
        return (e, id)
    }

    func testASoleOwnerGetsNoBoardProposals() throws {
        let (e, id) = try carCleaning()
        let key = try XCTUnwrap(e.boardKey(companyID: id))
        let proposals = ManagerModel.putForward(e.state, key: key, data: e.data)
        XCTAssertTrue(proposals.isEmpty, "\(proposals.map(\.title))")
    }

    func testTheLastItemOnSaleCannotBeSwitchedOff() throws {
        var (e, id) = try carCleaning()
        var result: SettingResult = .applied
        for choice in e.salesItemChoices(companyID: id) {
            result = e.setItemOffered(companyID: id, itemID: choice.id, on: false)
            if result.isRefused { break }
        }
        XCTAssertTrue(result.isRefused)
        XCTAssertEqual(e.salesItemChoices(companyID: id).filter(\.isOffered).count, 1)
    }
}

final class CurrencyTextScanTests: XCTestCase {
    func testViewCodeBuildsNoCurrencyStringByHand() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("App/Ledger")
        let files = try XCTUnwrap(FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil))
        let patterns = [#"currency(Symbol)?\s*\+\s*NumberStyle"#, #"\bsym\s*\+\s*shown"#, #"\bsymbol\s*\+\s*NumberStyle"#, #"\bsymbol\s*\+\s*number\b"#]
        var hits: [String] = []
        var scanned = 0
        for case let url as URL in files where url.pathExtension == "swift" {
            scanned += 1
            let text = try String(contentsOf: url, encoding: .utf8)
            for p in patterns where text.range(of: p, options: .regularExpression) != nil { hits.append(url.lastPathComponent + " " + p) }
            if text.contains("\"kroner\"") && !url.lastPathComponent.contains("MBMoneyFormat") { hits.append(url.lastPathComponent + " kroner") }
        }
        XCTAssertGreaterThan(scanned, 300)
        XCTAssertTrue(hits.isEmpty, hits.joined(separator: "; "))
    }
}

final class BoardroomSoleOwnerTests: XCTestCase {
    func testASoleOwnerHasNoBoard() throws {
        var e = try GameEngine.newTestGame(countryCode: "NO", playerName: "Tester", seed: 4242)
        var id = 0
        e.update { s, data, ctx in
            Ledger.move(&s, 5_000_000, why: "Test funds")
            if case .success(let i) = CompanySetup.create(&s, tradeID: "cafe", cityID: s.player.cityID, data: data, context: ctx) { id = i }
        }
        XCTAssertFalse(e.hasBoard(companyID: id))
    }
}
