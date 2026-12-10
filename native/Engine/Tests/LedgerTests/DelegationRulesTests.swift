import XCTest
import GameCore
import Countries
import Finance
import Businesses
import Simulation

final class DelegationRulesTests: XCTestCase {
    private func company(_ e: inout GameEngine) throws -> Int {
        e.update { s, _, _ in Ledger.move(&s, 60_000_000, why: "Test funds") }
        guard case .success(let id) = e.startCompany(tradeID: "webdev", cityID: e.state.player.cityID, quickSetup: false) else { throw SetupFailure("no company") }
        e.update { s, _, _ in if let i = s.companyIndex(id) { s.companies[i].status = .open } }
        return id
    }

    func testNothingIsDelegatedWithoutAManager() throws {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 3)
        _ = try company(&e)
        XCTAssertEqual(Delegation.spendLimit(e.state, data: e.data), 0, "no manager: every spend is the owner's")
        XCTAssertFalse(Delegation.autoRehire(e.state, e.state.companies[0]))
    }
}

final class DocumentReviewTests: XCTestCase {
    func testAnApplicationIsApprovedAtOnceAndAnOldRefusalCanBeReapplied() throws {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 5)
        e.update { s, _, _ in Ledger.move(&s, 60_000_000, why: "Test funds") }
        guard case .success(let id) = e.startCompany(tradeID: "webdev", cityID: e.state.player.cityID, quickSetup: false) else { throw SetupFailure("no company") }
        let form = try XCTUnwrap(e.documentForm(companyID: id, documentID: "registration"))
        XCTAssertTrue(["", "ok"].contains(form.status))
        let ids = e.openingChecklist(companyID: id).map { $0.id }
        XCTAssertFalse(ids.contains("doc:vat"), "there is no VAT step")
        e.update { s, _, _ in
            guard let i = s.companyIndex(id) else { return }
            var docs = s.companies[i].value("docs"); docs["registration"] = .object(["st": "rejected"]); s.companies[i].set("docs", docs)
        }
        let r = e.applyForDocument(companyID: id, documentID: "registration")
        XCTAssertEqual(r, .ok, "no cooldown after a refusal")
        XCTAssertEqual(e.documentForm(companyID: id, documentID: "registration")?.status, "ok", "approved the moment it is sent")
    }
}
