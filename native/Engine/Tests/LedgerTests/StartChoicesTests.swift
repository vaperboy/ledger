import XCTest
import Countries
import Finance
import GameCore
@testable import Businesses
@testable import Simulation

final class StartChoicesTests: XCTestCase {
    private static let day = 20_800
    private static let countries = ["NO", "US", "LT"]

    private func newcomer(_ code: String = "NO", seed: Int = 1) throws -> GameEngine {
        try GameEngine.newGame(countryCode: code, playerName: "T", seed: seed, story: .fresh)
    }

    private func kinds(_ ids: [String]) -> Set<String> { Set(ids.compactMap { TradeSupplyBook.rows[$0]?.kind }) }

    private func crowd(players: Int, choose: (Int, [String]) -> String) throws -> (picked: [String: Int], offered: [String: Int], candidates: [String]) {
        let e = try newcomer()
        let candidates = e.startCandidates()
        var counts: [String: CityTradeCount] = [:]
        var picked: [String: Int] = [:], offered: [String: Int] = [:]
        for player in 0..<players {
            if player % 10 == 0 { for id in candidates { counts[id]?.held = 0 } }
            let supply = e.tradeSupply(day: Self.day, counts: counts, tradeIDs: candidates)
            let four = StartChoices.pick(supply, seed: 1000 + player, day: Self.day)
            XCTAssertEqual(four.count, StartChoices.count)
            for id in four {
                offered[id, default: 0] += 1
                counts[id, default: CityTradeCount(open: 0)].held += 1
            }
            let chosen = choose(player, four)
            picked[chosen, default: 0] += 1
            counts[chosen, default: CityTradeCount(open: 0)].open += 1
        }
        return (picked, offered, candidates)
    }

    private func assertBalanced(_ result: (picked: [String: Int], offered: [String: Int], candidates: [String]), players: Int, _ label: String) {
        let spread = result.candidates.map { "\($0) \(result.picked[$0] ?? 0)/\(result.offered[$0] ?? 0)" }.joined(separator: ", ")
        print("SPREAD \(label) picked/offered: \(spread)")
        for id in result.candidates {
            XCTAssertGreaterThan(result.offered[id] ?? 0, 0, "\(label): \(id) was never offered")
            XCTAssertGreaterThan(result.picked[id] ?? 0, 0, "\(label): nobody opened \(id)")
            XCTAssertLessThanOrEqual(result.picked[id] ?? 0, players / 6, "\(label): too many opened \(id). \(spread)")
        }
    }

    func testTwoHundredNewPlayersInOneCityEndInABalancedSpread() throws {
        let any = try crowd(players: 200) { (player: Int, four: [String]) -> String in
            four[Int(HashedRandom.first("choice:\(player)") * Double(four.count))]
        }
        assertBalanced(any, players: 200, "any of the four")
        let first = try crowd(players: 200) { (_: Int, four: [String]) -> String in four[0] }
        assertBalanced(first, players: 200, "always the first")
    }

    func testACrowdedTradeIsOfferedLessThanAShortOne() throws {
        let e = try newcomer()
        let candidates = e.startCandidates()
        let room = try XCTUnwrap(e.tradeSupply(day: Self.day, tradeIDs: ["cafe"]).first).capacity
        let counts: [String: CityTradeCount] = ["cafe": CityTradeCount(open: room * 2)]
        let supply = e.tradeSupply(day: Self.day, counts: counts, tradeIDs: candidates)
        let offered = (0..<300).filter { StartChoices.pick(supply, seed: $0, day: Self.day).contains("cafe") }.count
        XCTAssertLessThan(offered, 3)
    }

    func testTheFourAreOfDifferentKindsAndNoneIsExpensive() throws {
        for code in Self.countries {
            for seed in 1...20 {
                let e = try newcomer(code, seed: seed)
                let four = e.startChoices(day: Self.day)
                XCTAssertEqual(four.count, 4, code)
                XCTAssertEqual(kinds(four).count, 4, "\(code): \(four)")
                for id in four { XCTAssertLessThanOrEqual(try XCTUnwrap(e.data.catalog[id]).openingCost, 100_000, id) }
            }
        }
    }

