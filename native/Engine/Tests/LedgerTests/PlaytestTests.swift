import XCTest
import GameCore
import Countries
import Finance
import Businesses
@testable import Simulation

final class PlaytestTests: XCTestCase {
    typealias Run = (code: String, bankruptWeek: Int?, cashPositive: Bool, m7Week: Int?, m10Week: Int?)

    private func codes() throws -> [String] { try CountryBook.bundled().countries.map { $0.code } }

    private func fresh(_ code: String, seed: Int) throws -> GameEngine {
        try GameEngine.newTestGame(countryCode: code, playerName: "T", seed: seed, story: .fresh, tradeID: "cafe", companyName: "Test Cafe")
    }

    private func answerFirst(_ e: inout GameEngine) {
        for m in e.openDecisions where !m.options.isEmpty { _ = e.answer(messageID: m.id, option: 0) }
    }

    private func isBroke(_ e: GameEngine) -> Bool { e.state.isGameOver || e.state.companies.contains { $0.status == .bust } }

    private func seeds(forCountryAt i: Int) -> [Int] { [i % 5 + 1, (i + 2) % 5 + 1] }

    private func median(_ v: [Double]) -> Double {
        let s = v.sorted()
        guard !s.isEmpty else { return 0 }
        return s.count % 2 == 1 ? s[s.count / 2] : (s[s.count / 2 - 1] + s[s.count / 2]) / 2
    }

    private func orderWhatIsShort(_ e: inout GameEngine) {
        for co in e.state.companies where co.status == .open {
            if let out = e.supplyOutlook(companyID: co.id), out.byHand, !out.short.isEmpty { _ = e.orderShortSupplies(companyID: co.id) }
        }
    }

    private func tendWeek(_ e: inout GameEngine) {
        guard let co = e.state.companies.first, co.status == .open else { return }
        if co.lastWeek.utilization >= 0.95, e.effectivePriceLevel(co) < 1 { _ = e.setAllPrices(companyID: co.id, multiplier: e.data.balance.priceMultiplier(level: e.effectivePriceLevel(co) + 0.5)) }
        guard let ch = e.marketing.channels["google"], ch.budgetOptions.count > 1 else { return }
        let want = e.state.cash > ch.budgetOptions[1] * 12 ? ch.budgetOptions[1] : 0
        if (co.value(CompanyKey.marketing)["google"]["b"].double > 0) != (want > 0) { _ = e.setCampaign(companyID: co.id, channel: "google", weeklyBudget: want) }
    }

    private func firstYear(_ code: String, seed: Int, tended: Bool) throws -> (change: Double, bankruptWeek: Int?) {
        var e = try fresh(code, seed: seed)
        let start = e.netWorth.total
        var bankrupt: Int? = nil
        for day in 0..<364 {
            if day % 7 == 0, let id = e.state.companies.first?.id { e.markOwnerAction(id) }
            if tended, day % 7 == 0, day > 0 { tendWeek(&e) }
            orderWhatIsShort(&e)
            e.nextDay()
            if bankrupt == nil, isBroke(e) { bankrupt = e.state.week }
        }
        return ((e.netWorth.total - start) / abs(start), bankrupt)
    }

    func testOrderingYourOwnGoodsKeepsAShopAlive() throws {
        for code in ["NO", "UK", "PL", "US"] {
            let r = try firstYear(code, seed: 1, tended: false)
            print("ORDERS \(code) change=\(r.change) bankrupt=\(r.bankruptWeek.map(String.init) ?? "-")")
            XCTAssertNil(r.bankruptWeek, code)
            XCTAssertGreaterThan(r.change, -0.5, code)
        }
    }

    func testPassiveBotNeitherThrivesNorCollapsesInItsFirstYear() throws {
        var rows: [String] = [], early: [String] = [], changes: [Double] = [], gone = 0
        for (i, c) in try codes().enumerated() {
            for seed in seeds(forCountryAt: i) {
                let r = try firstYear(c, seed: seed, tended: false)
                changes.append(r.change)
                rows.append("\(c) seed \(seed) bankrupt=\(r.bankruptWeek.map(String.init) ?? "-") change=\(String(format: "%+.2f", r.change))x")
                if let w = r.bankruptWeek, w < 27 { early.append("\(c) seed \(seed): week \(w)") }
                if r.bankruptWeek != nil { gone += 1 }
            }
        }
        print("PLAYTEST passive\n" + rows.joined(separator: "\n"))
        XCTAssertTrue(early.isEmpty, "bankrupt before week 27: " + early.joined(separator: "; "))
        let most = Int((Double(rows.count) * 0.15).rounded(.down))
        XCTAssertLessThanOrEqual(gone, most, "a shop left on its defaults went under in year 1 in \(gone) of \(rows.count) runs")
        XCTAssertEqual(median(changes), 0, accuracy: 0.3, "the median shop left on its defaults ends its first year about where it started")
    }

