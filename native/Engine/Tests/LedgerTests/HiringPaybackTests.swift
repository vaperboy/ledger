import XCTest
import GameCore
import Finance
@testable import Businesses
@testable import Simulation

final class HiringPaybackTests: XCTestCase {
    static let pinnedNextID = 1_200_000
    private let weeks = 26
    private let turnedAway = 1.6
    private let paybackWeeks = 4...16

    private func money(_ e: GameEngine) -> Double { e.netWorth.total - e.netWorth.companies + e.state.companies.reduce(0) { $0 + CompanyFigures.assets($1, in: e.state) - CompanyFigures.billsOwed($1, bills: e.state.bills) } }

    private func run(trade: String, country: String, seed: Int, hires: Bool) throws -> (money: Double, staff: Int, weekly: [Double], hiredWeek: Int?) {
        var weekly: [Double] = []
        var hiredWeek: Int? = nil
        var e = try GameEngine.newTestGame(countryCode: country, playerName: "Sim", seed: seed, story: .fresh, tradeID: trade, companyName: "Sim", tutorial: false)
        e.update { s, _, _ in s.nextID = HiringPaybackTests.pinnedNextID }
        let startStaff = e.state.staff(ofBusiness: e.state.companies.first?.id ?? 0).count
        var tending = ShopTending(levers: hires ? "h" : "")
        tending.staffCap = startStaff + 1
        for day in 0..<(weeks * 7) {
            if day % 7 == 0 {
                ShopTending.pinDemand(&e, share: turnedAway)
                if day > 0 { tending.week(&e) }
            }
            e.ensureDayCard()
            if let card = e.pendingDecision, !card.options.isEmpty { e.deferDecision(messageID: card.id) }
            if e.dayOffer != nil { e.answerDayOffer(take: false) }
            let r = e.nextDay()
            if day % 7 == 6 {
                weekly.append(money(e))
                if hiredWeek == nil, (e.state.staff(ofBusiness: e.state.companies.first?.id ?? 0).count) > startStaff { hiredWeek = day / 7 }
            }
            if r.gameOver || e.state.isGameOver { break }
        }
        return (money(e), e.state.staff(ofBusiness: e.state.companies.first?.id ?? 0).count, weekly, hiredWeek)
    }

    private func payback(_ hired: [Double], _ alone: [Double], from week: Int) -> Int? {
        var behind = false
        for w in week..<min(hired.count, alone.count) {
            if hired[w] < alone[w] { behind = true } else if behind { return w - week }
        }
        return behind ? nil : 0
    }

    func testAFullShopThatHiresBeatsOneThatDoesNot() throws {
        let trades = (ProcessInfo.processInfo.environment["LEDGER_HIRE_TRADES"] ?? "cafe,foodtruck,barber,photo,handy,carclean,webdev,boutique").split(separator: ",").map(String.init)
        for trade in trades {
            var gains: [Double] = []
            var paybacks: [Int] = []
            var lines: [String] = []
            for country in ["UK", "US", "NO"] {
                for seed in 1...2 {
                    let alone = try run(trade: trade, country: country, seed: seed, hires: false)
                    let hired = try run(trade: trade, country: country, seed: seed, hires: true)
                    XCTAssertGreaterThan(hired.staff, alone.staff, "\(trade) \(country) seed \(seed): the full shop never hired")
                    let pay = hired.hiredWeek.flatMap { payback(hired.weekly, alone.weekly, from: $0) }
                    if let pay { paybacks.append(pay) }
                    gains.append(hired.money - alone.money)
                    lines.append("\(trade) \(country) seed \(seed): \(Int(hired.money - alone.money)) payback \(pay.map(String.init) ?? "never")")
                }
            }
            print("HIRING " + lines.joined(separator: "; "))
            XCTAssertGreaterThanOrEqual(gains.filter { $0 > 0 }.count, gains.count - 1, "\(trade): hiring lost money in a shop turning customers away: " + lines.joined(separator: "; "))
            XCTAssertGreaterThan(gains.sorted()[gains.count / 2], 0, "\(trade): " + lines.joined(separator: "; "))
            XCTAssertGreaterThanOrEqual(paybacks.count, gains.count - 1, "\(trade): " + lines.joined(separator: "; "))
            XCTAssertTrue(paybackWeeks.contains(paybacks.sorted()[paybacks.count / 2]), "\(trade): a hire pays back in \(paybackWeeks.lowerBound) to \(paybackWeeks.upperBound) weeks: " + lines.joined(separator: "; "))
        }
    }
}
