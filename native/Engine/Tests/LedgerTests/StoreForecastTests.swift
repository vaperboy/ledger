import XCTest
import GameCore
import Countries
import Finance
@testable import Businesses
import Simulation

final class StoreForecastTests: XCTestCase {
    private func running(_ trade: String, seed: Int, known: Double? = nil) throws -> (GameEngine, Int) {
        var e = try ScenarioTests.engine(seed: seed)
        let id = ScenarioTests.start(&e, trade)
        e.update { s, _, _ in PlayerLevel.award(&s, PlayerLevel.threshold(LevelGates.level(.chain))) }
        let bd = try XCTUnwrap(e.data.catalog[trade])
        for spec in bd.standardStaff {
            let have = e.state.staff(ofBusiness: id).filter { $0.role == spec.role }.count
            for _ in have..<max(have, Int(max(1, spec.count.rounded()))) { ScenarioTests.hire(&e, id, role: spec.role) }
        }
        if let known {
            e.update { s, _, _ in
                guard let i = s.companyIndex(id) else { return }
                s.companies[i].openedWeek = s.week - 200
                s.companies[i].awareness = known
                s.companies[i].reputation = 70
            }
        }
        play(&e, id, weeks: known == nil ? 30 : 4, team: roles(e, id))
        return (e, id)
    }

    private func roles(_ e: GameEngine, _ id: Int) -> [String: Int] {
        e.state.staff(ofBusiness: id).reduce(into: [:]) { $0[$1.role, default: 0] += 1 }
    }

    private func play(_ e: inout GameEngine, _ id: Int, weeks: Int, team: [String: Int]) {
        let menu = Set(e.salesItems(companyID: id).map { $0.id })
        for _ in 0..<weeks {
            let have = roles(e, id)
            for (role, want) in team.sorted(by: { $0.key < $1.key }) where have[role, default: 0] < want {
                for _ in have[role, default: 0]..<want { ScenarioTests.hire(&e, id, role: role) }
            }
            for item in menu.subtracting(e.salesItems(companyID: id).map { $0.id }).sorted() { _ = e.setItemOffered(companyID: id, itemID: item, on: true) }
            e.update { s, _, _ in OwnerAttention.stamp(&s, companyID: id) }
            ScenarioTests.play(&e, days: 7)
        }
    }

    private func sites(_ e: GameEngine, _ id: Int) -> [StorePlans.Site] {
        let ranked = e.storeSites(companyID: id).sorted { ($0.customersPerDay, $0.id) < ($1.customersPerDay, $1.id) }
        return ranked.isEmpty ? [] : [ranked[ranked.count / 2], ranked[ranked.count - 1]]
    }

    private func real(_ start: GameEngine, _ id: Int, _ site: StorePlans.Site, weeks: Int) throws -> Double {
        var with = start, without = start
        XCTAssertEqual(with.openStore(companyID: id, site: site, choices: StorePlans.Choices()), .ok)
        play(&with, id, weeks: weeks, team: roles(with, id))
        play(&without, id, weeks: weeks, team: roles(without, id))
        return with.state.cash - without.state.cash
    }

    func testTheForecastStaysWithinTheBandOfTheRealYear() throws {
        let cases: [(trade: String, seed: Int, known: Double?)] = [("cafe", 1, nil), ("cafe", 2, 60), ("bakery", 3, nil), ("bakery", 5, 60), ("barber", 4, nil), ("barber", 6, 60), ("kiosk", 7, 60)]
        for (trade, seed, known) in cases {
            let (e, id) = try running(trade, seed: seed, known: known)
            for site in sites(e, id) {
                let forecast = try XCTUnwrap(e.storeForecast(companyID: id, site: site, choices: StorePlans.Choices()))
                let prep = try XCTUnwrap(e.storePreparation(companyID: id, site: site, pace: .standard))
                let yearCost = forecast.paidToOpen + 12 * (site.terms.monthlyRent + prep.monthlyWages + prep.monthlyOverhead)
                let real = try real(e, id, site, weeks: 52)
                let low = forecast.balance(.bad, month: 12), usual = forecast.balance(.normal, month: 12), high = forecast.balance(.good, month: 12)
                print("FORECAST \(trade) seed=\(seed) known=\(known ?? 0) \(site.id) paid=\(Int(forecast.paidToOpen)) low=\(Int(low)) usual=\(Int(usual)) high=\(Int(high)) real=\(Int(real)) off=\((real - usual) / yearCost)")
                XCTAssertEqual(usual, real, accuracy: yearCost * StoreForecastTests.band, "\(trade) \(seed) \(site.id)")
            }
        }
    }

