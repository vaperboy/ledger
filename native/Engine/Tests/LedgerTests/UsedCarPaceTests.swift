import XCTest
import GameCore
import Countries
import Finance
import Businesses
@testable import Simulation
@testable import Businesses

final class UsedCarPaceTests: XCTestCase {
    private let seeds = Array(1...8)
    private let weeks = 12
    private let targetRange = 14...30

    private func carsSold(seed: Int, markup: Double) throws -> Int {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: seed)
        e.update { s, _, _ in Ledger.move(&s, 2_000_000_000, why: "Test funds") }
        guard case .success(let id) = e.startCompany(tradeID: "usedcar", cityID: e.state.player.cityID) else { throw SetupFailure("no company") }
        _ = e.quickSetup(companyID: id)
        _ = e.openCompany(companyID: id)
        e.update { s, _, _ in if let i = s.companyIndex(id) { s.companies[i].status = .open } }
        _ = e.setUsedCarMarkup(companyID: id, percent: markup)
        for week in 0..<weeks {
            e.update { s, _, _ in
                guard let i = s.companyIndex(id) else { return }
                var n = 0
                while UsedCarDealer.lot(s, s.companies[i]).free > 0 && n < 20 {
                    let fair = 180_000 + Double((week * 3 + n) % 6) * 25_000
                    _ = UsedCarDealer.addStock(&s, companyIndex: i, car: UsedCarDealer.YardCar(title: "Used car \(week)-\(n)", family: "car", fair: fair, wear: 0.3, visibleWear: 0.3, kilometres: 60_000), price: fair * 0.9)
                    n += 1
                }
            }
            e.playDaysAttended(7)
        }
        return e.usedCarSales(companyID: id).count
    }

    private func median(_ values: [Int]) -> Double {
        let sorted = values.sorted()
        return Double(sorted[sorted.count / 2 - 1] + sorted[sorted.count / 2]) / 2
    }

    func testANewYardWithFairPricesSellsSeveralCarsAMonth() throws {
        let sold = try seeds.map { try carsSold(seed: $0, markup: UsedCarDealer.defaultMarkup) }
        XCTAssertTrue(targetRange.contains(Int(median(sold))), "cars sold in the first \(weeks) weeks across seeds: \(sold)")
    }

    func testOverpricedStockSellsLess() throws {
        let fair = try seeds.map { try carsSold(seed: $0, markup: UsedCarDealer.defaultMarkup) }
        let dear = try seeds.map { try carsSold(seed: $0, markup: 45) }
        XCTAssertLessThan(median(dear), median(fair) * 0.6, "fair \(fair) vs overpriced \(dear)")
    }
}
