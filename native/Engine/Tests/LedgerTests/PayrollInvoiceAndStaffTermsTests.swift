import XCTest
import GameCore
import Countries
import Employees
import Finance
import Businesses
@testable import Simulation

final class PayrollInvoiceAndStaffTermsTests: XCTestCase {
    private func start(trade: String = "cafe", seed: Int = 17) throws -> (GameEngine, Int) {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: seed)
        e.update { s, _, _ in Ledger.move(&s, 600_000_000, why: "Test funds") }
        guard case .success(let id) = e.startCompany(tradeID: trade, cityID: e.state.player.cityID) else { XCTFail("start"); throw SetupFailure("none") }
        return (e, id)
    }

    func testStaffTermsUnlockWithAManagerOrFiveStaff() throws {
        var (e, id) = try start()
        XCTAssertFalse(e.staffTermsUnlocked(companyID: 999))
        e.update { s, _, _ in
            let i = s.companyIndex(id)!
            s[staffAt: i] = []
            s.clearManager(ofBusiness: s.companies[i].id)
        }
        XCTAssertFalse(e.staffTermsUnlocked(companyID: id))
        e.update { s, _, _ in
            let i = s.companyIndex(id)!
            s[staffAt: i] = (1...5).map { StaffMember(raw: ["id": .number(Double($0))]) }
        }
        XCTAssertTrue(e.staffTermsUnlocked(companyID: id))
        e.update { s, _, _ in
            let i = s.companyIndex(id)!
            s[staffAt: i] = []
            s.appointManager(personID: 0, ofBusiness: s.companies[i].id, monthlyWage: 0)
        }
        XCTAssertTrue(e.staffTermsUnlocked(companyID: id))
    }

    func testFinancingFeeIsItsOwnCategoryAndDraftInvoicesBecomeSent() throws {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: 8)
        e.update { s, _, _ in Ledger.move(&s, 600_000_000, why: "Test funds") }
        guard case .success(let id) = e.startCompany(tradeID: "cafe", cityID: e.state.player.cityID) else { return XCTFail("start") }
        _ = e.quickSetup(companyID: id); _ = e.openCompany(companyID: id)
        for _ in 0..<100 { _ = e.nextDay() }
        let a = e.loanAssessment(kind: "cons")
        if a.approved {
            let amount = (a.maximum / 2 / 1000).rounded() * 1000
            let int0 = e.state.company(id)?.activity.total["int"] ?? 0
            if case .approved(_, let fee, _) = e.applyForLoan(kind: "cons", amount: amount, termMonths: 36, documents: LoanDocuments(fullName: e.state.player.name), agreed: true), fee > 0 {
                XCTAssertEqual(e.state.company(id)?.activity.total["fin"] ?? 0, fee, accuracy: 0.5)
                XCTAssertEqual(e.state.company(id)?.activity.total["int"] ?? 0, int0, accuracy: 0.5)
                XCTAssertEqual(PeriodTotals.expenses(["fin": 10]), 10, "it counts as a cost in the profit")
            }
        }
        func records(_ id: Int) -> [InvoiceBook.Record] { InvoiceBook.records(e.state.bills, business: id) }
        var checkedDraft = false
        defer { XCTAssertTrue(checkedDraft, "some trade with business customers raised invoices") }
        for trade in ["cons", "print", "logistics", "construction", "carclean", "handy", "photo"] {
            guard let bd = e.data.catalog[trade], bd.businessShare > 0,
                  case .success(let tid) = e.startCompany(tradeID: trade, cityID: e.state.player.cityID) else { continue }
            _ = e.quickSetup(companyID: tid); _ = e.openCompany(companyID: tid)
            var sawDraft = false
            for _ in 0..<270 {
                e.playDaysAttended(1)
                if records(tid).contains(where: { $0.closed == "draft" }) { sawDraft = true }
                if sawDraft && records(tid).contains(where: { $0.closed != "draft" }) { break }
            }
            let list = records(tid)
            if list.isEmpty { continue }
            XCTAssertTrue(sawDraft, "an invoice is a draft before it is sent")
            XCTAssertTrue(list.contains { $0.closed != "draft" }, "drafts are sent by the weekly run")
            checkedDraft = true
            break
        }
    }

    func testCommissionAndBonusUseTheRealPeoplesOnCost() throws {
        let (e, id) = try { () throws -> (GameEngine, Int) in
            var (g, i) = try start()
            _ = g.quickSetup(companyID: i)
            for (role, pay) in [("helper", 1.0), ("cook", 3.0)] {
                var pid = 0
                g.update { s, d, _ in
                    let p = Hiring.generateCandidate(role: role, company: s.company(i), tier: "mid", state: &s, data: d)
                    s.people[p.id] = p; pid = p.id
                }
                XCTAssertEqual(g.hire(personID: pid, companyID: i, monthlyWage: g.state.people[pid]!.askingMonthlyWage * pay), .ok)
            }
            _ = g.openCompany(companyID: i)
            return (g, i)
        }()
        let co = try XCTUnwrap(e.state.company(id))
        XCTAssertEqual(e.state.staff(of: co).count, 2)
        let country = try XCTUnwrap(e.data.countries["UK"])
        let f = Payroll.averageFactor(e.state.payrollMembers(of: co), country: country)
        let wages = e.state.staff(of: co).reduce(0) { $0 + $1.monthlyWage }
        let cost = e.state.staff(of: co).reduce(0) { $0 + $1.monthlyWage * country.payrollFactor(monthlyWage: $1.monthlyWage) }
        XCTAssertEqual(f, cost / wages, accuracy: 1e-9, "wage-weighted, from the real people")
    }
}