    func testEveryPossibleStarterCanBeAffordedAndFounded() throws {
        for code in Self.countries {
            let e = try newcomer(code)
            let candidates = e.startCandidates()
            XCTAssertGreaterThanOrEqual(kinds(candidates).count, 8, "\(code): \(candidates)")
            for id in candidates {
                var trial = e
                let size = try XCTUnwrap(trial.data.catalog[id].map { trial.affordableStartSize(tradeID: id, cityID: trial.openCityID) ?? CompanySetup.recommendedSize($0, city: TradeSupplyBook.openCity(trial.homeCountry)) })
                let result = trial.startCompanyChoosingPremises(tradeID: id, cityID: trial.openCityID, size: size, name: nil, pick: nil,
                                                                choices: trial.suggestedChoices(tradeID: id, cityID: trial.openCityID, size: size))
                guard case .success(let out) = result else { XCTFail("\(code) \(id): \(result)"); continue }
                XCTAssertEqual(trial.state.company(out.companyID)?.status, .open, "\(code) \(id)")
                XCTAssertGreaterThanOrEqual(trial.state.cash, 0, "\(code) \(id)")
            }
        }
    }

    func testEveryPossibleStarterSurvivesThirtyDaysOnTheDefaults() throws {
        for code in Self.countries {
            for id in try newcomer(code).startCandidates() {
                for seed in 1...3 {
                    var e = try GameEngine.newTestGame(countryCode: code, playerName: "T", seed: seed, story: .fresh, tradeID: id, companyName: "Test Co")
                    for _ in 0..<30 { _ = e.nextDay() }
                    XCTAssertFalse(e.state.isGameOver, "\(code) \(id) seed \(seed)")
                    XCTAssertEqual(e.state.companies.first?.status, .open, "\(code) \(id) seed \(seed)")
                    XCTAssertGreaterThan(e.netWorth.total, 0, "\(code) \(id) seed \(seed)")
                }
            }
        }
    }

    func testEveryOfferedTradeOpensOnDayOneWithOnlyTheSavingsInEveryCountry() throws {
        for country in GameEngine.countriesBySize() {
            for seed in 1...1 {
                let fresh = try newcomer(country.code, seed: seed)
                let four = fresh.startChoices(day: Self.day)
                XCTAssertFalse(four.isEmpty, "\(country.code): a new player is offered nothing")
                let savings: Double = fresh.state.cash
                for id in four {
                    var trial = fresh
                    let trade = try XCTUnwrap(trial.data.catalog[id])
                    let size = trial.affordableStartSize(tradeID: id, cityID: trial.openCityID)
                        ?? CompanySetup.recommendedSize(trade, city: TradeSupplyBook.openCity(trial.homeCountry))
                    let choices = trial.suggestedChoices(tradeID: id, cityID: trial.openCityID, size: size)
                    let plan = try XCTUnwrap(trial.newCompanyPlan(tradeID: id, cityID: trial.openCityID, size: size, choices: choices, withAlternatives: false))
                    let quote = try XCTUnwrap(plan.firstRun, "\(country.code) \(id): the bank quotes no first opening")
                    XCTAssertNil(quote.refusal, "\(country.code) \(id)")
                    XCTAssertLessThanOrEqual(quote.loan, quote.loanCap, "\(country.code) \(id)")
                    let result = trial.startCompanyChoosingPremises(tradeID: id, cityID: trial.openCityID, size: size, name: nil, pick: nil, choices: choices)
                    guard case .success(let out) = result else { XCTFail("\(country.code) \(id) with \(savings): \(result)"); continue }
                    XCTAssertEqual(trial.state.company(out.companyID)?.status, .open, "\(country.code) \(id)")
                    XCTAssertGreaterThanOrEqual(trial.state.cash, 0, "\(country.code) \(id)")
                }
            }
        }
    }

    func testTheFourStayForTheDayWhateverTheServerSaysLater() throws {
        var e = try newcomer()
        let first = e.holdStartChoices(day: Self.day)
        XCTAssertEqual(first.count, 4)
        let changed = Dictionary(uniqueKeysWithValues: first.map { ($0, CityTradeCount(open: 5000, held: 40)) })
        XCTAssertEqual(e.startChoices(day: Self.day, counts: changed), first)
        XCTAssertEqual(e.holdStartChoices(day: Self.day, counts: changed), first)
        XCTAssertEqual(try newcomer().startChoices(day: Self.day), first)
    }

