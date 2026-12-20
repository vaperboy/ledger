import XCTest
import GameCore
import Countries
import Finance
@testable import Businesses
@testable import Simulation

final class PrivateDealsTests: XCTestCase {
    private let privateClients: Set<String> = ["a couple", "a family", "a birthday group", "a private collector"]

    private func openCompany(_ e: inout GameEngine, _ trade: String) throws -> Int {
        let id = ScenarioTests.start(&e, trade)
        for _ in 0..<70 where e.state.company(id)?.status != .open { ScenarioTests.play(&e, days: 1) }
        guard e.state.company(id)?.status == .open else { throw SetupFailure("the \(trade) did not open") }
        ScenarioTests.play(&e, days: 14)
        e.update { s, _, _ in
            if let i = s.companyIndex(id) {
                s.companies[i].awareness = 100
                s.companies[i].lastWeek = WeekResult(units: 10, revenue: 100, accountRevenue: 0, cogs: 0, demand: 10, capacity: 20, utilization: 0.4, bottleneck: nil)
            }
        }
        return id
    }

    private func pvoMessages(_ e: GameEngine, _ id: Int) -> [Message] {
        e.state.messages.filter { $0.actionID == PrivateDeals.action && $0.companyID == id }
    }

    private func runOffers(_ e: inout GameEngine, _ id: Int, weeks: Int, clearCooldown: Bool = false) {
        e.update { s, data, _ in
            for _ in 0..<weeks {
                s.week += 1
                guard let i = s.companyIndex(id), let bd = data.catalog[s.companies[i].type] else { return }
                if clearCooldown {
                    var sw = VolumeContracts.store(s.companies[i]); sw["lastP"] = .null
                    s.companies[i].set(CompanyKey.salesWays, sw)
                }
                PrivateDeals.offer(&s, i, bd, data: data)
            }
        }
    }

    private func firstOffer(_ e: inout GameEngine, _ id: Int) throws -> Message {
        for _ in 0..<400 {
            runOffers(&e, id, weeks: 1)
            if let m = pvoMessages(e, id).first(where: { $0.status == "open" }) { return m }
        }
        throw SetupFailure("no private order arrived in 400 weeks")
    }

    func testEveryOrderWayInTheDataIsAPrivateCustomer() throws {
        let (data, _, _) = try GameEngine.loadResources()
        var seen = 0
        for (trade, ways) in data.balance.salesWays {
            for way in ways where way.kind == "offer" {
                seen += 1
                XCTAssertTrue(privateClients.contains(way.client), "\(trade): \(way.name) is for \(way.client)")
            }
        }
        XCTAssertGreaterThan(seen, 10)
    }

    func testATradeWithoutOrderWaysIsNeverEligible() throws {
        var e = try ScenarioTests.engine()
        let id = try openCompany(&e, "cafe")
        let co = try XCTUnwrap(e.state.company(id))
        XCTAssertFalse(PrivateDeals.eligible(co, data: e.data))
        runOffers(&e, id, weeks: 300)
        XCTAssertTrue(pvoMessages(e, id).isEmpty)
    }

    func testBusinessCustomerCompaniesNeverGetPrivateOrders() throws {
        var e = try ScenarioTests.engine()
        let id = try openCompany(&e, "brewery")
        e.update { s, _, _ in if let i = s.companyIndex(id) { s.companies[i].set("chan", SalesChannel.business.rawValue) } }
        let co = try XCTUnwrap(e.state.company(id))
        XCTAssertFalse(PrivateDeals.eligible(co, data: e.data))
        runOffers(&e, id, weeks: 300, clearCooldown: true)
        XCTAssertTrue(pvoMessages(e, id).isEmpty)
    }