    func testTendingTheShopBeatsLeavingItAlone() throws {
        var rows: [String] = [], gains: [Double] = []
        for (i, c) in try codes().enumerated() {
            let seed = i % 5 + 1
            let left = try firstYear(c, seed: seed, tended: false), tended = try firstYear(c, seed: seed, tended: true)
            gains.append(tended.change - left.change)
            rows.append("\(c) seed \(seed) alone=\(String(format: "%+.2f", left.change))x tended=\(String(format: "%+.2f", tended.change))x")
        }
        print("PLAYTEST tended\n" + rows.joined(separator: "\n"))
        XCTAssertGreaterThan(median(gains), 0.15, "prices and advertising lift the first year clearly above leaving the shop alone")
        XCTAssertGreaterThanOrEqual(gains.filter { $0 > 0 }.count * 3, gains.count * 2, "tending wins in at least two thirds of countries")
    }

    private func ladderBot(_ code: String, seed: Int, price: Double) throws -> Run {
        var e = try fresh(code, seed: seed)
        let id = try XCTUnwrap(e.state.companies.first?.id)
        let cur = e.homeCurrency
        let channels = ["google", "meta", "seo"].filter { e.marketing.channels[$0] != nil }
        _ = e.setAllPrices(companyID: id, multiplier: e.data.balance.priceMultiplier(level: price))
        for k in channels { if let ch = e.marketing.channels[k], ch.budgetOptions.count > 1 { _ = e.setCampaign(companyID: id, channel: k, weeklyBudget: ch.budgetOptions[1]) } }
        var stoppedAds = false, managerTried = false, second = false
        var bankrupt: Int? = nil, m7: Int? = nil, m10: Int? = nil
        var injected = false
        for day in 0..<364 {
            if !injected && day == 8 && !e.openDecisions.contains(where: { !$0.options.isEmpty }) {
                injected = true
                e.update { s, _, _ in
                    s.addMessage(kind: "ask", from: "Test", title: "A decision", body: "Pick one.", companyID: id, status: "open",
                                 options: [.option("Fine", "")], action: FirstYear.frozenAction)
                }
            }
            orderWhatIsShort(&e)
            e.nextDay()
            answerFirst(&e)
            if bankrupt == nil, isBroke(e) { bankrupt = e.state.week }
            if !stoppedAds, Gates.goalDone(e.state, 5) { stoppedAds = true; for k in channels { _ = e.setCampaign(companyID: id, channel: k, weeklyBudget: 0) } }
            if m7 == nil, Gates.goalDone(e.state, 7) { m7 = e.state.week }
            if m7 != nil, !managerTried, !Gates.goalDone(e.state, 8), let c = e.searchManagers(companyID: id)?.first {
                managerTried = true
                _ = e.hireManager(personID: c.id, companyID: id, monthlyWage: c.askingMonthlyWage * 1.3)
            }
            if Gates.goalDone(e.state, 8), !second, Gates.companiesOwned(e.state) < 2 {
                second = true
                e.update { s, _, _ in Ledger.move(&s, cur.scaledPrice(400_000), why: "Test funds") }
                _ = e.startCompany(tradeID: "cafe", cityID: e.state.player.cityID, name: "Second Cafe")
            }
            if m10 == nil, Gates.goalDone(e.state, 10) { m10 = e.state.week; break }
        }
        return (code, bankrupt, true, m7, m10)
    }

    func testLadderBotReachesM7ByWeek20AndM10ByWeek40AcrossSeeds() throws {
        var rows: [String] = [], m7: [Double] = [], m10: [Double] = [], gone: [String] = []
        for (i, c) in try codes().enumerated() {
            let seed = i % 5 + 1
            var best: Run = (c, nil, false, nil, nil)
            for price in [0.0, -1.0, 1.0] {
                best = try ladderBot(c, seed: seed, price: price)
                if let a = best.m7Week, a <= 20, let b = best.m10Week, b <= 40 { break }
            }
            rows.append("\(c) seed \(seed) M7=\(best.m7Week.map(String.init) ?? "-") M10=\(best.m10Week.map(String.init) ?? "-")")
            m7.append(Double(best.m7Week ?? 53))
            m10.append(Double(best.m10Week ?? 53))
            if let w = best.bankruptWeek { gone.append("\(c) seed \(seed): week \(w)") }
        }
        print("PLAYTEST ladder\n" + rows.joined(separator: "\n"))
        XCTAssertLessThanOrEqual(median(m7), 20, "median week for M7")
        XCTAssertLessThanOrEqual(median(m10), 40, "median week for M10")
        XCTAssertLessThanOrEqual(m10.filter { $0 > 52 }.count, m10.count * 15 / 100, "runs that never reach M10 in a year")
        XCTAssertTrue(gone.isEmpty, "ladder bot went bankrupt: " + gone.joined(separator: "; "))
    }
}
