import XCTest
@testable import Events
@testable import Businesses
@testable import Simulation
import GameCore
import Countries
import Finance

final class DecisionAnswerToneTests: XCTestCase {
    func engineWithCompany(trade: String = "cafe", weeks: Int = 3, seed: Int = 4242) throws -> (GameEngine, Int) {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: seed)
        var id = 0
        e.update { s, data, ctx in
            Ledger.move(&s, 50_000_000, why: "Test funds")
            if case .success(let i) = CompanySetup.create(&s, tradeID: trade, cityID: s.player.cityID, data: data, context: ctx) { id = i }
            let est = CompanySetup.estimate(tradeID: trade, cityID: s.player.cityID, size: 1, state: s, data: data)
            Payments.injectCash(&s, companyID: id, amount: (est?.total ?? 1_000_000) * 1.6)
            _ = CompanySetup.quickSetup(&s, companyID: id, data: data, faithfulHiring: false)
        }
        for _ in 0..<(weeks * 7) { e.nextDay() }
        var extra = 0
        while e.state.company(id)?.status != .open && extra < 28 { e.nextDay(); extra += 1 }
        return (e, id)
    }

    func fire(_ ev: GameEvent, _ s: inout GameState, _ id: Int, data: GameData, ctx: FinanceContext) {
        let i = s.companyIndex(id)!
        let c = EventEngine.context(for: s.companies[i], state: s, data: data, country: World(state: s, data: data).country(s.companies[i]))
        EventEngine.fire(&s, companyIndex: i, ev, ctx: c, data: data, context: ctx)
    }

    func openEvent(_ s: GameState, _ id: String) -> Message? {
        s.messages.first { (m: Message) -> Bool in m.status == "open" && m.str("ev") == id }
    }

    func pickEvent(_ id: String) -> GameEvent {
        let json: JSONValue = .object([
            "t": "A test choice at {n}.", "w": 0.01, "tone": "n", "exp": 2,
            "opts": .array([
                .object(["l": "First", "d": "Reputation.", "fx": .object(["rep": 2])]),
                .object(["l": "Second", "d": "Awareness.", "fx": .object(["aware": 6])]),
                .object(["l": "Third", "d": "Money.", "fx": .object(["cash": -1500])])]),
        ])
        return GameEvent(id: id, json: json)
    }

    func testRefusedAnswerIsNotApplied() throws {
        let (base, _) = try engineWithCompany()
        var e = base
        let r = e.answerDecision(messageID: -1, option: 0)
        XCTAssertFalse(r.applied)
    }

    func testPlainAnswerIsGood() throws {
        let (base, id) = try engineWithCompany()
        let ev = pickEvent("test_plain")
        var e = base
        var asked: Message? = nil
        e.update { s, data, ctx in fire(ev, &s, id, data: data, ctx: ctx); asked = openEvent(s, "test_plain") }
        let m = try XCTUnwrap(asked)
        let r = e.answerDecision(messageID: m.id, option: 0)
        XCTAssertTrue(r.applied)
        XCTAssertTrue(r.good)
    }

    func testCashChangeMatchesState() throws {
        let (base, id) = try engineWithCompany()
        let ev = pickEvent("test_cash")
        var e = base
        var asked: Message? = nil
        e.update { s, data, ctx in fire(ev, &s, id, data: data, ctx: ctx); asked = openEvent(s, "test_cash") }
        let m = try XCTUnwrap(asked)
        let before: Double = e.state.cash
        let r = e.answerDecision(messageID: m.id, option: 2)
        XCTAssertTrue(r.applied)
        XCTAssertEqual(e.state.cash - before, r.cashChange, accuracy: 0.01)
    }
}
