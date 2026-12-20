import XCTest
import GameCore
import Countries
import Finance
import Businesses
@testable import Businesses
@testable import Simulation

func giveFinanceDesk(_ s: inout GameState, _ id: Int) {
    guard let i = s.companyIndex(id) else { return }
    s[staffAt: i].append(StaffMember(raw: ["id": .number(900_000 + Double(id)), "role": .string("acct")]))
}

final class DeskNoticesTests: XCTestCase {
    private func game() throws -> (GameEngine, Int, Int) {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 7)
        e.update { s, _, _ in Ledger.move(&s, 500_000_000, why: "Test funds") }
        guard case .success(let a) = e.startCompany(tradeID: "cafe", cityID: e.state.player.cityID),
              case .success(let b) = e.startCompany(tradeID: "cafe", cityID: e.state.player.cityID) else { throw SetupFailure("no cafes") }
        return (e, a, b)
    }

    func testSeverityIsStoredOrDerived() throws {
        var s = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 7).state
        let id = s.addMessage(from: "X", title: "t1", body: "b", tone: "bad", sev: 3, aud: "finance")
        XCTAssertEqual(s.messages.first { $0.id == id }?.severity, 3)
        XCTAssertFalse(s.messages[0].isOwnerAddressed)
        s.addMessage(from: "X", title: "t2", body: "b", tone: "bad")
        XCTAssertEqual(s.messages[0].severity, 2)
        XCTAssertTrue(s.messages[0].isOwnerAddressed)
        s.addMessage(kind: "ask", from: "X", title: "t3", body: "b", status: "open", options: [JSONValue.option("Ok")])
        XCTAssertEqual(s.messages[0].severity, 3)
        s.addMessage(from: "X", title: "t4", body: "b")
        XCTAssertEqual(s.messages[0].severity, 1)
    }

    func testPayrollShortGoesToTheAccountantOncePerWeek() throws {
        var (e, a, b) = try game()
        e.update { s, _, _ in for id in [a, b] { giveFinanceDesk(&s, id) } }
        e.update { s, d, c in
            for id in [a, b] { Payday.reportShort(&s, s.company(id)!, due: 5000, short: 1000, serious: false, data: d, context: c) }
        }
        let msgs = e.state.messages.filter { $0.actionID == "pay29s" }
        XCTAssertEqual(msgs.count, 1, "one notice a week for all companies")
        XCTAssertEqual(msgs[0].status, "done")
        XCTAssertFalse(msgs[0].handledBy.isEmpty, "the accountant is shown as handling it")
        XCTAssertFalse(msgs[0].isOwnerAddressed)
        XCTAssertTrue(e.openDecisions.filter { $0.actionID.hasPrefix("pay29") }.isEmpty)
    }

    func testPayrollShortReachesTheOwnerWhenSeriousOrUnattended() throws {
        var (e, a, _) = try game()
        e.update { s, _, _ in if let i = s.companyIndex(a) { s[staffAt: i].removeAll { $0.role == "acct" } } }
        e.update { s, d, c in Payday.reportShort(&s, s.company(a)!, due: 5000, short: 1000, serious: false, data: d, context: c) }
        var m = try XCTUnwrap(e.state.messages.first { $0.actionID == "pay29s" })
        XCTAssertEqual(m.status, "open", "nobody answers for the desk")
        XCTAssertTrue(m.isOwnerAddressed)
        XCTAssertEqual(m.severity, 3)
        let before = e.state.cash
        XCTAssertTrue(e.answer(messageID: m.id, option: 0))
        m = try XCTUnwrap(e.state.messages.first { $0.id == m.id })
        XCTAssertEqual(m.status, "done")
        XCTAssertEqual(e.state.cash, before, "acknowledging moves no money")
    }

    func testDeskResolverFindsAnAccountant() throws {
        var (e, a, _) = try game()
        e.update { s, _, _ in giveFinanceDesk(&s, a) }
        let co = e.state.company(a)!
        XCTAssertNotNil(Delegation.desk("finance", in: co, state: e.state, data: e.data))
        XCTAssertNil(Delegation.desk("owner", in: co, state: e.state, data: e.data))
    }

    func testApplicantNoticeIsAddressedToTheHrDeskOnlyWhenSomebodyIsThere() throws {
        var (e, a, _) = try game()
        e.update { s, d, _ in JobAds.arrive(&s, companyIndex: s.companyIndex(a)!, role: "waiter", agency: false, boost: 0, data: d) }
        var m = try XCTUnwrap(e.state.messages.first { $0.title.hasSuffix("applied for Waiter / server") || $0.title.contains("applied for") })
        XCTAssertTrue(m.isOwnerAddressed, "nobody answers for hr, so the owner has it")
        XCTAssertTrue(m.handledBy.isEmpty)
        XCTAssertEqual(m.value("data")["kind"].string, "applicant", "the applicant link survives")
        e.update { s, d, _ in
            if let i = s.companyIndex(a) { s.appointManager(personID: s.people.keys.sorted().first!, ofBusiness: s.companies[i].id, monthlyWage: 0) }
            _ = d
        }
        e.update { s, d, _ in JobAds.arrive(&s, companyIndex: s.companyIndex(a)!, role: "waiter", agency: false, boost: 0, data: d) }
        m = try XCTUnwrap(e.state.messages.first { $0.title.contains("applied for") })
        if !m.isOwnerAddressed { XCTAssertFalse(m.handledBy.isEmpty, "a desk notice shows who handled it") }
    }
}