    func testAnOrderReachesTheInboxAsADecisionWithThreeAnswers() throws {
        var e = try ScenarioTests.engine()
        let id = try openCompany(&e, "bakery")
        let m = try firstOffer(&e, id)
        XCTAssertEqual(m.status, "open")
        XCTAssertEqual(m.options.count, 3)
        XCTAssertGreaterThan(m.value("data")["when"].int, e.state.week)
        XCTAssertGreaterThanOrEqual(m.value("data")["u"].double, 1)
        XCTAssertFalse(m.value("data")["who"].string.isEmpty)
        XCTAssertNotNil(m.expiresWeek)
    }

    func testTheCustomerIsACompanyNameAndNotAPerson() throws {
        var e = try ScenarioTests.engine()
        let id = try openCompany(&e, "bakery")
        let m = try firstOffer(&e, id)
        let who = m.value("data")["who"].string
        let country = e.data.countries.resolve(try XCTUnwrap(e.state.company(id)).countryCode, orHome: e.state.homeCountryCode)
        let first = String(who.split(separator: " ").first ?? "")
        let last = String(who.split(separator: " ").last ?? "")
        XCTAssertFalse(country.firstNames.contains(first) && country.lastNames.contains(last), who)
    }

    func testOrdersComeAtLeastSixWeeksApart() throws {
        var e = try ScenarioTests.engine()
        let id = try openCompany(&e, "bakery")
        var weeks: [Int] = []
        e.update { s, data, _ in
            for _ in 0..<400 {
                s.week += 1
                guard let i = s.companyIndex(id), let bd = data.catalog[s.companies[i].type] else { return }
                let before = s.messages.filter { $0.actionID == PrivateDeals.action }.count
                PrivateDeals.offer(&s, i, bd, data: data)
                if s.messages.filter({ $0.actionID == PrivateDeals.action }).count > before { weeks.append(s.week) }
                for k in s.messages.indices where s.messages[k].actionID == PrivateDeals.action { s.messages[k].status = "done" }
            }
        }
        XCTAssertGreaterThan(weeks.count, 3)
        for (a, b) in zip(weeks, weeks.dropFirst()) { XCTAssertGreaterThanOrEqual(b - a, PrivateDeals.cooldownWeeks) }
    }

    func testNoMoreThanTwoOrdersWaitAtOnce() throws {
        var e = try ScenarioTests.engine()
        let id = try openCompany(&e, "bakery")
        runOffers(&e, id, weeks: 600, clearCooldown: true)
        XCTAssertEqual(pvoMessages(e, id).filter { $0.status == "open" }.count, PrivateDeals.maxWaiting)
    }

    func testAcceptingBooksTheOrderForItsWeek() throws {
        var e = try ScenarioTests.engine()
        let id = try openCompany(&e, "bakery")
        let m = try firstOffer(&e, id)
        e.answer(messageID: m.id, option: 0)
        let co = try XCTUnwrap(e.state.company(id))
        let booked = PrivateDeals.bookings(co, from: 0)
        XCTAssertEqual(booked.count, 1)
        XCTAssertEqual(booked[0].week, m.value("data")["when"].int)
        XCTAssertEqual(booked[0].units, m.value("data")["u"].double)
        XCTAssertEqual(booked[0].premium, 0)
        XCTAssertEqual(booked[0].customer, m.value("data")["who"].string)
    }

    func testDecliningBooksNothing() throws {
        var e = try ScenarioTests.engine()
        let id = try openCompany(&e, "bakery")
        let m = try firstOffer(&e, id)
        e.answer(messageID: m.id, option: 2)
        XCTAssertTrue(PrivateDeals.bookings(try XCTUnwrap(e.state.company(id)), from: 0).isEmpty)
    }

    func testAnAnswerAfterTheOrderWeekBooksNothing() throws {
        var e = try ScenarioTests.engine()
        let id = try openCompany(&e, "bakery")
        let m = try firstOffer(&e, id)
        e.update { s, _, _ in s.week = m.value("data")["when"].int }
        e.answer(messageID: m.id, option: 0)
        XCTAssertTrue(PrivateDeals.bookings(try XCTUnwrap(e.state.company(id)), from: 0).isEmpty)
    }

