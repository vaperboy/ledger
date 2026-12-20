import XCTest
@testable import Events
@testable import Businesses
import GameCore
import Countries
import Finance
import Simulation

final class LastWorkerTests: XCTestCase {
    private func oneWorkerGame(seed: Int, trade: String = "cafe") throws -> (GameEngine, Int) {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: seed)
        var id = 0
        e.update { s, data, ctx in
            Ledger.move(&s, 50_000_000, why: "Test funds")
            if case .success(let i) = CompanySetup.create(&s, tradeID: trade, cityID: s.player.cityID, data: data, context: ctx) { id = i }
            let est = CompanySetup.estimate(tradeID: trade, cityID: s.player.cityID, size: 1, state: s, data: data)
            Payments.injectCash(&s, companyID: id, amount: (est?.total ?? 1_000_000) * 1.6)
            _ = CompanySetup.quickSetup(&s, companyID: id, data: data, faithfulHiring: false)
        }
        for _ in 0..<21 { e.nextDay() }
        var extra = 0
        while e.state.company(id)?.status != .open && extra < 14 { e.nextDay(); extra += 1 }
        e.update { s, _, _ in
            guard let i = s.companyIndex(id) else { return }
            s[staffAt: i] = [StaffMember(raw: ["id": 9001, "role": "waiter", "wage": 30000, "w0": 0])]
        }
        return (e, id)
    }

    private func staffCount(_ e: GameEngine, _ id: Int) -> Int { e.state.staff(ofBusiness: id).count }

    private func fire(_ e: inout GameEngine, _ id: Int, eventID: String) throws {
        let events = e.events
        e.update { s, data, fc in
            let i = s.companyIndex(id)!
            if let pack = EventPack.byID[eventID] {
                EventPack.fire(&s, companyIndex: i, pack, data: data, context: fc)
                return
            }
            let ev = events[eventID] ?? Aftermath.event(String(eventID.dropFirst(4)))
            let ctx = EventEngine.context(for: s.companies[i], state: s, data: data, country: World(state: s, data: data).country(s.companies[i]))
            if let ev { EventEngine.fire(&s, companyIndex: i, ev, ctx: ctx, data: data, context: fc) }
        }
    }

    private let leavingEvents = ["t_resignation", "t_poached", "g_quit", "g_poach", "c_devquit", "c_stylistLeaves", "aft_headhunt"]

    func testUnansweredEventsNeverTakeTheLastWorker() throws {
        for seed in 1...6 {
            for eventID in leavingEvents {
                var (e, id) = try oneWorkerGame(seed: seed)
                XCTAssertEqual(staffCount(e, id), 1)
                try fire(&e, id, eventID: eventID)
                guard e.state.messages.contains(where: { $0.companyID == id && $0.status == "open" && $0.kind == "decision" }) else { continue }
                e.update { s, data, fc in
                    s.week += 12
                    EventEngine.expire(&s, data: data, context: fc)
                }
                XCTAssertEqual(staffCount(e, id), 1, "\(eventID) seed \(seed): an unanswered event took the last worker")
            }
        }
    }

    func testAnExplicitAnswerToLetThemGoStillWorks() throws {
        var (e, id) = try oneWorkerGame(seed: 3)
        try fire(&e, id, eventID: "t_resignation")
        let m = try XCTUnwrap(e.state.messages.first { $0.companyID == id && $0.status == "open" && $0.kind == "decision" })
        XCTAssertTrue(e.answer(messageID: m.id, option: 0))
        XCTAssertEqual(staffCount(e, id), 0)
    }

    func testWithTwoWorkersTheUnansweredDefaultStillLetsOneGo() throws {
        var (e, id) = try oneWorkerGame(seed: 3)
        e.update { s, _, _ in
            let i = s.companyIndex(id)!
            s[staffAt: i] = [StaffMember(raw: ["id": 9001, "role": "waiter", "wage": 30000, "w0": 0]), StaffMember(raw: ["id": 9002, "role": "waiter", "wage": 30000, "w0": 0])]
        }
        XCTAssertEqual(staffCount(e, id), 2)
        try fire(&e, id, eventID: "t_resignation")
        e.update { s, data, fc in
            s.week += 12
            EventEngine.expire(&s, data: data, context: fc)
        }
        XCTAssertEqual(staffCount(e, id), 1)
    }

    func testAShopIgnoringEveryEventForAYearKeepsItsOnlyWorkerThroughEvents() throws {
        for seed in 1...4 {
            var (e, id) = try oneWorkerGame(seed: seed)
            for week in 0..<52 {
                for _ in 0..<7 { _ = e.nextDay() }
                let tookTheLastWorker = e.state.messages.contains { m in
                    m.companyID == id && m.int("auto") == 1 && m.int("pick") >= 0 && m.int("pick") < m.options.count && m.options[m.int("pick")]["fx"]["quit"].bool
                }
                XCTAssertFalse(tookTheLastWorker && staffCount(e, id) == 0, "seed \(seed) week \(week)")
                if staffCount(e, id) == 0 { break }
            }
        }
    }
}