    static let band = 0.25

    func testTheBadYearCoversAnUnluckyRealYear() throws {
        let (e, id) = try running("kiosk", seed: 7, known: 60)
        for site in sites(e, id) {
            let forecast = try XCTUnwrap(e.storeForecast(companyID: id, site: site, choices: StorePlans.Choices()))
            XCTAssertLessThanOrEqual(forecast.balance(.bad, month: 12), try real(e, id, site, weeks: 52), site.id)
        }
    }

    func testTheSameChoiceGivesTheSameForecastAndChangesNothing() throws {
        let (e, id) = try running("cafe", seed: 1)
        let site = try XCTUnwrap(sites(e, id).last)
        let cash = e.state.cash
        let a = try XCTUnwrap(e.storeForecast(companyID: id, site: site, choices: StorePlans.Choices()))
        XCTAssertEqual(a, e.storeForecast(companyID: id, site: site, choices: StorePlans.Choices()))
        XCTAssertEqual(e.state.cash, cash)
        XCTAssertEqual(a.money[.normal]?.count, StoreForecast.months + 1)
        XCTAssertEqual(a.balance(.normal, month: 0), -a.paidToOpen, accuracy: 0.01)
        for m in 2...StoreForecast.months {
            XCTAssertLessThanOrEqual(a.balance(.bad, month: m), a.balance(.normal, month: m) + 0.01)
            XCTAssertLessThanOrEqual(a.balance(.normal, month: m), a.balance(.good, month: m) + 0.01)
        }
    }

    func testPaidToOpenAndTheOpeningWeekAreTheRealOnes() throws {
        var (e, id) = try running("cafe", seed: 1)
        let site = try XCTUnwrap(sites(e, id).last)
        let forecast = try XCTUnwrap(e.storeForecast(companyID: id, site: site, choices: StorePlans.Choices()))
        let prep = try XCTUnwrap(e.storePreparation(companyID: id, site: site, pace: .standard))
        XCTAssertEqual(forecast.fitOutWeeks, prep.fitOutWeeks)
        let cash = e.state.cash
        XCTAssertEqual(e.openStore(companyID: id, site: site, choices: StorePlans.Choices()), .ok)
        XCTAssertEqual(cash - e.state.cash, forecast.paidToOpen, accuracy: forecast.paidToOpen * 0.02)
    }

    func testAStoreWithoutATeamNeverPaysBack() throws {
        let (e, id) = try running("cafe", seed: 1)
        let site = try XCTUnwrap(sites(e, id).last)
        let empty = try XCTUnwrap(e.storeForecast(companyID: id, site: site, choices: StorePlans.Choices(hireTeam: false)))
        XCTAssertNil(empty.monthsToMoneyBack(.good))
        XCTAssertLessThan(empty.balance(.normal, month: 12), empty.balance(.normal, month: 1))
    }


    func testTheSharedEconomyStillGivesABadANormalAndAGoodYear() throws {
        var (e, id) = try running("cafe", seed: 1)
        let code = try XCTUnwrap(e.state.company(id)).countryCode
        e.update { s, _, _ in s.rest[SharedEconomy.key] = .object([code: .object(["demand": .number(1)])]) }
        let site = try XCTUnwrap(sites(e, id).last)
        let forecast = try XCTUnwrap(e.storeForecast(companyID: id, site: site, choices: StorePlans.Choices()))
        XCTAssertLessThan(forecast.balance(.bad, month: 12), forecast.balance(.normal, month: 12))
        XCTAssertLessThan(forecast.balance(.normal, month: 12), forecast.balance(.good, month: 12))
    }
}