    func testAskingForMoreAlwaysBringsACounterHalfwayAndBooksNothingYet() throws {
        for _ in 0..<5 {
            var e = try ScenarioTests.engine()
            let id = try openCompany(&e, "bakery")
            let m = try firstOffer(&e, id)
            e.answer(messageID: m.id, option: 1)
            let counters = pvoMessages(e, id).filter { $0.status == "open" && $0.value("data")["counter"].bool }
            XCTAssertEqual(counters.count, 1)
            XCTAssertEqual(counters[0].options.count, 2)
            XCTAssertEqual(counters[0].value("data")["when"].int, m.value("data")["when"].int)
            XCTAssertTrue(PrivateDeals.bookings(try XCTUnwrap(e.state.company(id)), from: 0).isEmpty)
        }
        XCTAssertEqual(PrivateDeals.counterPremium, PrivateDeals.askPremium / 2, accuracy: 0.01)
    }

    private func counterOf(_ e: inout GameEngine, _ id: Int) throws -> (offer: Message, counter: Message) {
        let m = try firstOffer(&e, id)
        e.answer(messageID: m.id, option: 1)
        let counter = try XCTUnwrap(pvoMessages(e, id).first { $0.status == "open" && $0.value("data")["counter"].bool })
        return (m, counter)
    }

    func testAcceptingTheCounterBooksTheOrderWithTheHalfwayExtra() throws {
        var e = try ScenarioTests.engine()
        let id = try openCompany(&e, "bakery")
        let (m, counter) = try counterOf(&e, id)
        e.answer(messageID: counter.id, option: 0)
        let booked = PrivateDeals.bookings(try XCTUnwrap(e.state.company(id)), from: 0)
        XCTAssertEqual(booked.count, 1)
        XCTAssertEqual(booked[0].premium, PrivateDeals.counterPremium)
        XCTAssertEqual(booked[0].units, m.value("data")["u"].double)
    }

    func testDecliningTheCounterBooksNothing() throws {
        var e = try ScenarioTests.engine()
        let id = try openCompany(&e, "bakery")
        let (_, counter) = try counterOf(&e, id)
        e.answer(messageID: counter.id, option: 1)
        XCTAssertTrue(PrivateDeals.bookings(try XCTUnwrap(e.state.company(id)), from: 0).isEmpty)
    }

    func testACounterAnsweredAfterTheOrderWeekBooksNothing() throws {
        var e = try ScenarioTests.engine()
        let id = try openCompany(&e, "bakery")
        let (m, counter) = try counterOf(&e, id)
        e.update { s, _, _ in s.week = m.value("data")["when"].int }
        e.answer(messageID: counter.id, option: 0)
        XCTAssertTrue(PrivateDeals.bookings(try XCTUnwrap(e.state.company(id)), from: 0).isEmpty)
    }

    func testAManagerTakesTheOrderWhenThereIsRoomAndTurnsItDownWhenFull() throws {
        for (utilization, expectBooked) in [(0.4, true), (0.95, false)] {
            var e = try ScenarioTests.engine()
            let id = try openCompany(&e, "bakery")
            e.update { s, data, _ in
                let p = Hiring.generateCandidate(role: "manager", company: s.company(id), tier: "mid", state: &s, data: data)
                s.people[p.id] = p
                s.appointManager(personID: p.id, ofBusiness: id, monthlyWage: p.askingMonthlyWage)
            }
            e.update { s, _, _ in
                guard let i = s.companyIndex(id) else { return }
                s.companies[i].lastWeek = WeekResult(units: 10, revenue: 100, accountRevenue: 0, cogs: 0, demand: 10, capacity: 20, utilization: utilization, bottleneck: nil)
            }
            let co = try XCTUnwrap(e.state.company(id))
            try XCTSkipIf(co.managerID == nil, "no manager could be set")
            runOffers(&e, id, weeks: 400)
            XCTAssertTrue(pvoMessages(e, id).isEmpty)
            let booked = !PrivateDeals.bookings(try XCTUnwrap(e.state.company(id)), from: 0).isEmpty
            XCTAssertEqual(booked, expectBooked)
        }
    }