    func testTheFourChangeFromDayToDayAndBetweenPlayers() throws {
        var e = try newcomer()
        var days: Set<[String]> = []
        for d in 0..<14 {
            let four = e.holdStartChoices(day: Self.day + d)
            XCTAssertEqual(e.storedStartChoices(day: Self.day + d), four)
            days.insert(four.sorted())
        }
        XCTAssertGreaterThanOrEqual(days.count, 10)
        let players = Set(try (1...30).map { try newcomer(seed: $0).startChoices(day: Self.day).sorted() })
        XCTAssertGreaterThanOrEqual(players.count, 20)
    }

    func testWithoutTheServerTheSaveStillGivesFour() throws {
        let e = try newcomer()
        XCTAssertEqual(e.startChoices(day: Self.day, counts: nil).count, 4)
        XCTAssertTrue(e.isFirstFounding)
    }

    func testEveryStartableTradeReportsItsShortageInTheLargestCity() throws {
        for code in Self.countries {
            let e = try newcomer(code)
            let largest = try XCTUnwrap(e.homeCountry.cities.max { $0.population < $1.population })
            XCTAssertEqual(e.openCityID, largest.id)
            let supply = e.tradeSupply(day: Self.day)
            XCTAssertEqual(Set(supply.map { $0.tradeID }), Set(e.data.catalog.all.filter { SpecialFamilies.isStartable($0) }.map { $0.id }))
            for s in supply {
                XCTAssertGreaterThanOrEqual(s.open, 1, s.tradeID)
                XCTAssertTrue(s.reason.hasPrefix("1 \(s.noun) for every "), s.reason)
                XCTAssertTrue(s.reason.hasSuffix(" people"), s.reason)
            }
            XCTAssertNotEqual(supply.map { $0.open }, e.tradeSupply(day: Self.day + 1).map { $0.open })
        }
    }

    func testRealBusinessesAreAddedToTheCount() throws {
        let e = try newcomer()
        let none = try XCTUnwrap(e.tradeSupply(day: Self.day, counts: [:], tradeIDs: ["cafe"]).first)
        let many = try XCTUnwrap(e.tradeSupply(day: Self.day, counts: ["cafe": CityTradeCount(open: 120, held: 8)], tradeIDs: ["cafe"]).first)
        XCTAssertEqual(many.open, none.open + 120)
        XCTAssertEqual(many.held, 2)
        XCTAssertEqual(e.tradeID(named: try XCTUnwrap(e.data.catalog["cafe"]).name.lowercased()), "cafe")
    }

    func testASecondCompanyIsNotAFirstFounding() throws {
        let e = try GameEngine.newTestGame(countryCode: "NO", playerName: "T", seed: 3, story: .fresh, tradeID: "cafe", companyName: "Test Co")
        XCTAssertFalse(e.isFirstFounding)
    }

    func testComputerPlayersOpenWhereTheCityIsShort() throws {
        let base = try GameEngine.newTestGame(countryCode: "NO", playerName: "T", seed: 5, story: .fresh, tradeID: "cafe", companyName: "Test Co")
        let co = try XCTUnwrap(base.state.companies.first)
        let bd = try XCTUnwrap(base.data.catalog[co.type])
        let key = co.type + "|" + co.cityID
        let country = base.homeCountry
        let city = try XCTUnwrap(country.city(co.cityID))
        let carried = CityMarket.expectedRivals(trade: bd, country: country, city: city, tables: base.data.balance.cityMarket)
        func drifted(from start: Double) -> Double {
            var s = base.state
            var markets = s.rest[StateKey.cityMarkets] ?? .object([:])
            var market = markets[key].isNull ? WorldWeek.newMarket(&s, key: key, co, bd, data: base.data) : markets[key]
            market["n"] = .number(start)
            market["cp"] = .null
            markets[key] = market
            s.rest[StateKey.cityMarkets] = markets
            for _ in 0..<400 {
                s.week += 1
                WorldWeek.competitors(&s, data: base.data)
            }
            return s.rest[StateKey.cityMarkets]?[key]["n"].double ?? 0
        }
        XCTAssertGreaterThan(drifted(from: 1), 1)
        XCTAssertLessThan(drifted(from: min(10, carried + 4)), min(10, carried + 4))
    }
}
