import XCTest
import GameCore
import Finance
@testable import Businesses
@testable import Simulation

final class FailureAndGrowthTests: XCTestCase {
    private struct Outcome {
        var redWeek: Int?
        var bustWeek: Int?
        var finalWorth: Double
        var startWorth: Double
        var peakWorth: Double
    }

    private enum Mistake: String, CaseIterable {
        case overhiring, priceFarAboveMarket, largestLoanSpent, taxIgnored
    }

    private let weeks = 70

    private func start(_ country: String, seed: Int) throws -> (GameEngine, Int) {
        let e = try GameEngine.newTestGame(countryCode: country, playerName: "T", seed: seed, story: .fresh, tradeID: "cafe", companyName: "Test Cafe", tutorial: false)
        return (e, e.state.companies[0].id)
    }

    private func hireMany(_ e: inout GameEngine, _ id: Int, count: Int) {
        for n in 0..<count {
            var pid = 0
            e.update { s, d, _ in
                var p = Hiring.generateCandidate(role: ["barista", "cook", "waiter"][n % 3], company: s.company(id), tier: "mid", state: &s, data: d)
                p.set("pers", "steady")
                s.people[p.id] = p
                pid = p.id
            }
            _ = e.hire(personID: pid, companyID: id, monthlyWage: (e.state.people[pid]?.askingMonthlyWage ?? 0) * 1.5)
        }
    }

    private func apply(_ mistake: Mistake, _ e: inout GameEngine, _ id: Int) {
        switch mistake {
        case .overhiring:
            hireMany(&e, id, count: 12)
        case .priceFarAboveMarket:
            _ = e.setAllPrices(companyID: id, multiplier: e.data.balance.priceMultiplier(level: 3))
        case .largestLoanSpent:
            let offer = e.loanOffer(kind: "cons", amount: 1)
            _ = e.takeLoan(kind: "cons", amount: offer.maximum, termMonths: 60)
            e.update { s, _, _ in Ledger.move(&s, -max(0, s.cash), why: "Spent") }
        case .taxIgnored:
            e.update { s, _, _ in Ledger.move(&s, -max(0, s.cash), why: "Spent") }
        }
    }

    private func play(_ e: inout GameEngine, answering: Bool) -> Outcome {
        var out = Outcome(redWeek: nil, bustWeek: nil, finalWorth: 0, startWorth: e.netWorth.total, peakWorth: e.netWorth.total)
        for day in 0..<(weeks * 7) {
            e.ensureDayCard()
            if let card = e.pendingDecision, !card.options.isEmpty { if answering { _ = e.answer(messageID: card.id, option: 0) } else { e.deferDecision(messageID: card.id) } }
            if e.dayOffer != nil { e.answerDayOffer(take: false) }
            e.nextDay()
            if out.redWeek == nil, PlayerDebt.cannotPay(e.state) { out.redWeek = e.state.week }
            if day % 7 == 6 { out.peakWorth = max(out.peakWorth, e.netWorth.total) }
            if e.state.isGameOver || e.state.companies.contains(where: { $0.status == .bust }) { out.bustWeek = e.state.week; break }
        }
        out.finalWorth = e.netWorth.total
        return out
    }

    func testCarelessPlayEndsInBankruptcyWhenTheAccountGoesRed() throws {
        var lines: [String] = []
        var failures: [String] = []
        for country in ["NO", "LT"] {
            for mistake in Mistake.allCases {
                var e = try start(country, seed: 1).0
                let id = e.state.companies[0].id
                apply(mistake, &e, id)
                let r = play(&e, answering: false)
                lines.append("\(country) \(mistake.rawValue): red week \(r.redWeek.map(String.init) ?? "-") bust week \(r.bustWeek.map(String.init) ?? "-") worth \(Int(r.startWorth)) to \(Int(r.finalWorth))")
                let allowedWeeks = mistake == .priceFarAboveMarket ? 20 : 5
                if r.bustWeek == nil || r.redWeek == nil || r.bustWeek! - r.redWeek! > allowedWeeks { failures.append("\(country) \(mistake.rawValue)") }
            }
        }
        print("FAILURE careless\n" + lines.joined(separator: "\n"))
        XCTAssertTrue(failures.isEmpty, "careless play that did not end in bankruptcy within 5 weeks of the account going red: " + failures.joined(separator: "; "))
    }