    func testABookedOrderAddsItsUnitsToThatWeeksDemandOnly() throws {
        var e = try ScenarioTests.engine()
        let id = try openCompany(&e, "bakery")
        let target = e.state.week + 3
        e.update { s, _, _ in PrivateDeals.book(&s, companyID: id, customer: "Test", units: 7, week: target, premium: 0) }
        let co = try XCTUnwrap(e.state.company(id))
        let bd = try XCTUnwrap(e.data.catalog["bakery"])
        func real(_ week: Int) -> Double {
            var s = e.state; s.week = week
            var r = DemandResult(customers: 1, parts: [])
            DemandModel.applyWaysToSell(&r, co, bd, World(state: s, data: e.data))
            return r.realUnits
        }
        XCTAssertEqual(real(target), 7)
        XCTAssertEqual(real(target - 1), 0)
        XCTAssertEqual(real(target + 1), 0)
    }

    func testADeliveredOrderPaysItsExtraAndLeavesTheBook() throws {
        var e = try ScenarioTests.engine()
        let id = try openCompany(&e, "bakery")
        let week = e.state.week + 1
        e.update { s, _, _ in PrivateDeals.book(&s, companyID: id, customer: "Test", units: 10, week: week, premium: 0.15) }
        let cashBefore = e.state.cash
        e.update { s, data, _ in
            s.week = week
            guard let i = s.companyIndex(id), let bd = data.catalog[s.companies[i].type] else { return }
            s.companies[i].lastWeek = WeekResult(units: 10, revenue: 100, accountRevenue: 0, cogs: 0, demand: 10, capacity: 20, utilization: 0.5, bottleneck: nil)
            PrivateDeals.settle(&s, i, bd, data: data)
        }
        let co = try XCTUnwrap(e.state.company(id))
        XCTAssertGreaterThan(e.state.cash, cashBefore)
        XCTAssertTrue(PrivateDeals.bookings(co, from: 0).isEmpty)
    }

    func testAnOrderWithoutPremiumPaysNoExtra() throws {
        var e = try ScenarioTests.engine()
        let id = try openCompany(&e, "bakery")
        let week = e.state.week + 1
        e.update { s, _, _ in PrivateDeals.book(&s, companyID: id, customer: "Test", units: 10, week: week, premium: 0) }
        let cashBefore = e.state.cash
        e.update { s, data, _ in
            s.week = week
            guard let i = s.companyIndex(id), let bd = data.catalog[s.companies[i].type] else { return }
            s.companies[i].lastWeek = WeekResult(units: 10, revenue: 100, accountRevenue: 0, cogs: 0, demand: 10, capacity: 20, utilization: 0.5, bottleneck: nil)
            PrivateDeals.settle(&s, i, bd, data: data)
        }
        XCTAssertEqual(e.state.cash, cashBefore)
    }

    func testAnOrderTheShopCouldNotFillCostsItsNameAndPaysNoExtra() throws {
        var e = try ScenarioTests.engine()
        let id = try openCompany(&e, "bakery")
        let week = e.state.week + 1
        e.update { s, _, _ in PrivateDeals.book(&s, companyID: id, customer: "Test", units: 10, week: week, premium: 0.15) }
        let before = try XCTUnwrap(e.state.company(id))
        let cashBefore = e.state.cash
        e.update { s, data, _ in
            s.week = week
            guard let i = s.companyIndex(id), let bd = data.catalog[s.companies[i].type] else { return }
            s.companies[i].lastWeek = WeekResult(units: 2, revenue: 20, accountRevenue: 0, cogs: 0, demand: 10, capacity: 20, utilization: 0.5, bottleneck: nil)
            PrivateDeals.settle(&s, i, bd, data: data)
        }
        let after = try XCTUnwrap(e.state.company(id))
        XCTAssertEqual(after.reputation, max(0, before.reputation - PrivateDeals.lateReputationCost))
        XCTAssertEqual(e.state.cash, cashBefore)
        XCTAssertTrue(PrivateDeals.bookings(after, from: 0).isEmpty)
    }

