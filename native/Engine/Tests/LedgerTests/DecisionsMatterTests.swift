import XCTest
import Foundation
@testable import Businesses
@testable import Simulation

final class DecisionsMatterTests: XCTestCase {
    private static let seeds = (0..<8).map { 101 + $0 * 7 }
    private static let sample = ["cafe", "barber", "bikeshop"]

    private func chosenTrades() throws -> [Trade] {
        let all = try DecisionsProbe.trades()
        if DecisionsProbe.environment["LEDGER_DECISIONS"] == "full" { return all }
        return all.filter { Self.sample.contains($0.id) }
    }

    func testEverySeedPlaysADifferentGame() throws {
        for bd in try chosenTrades() {
            let first = try DecisionsProbe.play(bd, seed: Self.seeds[0], Choices(), days: 26 * 7)
            let second = try DecisionsProbe.play(bd, seed: Self.seeds[1], Choices(), days: 26 * 7)
            let same = zip(first.days, second.days).filter { $0 == $1 }.count
            XCTAssertFalse(first.days.isEmpty, bd.id)
            XCTAssertLessThan(same, first.days.count / 4, "\(bd.id): two seeds play the same on \(same) of \(first.days.count) days")
        }
    }

    func testNoCoreDecisionIsDeadAndNoneHasOneAnswerEverywhere() throws {
        let trades = try chosenTrades()
        var winners: [Lever: [String?]] = [:]
        for bd in trades {
            var cache: [String: Run] = [:]
            for lever in Lever.core {
                if lever == .location && !DecisionsProbe.walkIn(bd) { continue }
                guard let r = try DecisionsProbe.measure(bd, lever: lever, seeds: Self.seeds, cache: &cache) else { continue }
                XCTAssertNotEqual(r.verdict, .dead, DecisionsProbe.line(r))
                winners[lever, default: []].append(r.winsEverySeed.map { r.labels[$0] })
            }
        }
        for (lever, list) in winners where list.count > 1 {
            XCTAssertFalse(list.allSatisfy { $0 != nil && $0 == list[0] }, "\(lever.rawValue): \(list[0] ?? "") is best in every trade and every seed")
        }
    }

    private func meanProfit(_ bd: Trade, _ choices: Choices) throws -> Double {
        LeverResult.mean(try Self.seeds.map { try DecisionsProbe.play(bd, seed: $0, choices).profit })
    }

    func testPremiumAtAPremiumPriceSuitsThePrimeSpotAndNotThePoorOne() throws {
        let bd = try XCTUnwrap(DecisionsProbe.trades().first { $0.id == "barber" })
        let knob = try XCTUnwrap(DecisionsProbe.qualityKnob(bd))
        let ladder = DecisionsProbe.ladder(knob)
        func choices(premium: Bool, prime: Bool) -> Choices {
            var c = Choices()
            c.knob = premium ? ladder.last : ladder.first
            c.price = premium ? 1.25 : 0.8
            c.location = prime ? 2 : 0
            return c
        }
        let premiumPrime = try meanProfit(bd, choices(premium: true, prime: true)), cheapPrime = try meanProfit(bd, choices(premium: false, prime: true))
        let premiumPoor = try meanProfit(bd, choices(premium: true, prime: false)), cheapPoor = try meanProfit(bd, choices(premium: false, prime: false))
        XCTAssertGreaterThan(premiumPrime - cheapPrime, premiumPoor - cheapPoor, "premium gains more from a prime spot than cheap does")
    }

    func testRivalsNextDoorChangeWhatAPriceEarns() throws {
        let bd = try XCTUnwrap(DecisionsProbe.trades().first { $0.id == "cafe" })
        func gainFromHighPrice(rivals: Int, rivalPrice: Double) throws -> Double {
            var high = Choices(), fair = Choices()
            high.price = 1.25
            high.rivals = rivals; fair.rivals = rivals
            high.rivalPrice = rivalPrice; fair.rivalPrice = rivalPrice
            return try meanProfit(bd, high) - meanProfit(bd, fair)
        }
        let alone = try gainFromHighPrice(rivals: 0, rivalPrice: 1)
        let crowded = try gainFromHighPrice(rivals: 8, rivalPrice: 0.85)
        XCTAssertGreaterThan(alone, crowded, "a high price pays better with no rivals than beside eight cheap ones")
    }

    func testAJobIsPricedAtThePriceTheOwnerSets() throws {
        let bd = try XCTUnwrap(DecisionsProbe.trades().first { $0.id == "electrician" })
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 101)
        let id = DecisionsProbe.found(&e, bd, Choices())
        func hourValue(_ price: Double) throws -> Double {
            var choice = Choices()
            choice.price = price
            var value = 0.0
            e.update { s, data, _ in
                DecisionsProbe.prices(&s, id, bd, choice, data: data)
                if let co = s.company(id) { value = ProjectModel.hourValue(co, bd, World(state: s, data: data)) }
            }
            return value
        }
        let fair = try hourValue(1)
        XCTAssertGreaterThan(fair, 0)
        XCTAssertEqual(try hourValue(1.25) / fair, 1.25, accuracy: 0.001)
    }

    func testUnderpaidStaffGetLessDone() {
        XCTAssertEqual(StaffRoutine.morale(gap: 0), 1)
        XCTAssertLessThan(StaffRoutine.morale(gap: 0.15), 0.92)
        XCTAssertEqual(StaffRoutine.morale(gap: -0.15), 1)
    }

    func testPrintDecisionTable() throws {
        guard let out = DecisionsProbe.environment["LEDGER_DECISIONS_OUT"] else { return }
        let only = DecisionsProbe.environment["LEDGER_TRADES"]?.split(separator: ",").map(String.init)
        let levers = DecisionsProbe.environment["LEDGER_LEVERS"]?.split(separator: ",").compactMap { Lever(rawValue: String($0)) } ?? Lever.allCases
        let seeds = (0..<(Int(DecisionsProbe.environment["LEDGER_SEEDS"] ?? "") ?? 8)).map { 101 + $0 * 7 }
        FileManager.default.createFile(atPath: out, contents: nil)
        let file = try XCTUnwrap(FileHandle(forWritingAtPath: out))
        for bd in try DecisionsProbe.trades() where only?.contains(bd.id) ?? true {
            var cache: [String: Run] = [:]
            for lever in levers {
                guard let r = try DecisionsProbe.measure(bd, lever: lever, seeds: seeds, cache: &cache) else { continue }
                file.write((DecisionsProbe.line(r) + "\n").data(using: .utf8)!)
            }
        }
        try file.close()
    }
}
