import XCTest
import GameCore
import Countries
import Finance
import Businesses
import PlayerMarket
@testable import Simulation

final class NextDayPromiseTests: XCTestCase {
    private func cafe() throws -> (GameEngine, Int) {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: 4242)
        var id = 0
        e.update { s, data, ctx in
            Ledger.move(&s, 50_000_000, why: "Test funds")
            if case .success(let i) = CompanySetup.create(&s, tradeID: "cafe", cityID: s.player.cityID, data: data, context: ctx) { id = i }
            let est = CompanySetup.estimate(tradeID: "cafe", cityID: s.player.cityID, size: 1, state: s, data: data)
            Payments.injectCash(&s, companyID: id, amount: (est?.total ?? 1_000_000) * 1.6)
            _ = CompanySetup.quickSetup(&s, companyID: id, data: data)
        }
        XCTAssertNotEqual(id, 0)
        return (e, id)
    }

    private func hire(_ e: inout GameEngine, _ id: Int) {
        var person = 0
        e.update { s, data, _ in
            var p = Hiring.generateCandidate(role: "cashier", company: s.company(id), tier: "mid", state: &s, data: data)
            p.set("pers", "steady")
            p.set("sec", 0.1)
            s.people[p.id] = p
            person = p.id
        }
        XCTAssertEqual(e.hire(personID: person, companyID: id, monthlyWage: e.state.people[person]!.askingMonthlyWage * 1.5), .ok)
    }

    private func billsOwed(_ e: GameEngine, _ id: Int) -> Double {
        e.state.bills.owed("rent", by: id) + e.state.bills.owed("other", by: id)
    }

    func testEveryPromiseComesTrueOnTheNextDay() throws {
        var (e, id) = try cafe()
        hire(&e, id)
        var seen: Set<NextDayPromise.Kind> = []
        for _ in 0..<120 {
            let promise = e.nextDayPromise()
            let before = e
            _ = e.nextDay()
            XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
            guard let promise else { continue }
            seen.insert(promise.kind)
            let today = Payday.dayNumber(week: e.state.week, day: e.state.day)
            switch promise.kind {
            case .payday:
                let cfg = Payday.config(e.state.company(id)!, today: today)
                XCTAssertEqual(cfg.paidMonth, Payday.monthNumber(today), promise.text)
                XCTAssertNotEqual(Payday.config(before.state.company(id)!, today: today - 1).paidMonth, Payday.monthNumber(today))
            case .bills:
                XCTAssertEqual(Payday.config(e.state.company(id)!, today: today).billsMonth, Payday.monthNumber(today), promise.text)
                XCTAssertGreaterThan(billsOwed(before, id), 1)
            case .monthEnd:
                XCTAssertTrue(GameCalendar.isMonthEnd(week: e.state.week, day: e.state.day))
            default:
                break
            }
        }
        XCTAssertTrue(seen.contains(.payday), "\(seen)")
        XCTAssertTrue(seen.contains(.bills), "\(seen)")
    }

    func testADeliveryIsPromisedTheDayBeforeItArrives() throws {
        var (e, _) = try cafe()
        e.update { s, _, _ in
            var world = s.marketWorld
            world.deliveries.append(Delivery(buyer: s.playerOwner, good: GoodID(rawValue: "coffee"), quantity: 40,
                                                   fromCountryCode: "UK", toCountryCode: "UK", unitCost: 1, arrivesOnDay: s.marketToday + 3))
            s.marketWorld = world
        }
        XCTAssertNotEqual(e.nextDayPromise()?.kind, .delivery)
        _ = e.nextDay()
        _ = e.nextDay()
        let promise = e.nextDayPromise()
        XCTAssertEqual(promise?.kind, .delivery, promise?.text ?? "nothing")
        XCTAssertTrue(promise?.text.hasPrefix("40 ") == true, promise?.text ?? "")
        _ = e.nextDay()
        XCTAssertTrue(e.marketDeliveries().isEmpty)
    }

    func testAChoiceThatClosesTomorrowIsPromised() throws {
        var (e, _) = try cafe()
        var message = 0
        e.update { s, _, _ in
            message = s.postEvent(from: "Landlord", title: "A new lease", body: "Sign it?",
                                  options: [.object(["label": .string("Yes")]), .object(["label": .string("No")])],
                                  expiresWeek: s.week + 1)
        }
        var promised = false
        for _ in 0..<20 where !promised {
            let promise = e.nextDayPromise()
            let open = e.state.messages.contains { $0.id == message && $0.status == "open" }
            guard open else { break }
            if promise?.kind == .decision, promise?.text == "this choice closes: A new lease" { promised = true }
            _ = e.nextDay()
        }
        XCTAssertTrue(promised)
        XCTAssertFalse(e.state.messages.contains { $0.id == message && $0.status == "open" })
    }

    func testNothingIsPromisedWhenNothingIsFixed() throws {
        let e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: 7)
        if let promise = e.nextDayPromise() { XCTAssertEqual(promise.kind, .monthEnd, promise.text) }
    }

    func testTheDayReportCarriesThePromise() throws {
        var (e, _) = try cafe()
        for _ in 0..<60 {
            let before = e
            let out = e.nextDay()
            let report = e.dayReportKept(from: before, fresh: out.newMessages)
            XCTAssertEqual(report.nextDay, e.nextDayPromise())
        }
    }

    func testPromisedAmountsAreRounded() {
        XCTAssertEqual(GameEngine.roughly(41_873), 42_000)
        XCTAssertEqual(GameEngine.roughly(873), 870)
        XCTAssertEqual(GameEngine.roughly(42.4), 42)
    }
}
