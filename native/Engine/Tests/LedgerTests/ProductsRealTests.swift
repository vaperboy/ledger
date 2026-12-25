import XCTest
import GameCore
import Countries
import Finance
@testable import Businesses
import Simulation

final class ProductsRealTests: XCTestCase {
    func found(_ trade: String, setup: Bool = true, seed: Int = 7) throws -> (GameEngine, Int) {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: seed)
        e.update { s, _, _ in Ledger.move(&s, 60_000_000, why: "Test funds") }
        guard case .success(let id) = e.startCompany(tradeID: trade, cityID: e.state.player.cityID) else { throw SetupFailure("could not start \(trade)") }
        if setup { e.update { s, d, _ in _ = CompanySetup.quickSetup(&s, companyID: id, data: d) } }
        for _ in 0..<7 { _ = e.nextDay() }
        return (e, id)
    }

    func listedNames(_ e: GameEngine, _ id: Int) -> [String] { e.salesItems(companyID: id).map(\.name) }

    func testNewBusinessOffersOnlyItsCoreProduct() throws {
        for trade in ["cafe", "barber", "cons", "kiosk", "gym", "taxi", "restaurant", "electrician"] {
            let (e, id) = try found(trade)
            XCTAssertEqual(e.salesItems(companyID: id).count, 1, "\(trade): \(listedNames(e, id))")
        }
    }

    func testQuickSetupDoesNotSwitchEverythingOn() throws {
        let (e, id) = try found("cafe")
        let choices = e.salesItemChoices(companyID: id)
        XCTAssertGreaterThan(choices.count, 1)
        XCTAssertEqual(choices.filter(\.isOffered).count, 1)
    }

    func testGrowingDoesNotAddProducts() throws {
        var (e, id) = try found("cafe")
        for _ in 0..<70 { _ = e.nextDay() }
        XCTAssertEqual(e.salesItems(companyID: id).count, 1)
    }

    func testBlockedWithoutEquipmentAndStaff() throws {
        var (e, id) = try found("cafe")
        e.update { s, d, _ in
            guard let i = s.companyIndex(id) else { return }
            s[staffAt: i] = s.staff(of: s.companies[i]).filter { $0.role != "cook" }
        }
        let lunch = try XCTUnwrap(e.salesItemChoices(companyID: id).first { $0.name.lowercased().contains("lunch") })
        let r = e.setItemOffered(companyID: id, itemID: lunch.id, on: true)
        XCTAssertTrue(r.isRefused)
        XCTAssertTrue((r.reason ?? "").contains("Needs"), (r.reason ?? ""))
        XCTAssertTrue((r.reason ?? "").contains("cook"), (r.reason ?? ""))
        XCTAssertEqual(e.salesItems(companyID: id).count, 1)
    }

    func testAllowedOnceTheRequirementIsMet() throws {
        var (e, id) = try found("cafe")
        e.update { s, _, _ in
            guard let i = s.companyIndex(id) else { return }
            var team = s.staff(of: s.companies[i]).filter { $0.role != "cook" }
            team.append(StaffMember(raw: ["id": .number(99001), "role": .string("cook")]))
            s[staffAt: i] = team
        }
        let lunch = try XCTUnwrap(e.salesItemChoices(companyID: id).first { $0.name.lowercased().contains("lunch") })
        let need = ProductNeeds.need(trade: "cafe", itemName: lunch.name)
        XCTAssertEqual(need.equipment, ["oven"])
        XCTAssertEqual(need.roles, ["cook"])
        let r = e.setItemOffered(companyID: id, itemID: lunch.id, on: true)
        XCTAssertFalse(r.isRefused, (r.reason ?? ""))
        XCTAssertEqual(e.salesItems(companyID: id).count, 2)
    }

    func testTeamSizeLimitsHowManyProducts() throws {
        var (e, id) = try found("cons")
        var turnedOn = 0
        for c in e.salesItemChoices(companyID: id) where !c.isOffered {
            if !e.setItemOffered(companyID: id, itemID: c.id, on: true).isRefused { turnedOn += 1 }
        }
        let staff = e.state.staff(of: try XCTUnwrap(e.state.company(id))).count
        XCTAssertEqual(e.salesItems(companyID: id).count, 1 + ProductNeeds.perStaff * max(1, staff))
        XCTAssertEqual(turnedOn, ProductNeeds.perStaff * max(1, staff))
    }

    func testRunningMoreProductsSpreadsCapacity() throws {
        var (e, id) = try found("cafe")
        let co = try XCTUnwrap(e.state.company(id)), bd = try XCTUnwrap(e.data.catalog["cafe"])
        XCTAssertEqual(ProductNeeds.spreadFactor(co, bd), 1)
        for c in e.salesItemChoices(companyID: id) where !c.isOffered { _ = e.setItemOffered(companyID: id, itemID: c.id, on: true) }
        let more = try XCTUnwrap(e.state.company(id))
        XCTAssertLessThan(ProductNeeds.spreadFactor(more, bd), 1)
        XCTAssertGreaterThanOrEqual(ProductNeeds.spreadFactor(more, bd), 0.7)
    }

    func testEveryRuleNamesRealEquipmentAndRoles() throws {
        let e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 1)
        for (id, bd) in e.data.catalog.trades {
            for rule in ProductNeeds.table.rules[id] ?? [] {
                for q in rule.equipment { XCTAssertTrue(bd.allEquipment.contains { $0.id == q }, "\(id): equipment \(q)") }
                for r in rule.roles { XCTAssertTrue(bd.standardStaff.contains { $0.role == r }, "\(id): role \(r)") }
            }
        }
    }

    func testTopSellersCountEveryDay() throws {
        var (e, id) = try found("cafe")
        for c in e.salesItemChoices(companyID: id) where !c.isOffered { _ = e.setItemOffered(companyID: id, itemID: c.id, on: true) }
        var seen: [Double] = []
        for _ in 0..<5 {
            _ = e.nextDay()
            seen.append(e.topSellers(companyID: id, limit: 10).reduce(0) { $0 + $1.recentUnits })
        }
        XCTAssertGreaterThan(seen.last ?? 0, 0)
        XCTAssertNotEqual(seen.first, seen.last)
        let top = e.topSellers(companyID: id, limit: 10)
        XCTAssertEqual(top.map(\.recentRevenue), top.map(\.recentRevenue).sorted(by: >))
    }

    func testSalesWindowIsSevenDays() throws {
        var (e, id) = try found("cafe")
        for _ in 0..<20 { _ = e.nextDay() }
        let co = try XCTUnwrap(e.state.company(id))
        XCTAssertLessThanOrEqual(co.value(SalesItems.dayKey).array.count, SalesItems.dayWindow)
    }

    func testItemSalesAddUpToTheCompanyDaysAndNeverShowZeroWhileSelling() throws {
        for trade in ["cafe", "barber", "cons"] {
            var (e, id) = try found(trade)
            for c in e.salesItemChoices(companyID: id) where !c.isOffered { _ = e.setItemOffered(companyID: id, itemID: c.id, on: true) }
            for _ in 0..<10 { _ = e.nextDay() }
            let co = try XCTUnwrap(e.state.company(id))
            let rows = co.value(SalesItems.dayKey).array
            XCTAssertGreaterThan(rows.count, 3, trade)
            var checked = 0
            for row in rows {
                let stamp = row["s"].int
                let log = [co.value(CompanyKey.dayLog), co.value(CompanyKey.lastDayLog)].first { !$0["w"].isNull && $0["w"].int == GameCalendar.cycle(companyID: id, week: stamp / 7, day: stamp % 7) }
                guard let log else { continue }
                let actual = log["days"][String(stamp % 7)]["u"].double
                let split = row["i"].object.values.reduce(0.0) { $0 + $1["u"].double }
                XCTAssertEqual(split, actual.rounded(), accuracy: 0.001, "\(trade) day \(stamp)")
                checked += 1
            }
            XCTAssertGreaterThan(checked, 2, trade)
            let top = e.topSellers(companyID: id, limit: 3)
            XCTAssertGreaterThan(top.reduce(0) { $0 + $1.recentRevenue }, 0, trade)
        }
    }

    func testTopSellersNeverZeroWhenLastWeekSoldButNoDailyRecords() throws {
        var (e, id) = try found("barber")
        e.update { s, _, _ in
            guard let i = s.companyIndex(id) else { return }
            s.companies[i].raw[SalesItems.dayKey] = nil
            s.companies[i].raw[SalesItems.soldKey] = nil
            s.companies[i].set("lastW", .object(["units": .number(12), "rev": .number(5300), "cogs": .number(0), "D": .number(12), "cap": .number(20), "util": .number(0.6)]))
        }
        let top = e.topSellers(companyID: id, limit: 3)
        XCTAssertEqual(top.reduce(0) { $0 + $1.recentUnits }, 12)
        XCTAssertGreaterThan(top.reduce(0) { $0 + $1.recentRevenue }, 0)
    }

    func testLosingTheCookStopsHotFoodWithAReason() throws {
        var (e, id) = try found("cafe")
        for _ in 0..<40 where e.state.company(id)?.status != .open { _ = e.nextDay() }
        XCTAssertEqual(e.state.company(id)?.status, .open)
        for _ in 0..<7 { _ = e.nextDay() }
        e.update { s, _, _ in
            guard let i = s.companyIndex(id) else { return }
            var team = s.staff(of: s.companies[i]).filter { $0.role != "cook" }
            team.append(StaffMember(raw: ["id": .number(99002), "role": .string("cook")]))
            s[staffAt: i] = team
        }
        let lunch = try XCTUnwrap(e.salesItemChoices(companyID: id).first { $0.name.lowercased().contains("lunch") })
        XCTAssertFalse(e.setItemOffered(companyID: id, itemID: lunch.id, on: true).isRefused)
        XCTAssertEqual(e.salesItems(companyID: id).count, 2)
        e.update { s, _, _ in
            guard let i = s.companyIndex(id) else { return }
            s[staffAt: i] = s.staff(of: s.companies[i]).filter { $0.role != "cook" }
        }
        _ = e.nextDay()
        XCTAssertEqual(e.salesItems(companyID: id).count, 1)
        let c = try XCTUnwrap(e.salesItemChoices(companyID: id).first { $0.id == lunch.id })
        XCTAssertFalse(c.isOffered)
        XCTAssertTrue(c.reason?.contains("cook") ?? false, c.reason ?? "")
        for _ in 0..<7 { _ = e.nextDay() }
        let sold = e.salesItems(companyID: id).first { $0.id == lunch.id }
        XCTAssertNil(sold)
    }

    func testAProductWhoseEquipmentIsMissingStopsSelling() throws {
        var (e, id) = try found("photo")
        XCTAssertTrue(e.addSalesItem(companyID: id, name: "Drone shoot", isService: true).isRefused)
        e.update { s, d, _ in SalesItems.add(&s, companyID: id, name: "Drone shoot", isService: true, data: d) }
        let drone = try XCTUnwrap(e.salesItemChoices(companyID: id).first { $0.name == "Drone shoot" })
        XCTAssertEqual(e.salesItems(companyID: id).count, 2)
        _ = e.nextDay()
        XCTAssertEqual(e.salesItems(companyID: id).count, 1)
        let c = try XCTUnwrap(e.salesItemChoices(companyID: id).first { $0.id == drone.id })
        XCTAssertFalse(c.isOffered)
        XCTAssertTrue((c.reason ?? "").lowercased().contains("drone"), c.reason ?? "")
    }

    func testTheTeamLimitReasonIsNamed() throws {
        var (e, id) = try found("cons")
        var last: SettingResult = .applied
        for n in 0..<8 where !last.isRefused { last = e.addSalesItem(companyID: id, name: "Extra service \(n)", isService: true) }
        XCTAssertTrue(last.isRefused, "\(last)")
        XCTAssertTrue((last.reason ?? "").contains("Hire one more person"), last.reason ?? "")
    }

    func testAHiredTeamIsPaidFromTheFirstWeek() throws {
        for trade in ["cleaning", "restaurant", "gym"] {
            var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: 7)
            e.update { s, _, _ in Ledger.move(&s, 60_000_000, why: "Test funds") }
            guard case .success(let id) = e.startCompany(tradeID: trade, cityID: e.state.player.cityID, quickSetup: false) else { throw SetupFailure("start \(trade)") }
            e.update { s, d, _ in _ = CompanySetup.quickSetup(&s, companyID: id, data: d) }
            let team = e.state.staff(of: try XCTUnwrap(e.state.company(id))).count
            XCTAssertGreaterThan(team, 0, trade)
            for _ in 0..<14 { _ = e.nextDay() }
            let co = try XCTUnwrap(e.state.company(id))
            let wages = co.activity.month["wages"] ?? 0
            XCTAssertGreaterThan(wages, 0, "\(trade): \(team) people on the payroll book no wages in the first weeks")
        }
    }
}
