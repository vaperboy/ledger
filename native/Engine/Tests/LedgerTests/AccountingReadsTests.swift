import XCTest
import GameCore
import Countries
import Finance
import Businesses
import Simulation

final class AccountingReadsTests: XCTestCase {
    private func firm(trade: String = "cafe", days: Int = 90, seed: Int = 31) throws -> (GameEngine, Int) {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: seed)
        e.update { s, _, _ in Ledger.move(&s, 600_000_000, why: "Test funds") }
        guard case .success(let id) = e.startCompany(tradeID: trade, cityID: e.state.player.cityID) else { XCTFail("start"); throw SetupFailure("none") }
        _ = e.quickSetup(companyID: id)
        var pid = 0
        e.update { s, d, _ in
            let p = Hiring.generateCandidate(role: "helper", company: s.company(id), tier: "mid", state: &s, data: d)
            s.people[p.id] = p; pid = p.id
        }
        XCTAssertEqual(e.hire(personID: pid, companyID: id, monthlyWage: e.state.people[pid]!.askingMonthlyWage * 1.2), .ok)
        _ = e.openCompany(companyID: id)
        _ = e.takeLoan(kind: "cons", amount: 150_000, termMonths: 36)
        e.update { s, _, _ in
            let ref = AssetRef(kind: .building, id: s.makeID())
            try? s.holdings.add(HoldingRecord(ref: ref, owner: s.playerOwner, usedBy: id, detail: ["value": .number(1_000_000), "insured": .bool(true)]))
            if let loan = s.loans.last { s.secureLoan(loan.id, on: ref) }
        }
        for _ in 0..<days { _ = e.nextDay() }
        return (e, id)
    }

    func testLedgerIsCompleteUncappedAndSearchable() throws {
        let (e, id) = try firm()
        let co = try XCTUnwrap(e.state.company(id))
        let rows = AccountingLedger.rows(e.state, businessID: id)
        let statementTotal = e.state.statement.filter { !$0.isBusinessFlow }.reduce(0) { $0 + $1.amount }
        XCTAssertEqual(rows.reduce(0) { $0 + $1.amount } + statementTotal, e.state.cash - e.state.openingCash, accuracy: 5, "every movement of cash is a statement line or a ledger row")
        let page = try XCTUnwrap(e.companyTransactions(companyID: id))
        XCTAssertGreaterThan(page.entries.count, 40, "the 40-label cap is gone")
        XCTAssertTrue(page.entries.contains { $0.categoryID == "sales" && $0.isIncome }, "sales are recorded")
        XCTAssertTrue(page.entries.contains { $0.categoryID == "purchases" && !$0.isIncome }, "supplier purchases are recorded")
        XCTAssertTrue(page.entries.contains { $0.categoryID == "payroll" })
        XCTAssertFalse(page.entries.contains { $0.categoryID == "loans" }, "loan payments are the player's, on the one account, not the business's")
        XCTAssertTrue(e.state.statement.contains { $0.label.hasPrefix("Loan payment") }, "the instalments are on the one account's statement")
        let inc = try XCTUnwrap(e.companyTransactions(companyID: id, kind: .income))
        XCTAssertTrue(inc.entries.allSatisfy { $0.isIncome })
        let exp = try XCTUnwrap(e.companyTransactions(companyID: id, kind: .expenses))
        XCTAssertTrue(exp.entries.allSatisfy { !$0.isIncome })
        XCTAssertEqual(inc.entries.count + exp.entries.count, page.entries.count)
        let found = try XCTUnwrap(e.companyTransactions(companyID: id, search: "payroll"))
        XCTAssertFalse(found.entries.isEmpty)
        XCTAssertTrue(found.entries.allSatisfy { $0.label.lowercased().contains("payroll") || $0.category.lowercased().contains("payroll") })
        let ranged = try XCTUnwrap(e.companyTransactions(companyID: id, fromWeek: e.state.week - 2))
        XCTAssertTrue(ranged.entries.allSatisfy { $0.week >= e.state.week - 2 })
        let first = try XCTUnwrap(page.entries.first)
        XCTAssertNotNil(e.transactionDetail(companyID: id, id: first.id))
    }

    func testTransactionNotesAreKeptAndCleared() throws {
        var (e, id) = try firm(days: 40)
        let t = try XCTUnwrap(e.companyTransactions(companyID: id)?.entries.first)
        XCTAssertFalse(e.setTransactionNote(companyID: id, id: "no-such-row", note: "x"))
        XCTAssertTrue(e.setTransactionNote(companyID: id, id: t.id, note: "Checked with the supplier"))
        XCTAssertEqual(e.companyTransactions(companyID: id)?.entries.first { $0.id == t.id }?.note, "Checked with the supplier")
        XCTAssertTrue(e.setTransactionNote(companyID: id, id: t.id, note: ""))
        XCTAssertNil(e.companyTransactions(companyID: id)?.entries.first { $0.id == t.id }?.note)
    }

    func testDocumentsInvoicesSuppliersAreRealRecords() throws {
        let (e, id) = try firm(days: 60)
        let co = try XCTUnwrap(e.state.company(id))
        let docs = try XCTUnwrap(e.companyDocuments(companyID: id))
        XCTAssertTrue(docs.contains { $0.kind == "legalForm" })
        XCTAssertEqual(docs.filter { $0.kind == "employment" }.count, e.state.staff(of: co).count + (co.managerID == nil ? 0 : 1), "one employment contract per person")
        XCTAssertEqual(docs.filter { $0.kind == "financing" }.count, 1, "the loan is a financing document")
        XCTAssertFalse(docs.contains { $0.title.contains("Corporate tax") })
        XCTAssertNotNil(e.supplierRecords(companyID: id))
        let lr = try XCTUnwrap(e.loanRecords().first { $0.security != nil })
        XCTAssertEqual(docs.first { $0.kind == "financing" }?.amount ?? 0, lr.balance, accuracy: 1)
    }

    func testInsuranceAndApplicationsAreRealRecords() throws {
        var (e, id) = try firm(days: 10)
        XCTAssertTrue(try XCTUnwrap(e.companyDocuments(companyID: id, group: .insurance)).isEmpty || (e.coverageOverview(companyID: id)?.activeCount ?? 0) > 0)
        let policy = try XCTUnwrap(e.coverageOverview(companyID: id)?.policies.first(where: { !$0.isOn }))
        _ = e.toggleInsurancePolicy(companyID: id, product: policy.id)
        let held = try XCTUnwrap(e.coverageOverview(companyID: id)?.policies.first(where: { $0.id == policy.id }))
        let ins = try XCTUnwrap(e.companyDocuments(companyID: id, group: .insurance))
        XCTAssertEqual(ins.contains { $0.id == "ins-" + policy.id }, held.isOn, "a policy appears exactly when the company holds it")
        XCTAssertEqual(ins.count, e.coverageOverview(companyID: id)?.activeCount ?? -1)
        XCTAssertTrue(try XCTUnwrap(e.companyDocuments(companyID: id, group: .applications)).isEmpty)
        e.update { s, _, _ in
            s.rest["fbApps"] = .object(["x:GL:0": .object(["st": "pending", "w0": .number(Double(s.week)), "due": .number(Double(s.week + 2)), "country": "UK", "city": ""])])
        }
        let apps = try XCTUnwrap(e.companyDocuments(companyID: id, group: .applications))
        XCTAssertEqual(apps.filter { $0.kind == "franchise" }.count, 1)
        XCTAssertEqual(apps.first { $0.kind == "franchise" }?.status, "Under review")
        XCTAssertFalse(try XCTUnwrap(e.companyDocuments(companyID: id, group: .company)).contains { $0.id == "doc-chain" || $0.id == "doc-fran" })
        XCTAssertNil(e.companyDocuments(companyID: id + 1000, group: .applications), "a company that does not exist has no records")
    }

    func testOverviewReadModel() throws {
        let (e, id) = try firm(days: 60)
        let st = try XCTUnwrap(e.companyOverviewStats(companyID: id))
        XCTAssertEqual(st.cash, e.state.cash)
        XCTAssertEqual(st.operatingExpenses, st.expenses.reduce(0) { $0 + $1.amount }, accuracy: 0.5)
        XCTAssertEqual(st.profit, st.revenue - st.operatingExpenses, accuracy: 0.5, "the breakdown and the profit use the same categories")
        XCTAssertEqual(st.legalFormShort, "Ltd")
        XCTAssertEqual(st.ownershipPercent, 100)
    }
}