    func testAPassivePlayerSlowlyLosesMoney() throws {
        var lines: [String] = []
        var changes: [Double] = []
        for country in ["NO", "LT"] {
            for seed in 1...3 {
                var e = try start(country, seed: seed).0
                let r = play(&e, answering: false)
                changes.append((r.finalWorth - r.startWorth) / abs(r.startWorth))
                lines.append("\(country) seed \(seed): bust \(r.bustWeek.map(String.init) ?? "-") worth \(Int(r.startWorth)) to \(Int(r.finalWorth))")
            }
        }
        print("FAILURE passive\n" + lines.joined(separator: "\n"))
        let sorted = changes.sorted()
        XCTAssertLessThan(sorted[sorted.count / 2], 0, "a passive player slowly loses money (median change \(sorted[sorted.count / 2]))")
    }

    func testASensibleActivePlayerGrowsButNotTooFast() throws {
        var lines: [String] = []
        var growths: [Double] = []
        for country in ["NO", "LT"] {
            for seed in 1...3 {
                var e = try start(country, seed: seed).0
                var tending = ShopTending(levers: "pask")
                let startWorth = e.netWorth.total
                var bust: Int? = nil
                for day in 0..<364 {
                    if day % 7 == 0, day > 0 { tending.week(&e) }
                    e.orderWhatIsShort()
                    e.ensureDayCard()
                    if let card = e.pendingDecision, !card.options.isEmpty { e.deferDecision(messageID: card.id) }
                    if e.dayOffer != nil { e.answerDayOffer(take: false) }
                    e.nextDay()
                    if bust == nil, e.state.isGameOver || e.state.companies.contains(where: { $0.status == .bust }) { bust = e.state.week }
                }
                let growth = (e.netWorth.total - startWorth) / abs(startWorth)
                lines.append("\(country) seed \(seed): worth \(Int(startWorth)) to \(Int(e.netWorth.total)) growth \(String(format: "%+.2f", growth)) bust \(bust.map(String.init) ?? "-")")
                growths.append(growth)
                XCTAssertNil(bust, lines.last ?? "")
            }
        }
        print("FAILURE active\n" + lines.joined(separator: "\n"))
        let sorted = growths.sorted()
        let median = (sorted[sorted.count / 2 - 1] + sorted[sorted.count / 2]) / 2
        XCTAssertLessThan(median, 1.0, "a sensible active year does not double net worth (median growth \(median)): " + lines.joined(separator: "; "))
    }

    func testTheBankWarnsBeforeTheGraceAndInEveryGraceWeek() throws {
        for country in ["NO", "LT"] {
            var e = try start(country, seed: 1).0
            let id = e.state.companies[0].id
            apply(.priceFarAboveMarket, &e, id)
            let r = play(&e, answering: false)
            XCTAssertNotNil(r.bustWeek, country)
            let bank = e.state.messages.filter { $0.from == "Bank" }.sorted { $0.id < $1.id }
            let red = bank.firstIndex { $0.title == PlayerDebt.redWarningTitle }
            let grace = bank.firstIndex { $0.title == PlayerDebt.graceTitle }
            XCTAssertNotNil(red, "\(country): a warning while the account is in the red but inside its limit")
            XCTAssertNotNil(grace, country)
            if let red, let grace { XCTAssertLessThan(red, grace, country) }
            let reminders = bank.filter { $0.title.hasPrefix(PlayerDebt.graceReminderPrefix) || $0.title == PlayerDebt.finalWarningTitle }
            XCTAssertGreaterThanOrEqual(reminders.count, Banking.graceWeeks - 1, "\(country): one warning in each further grace week")
        }
    }
}