    func testCustomerNamesNeverUseTheMentorsFirstName() throws {
        let (data, _, _) = try GameEngine.loadResources()
        var checked = 0
        for country in data.countries.countries {
            for n in 0..<300 {
                let p = Personas.customer("pvo:\(n)", country: country)
                XCTAssertFalse(Personas.reservedFirstNames.contains(String(p.name.split(separator: " ").first ?? "")), "\(country.code): \(p.name)")
                checked += 1
            }
        }
        XCTAssertGreaterThan(checked, 300)
    }

    func testTheOrderBodyStatesTheFactsAndTheCounterTheMoney() throws {
        var e = try ScenarioTests.engine()
        let id = try openCompany(&e, "bakery")
        let m = try firstOffer(&e, id)
        let when = m.value("data")["when"].int
        XCTAssertTrue(m.body.contains("deliver week \(when)"), m.body)
        XCTAssertTrue(m.body.hasPrefix("\(Int(m.value("data")["u"].double))"), m.body)
        XCTAssertFalse(m.body.contains("\(m.value("data")["who"].string)"))
        e.answer(messageID: m.id, option: 1)
        let counter = try XCTUnwrap(pvoMessages(e, id).first { $0.status == "open" && $0.value("data")["counter"].bool })
        XCTAssertTrue(counter.body.hasPrefix(Figures.percentChange(0.07, decimals: 0) + ": "), counter.body)
        XCTAssertTrue(counter.body.contains(" instead of "), counter.body)
    }

    func testTheCounterPriceIsTheOrderPriceTimesOnePointZeroSevenInTheSameCurrency() throws {
        for home in ["NO", "GB"] {
            for abroad in ["NO", "GB", "US", "DE"] {
                var e = try ScenarioTests.engine(home)
                let id = try openCompany(&e, "bakery")
                e.update { s, data, _ in
                    guard let i = s.companyIndex(id) else { return }
                    s.companies[i].countryCode = abroad
                    PrivateDeals.announce(&s, company: s.companies[i], who: "Nora Lund", wayName: "Wedding cake order", units: 12, when: s.week + 4, worth: 4_800, data: data)
                }
                let order = try XCTUnwrap(pvoMessages(e, id).first)
                e.answer(messageID: order.id, option: 1)
                let counter = try XCTUnwrap(pvoMessages(e, id).first { $0.value("data")["counter"].bool })
                let price = try XCTUnwrap(Double(order.body.components(separatedBy: " \u{00B7} ").last?.filter { "0123456789.".contains($0) } ?? ""), order.body)
                let instead = try XCTUnwrap(counter.body.components(separatedBy: " instead of ").last)
                let before = try XCTUnwrap(Double(instead.filter { "0123456789.".contains($0) }), counter.body)
                let after = try XCTUnwrap(Double(counter.body.components(separatedBy: ":").last?.components(separatedBy: " instead").first?.filter { "0123456789.".contains($0) } ?? ""), counter.body)
                XCTAssertEqual(before, price, "\(home)/\(abroad): \(order.body) | \(counter.body)")
                XCTAssertEqual(after, price * 1.07, accuracy: max(1, price * 0.005), "\(home)/\(abroad): \(order.body) | \(counter.body)")
                let symbol = order.body.components(separatedBy: " \u{00B7} ").last?.filter { !"0123456789., ".contains($0) }
                XCTAssertEqual(counter.body.replacingOccurrences(of: "\u{00A0}%", with: "%").filter { !"0123456789., +%:".contains($0) }.replacingOccurrences(of: "insteadof", with: ""), symbol.map { $0 + $0 } ?? "", counter.body)
            }
        }
    }
}
