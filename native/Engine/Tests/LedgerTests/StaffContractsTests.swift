import XCTest
import GameCore
import Countries
import Employees
import Finance
import Businesses
@testable import Events
import Simulation

final class StaffContractsTests: XCTestCase {
    private func game() throws -> (GameEngine, Int) {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: 4)
        e.update { s, _, _ in Ledger.move(&s, 60_000_000, why: "Test funds") }
        guard case .success(let id) = e.startCompany(tradeID: "cafe", cityID: e.state.player.cityID) else { throw SetupFailure("no company") }
        return (e, id)
    }

    private func member(_ s: inout GameState, role: String, wage: Double = 300_000) -> StaffMember {
        var m = StaffMember(raw: [:])
        m.id = s.makeID(); m.role = role; m.monthlyWage = wage; m.hiredWeek = s.week
        return m
    }

    func testEveryEmployeeIsAContractHeldByThePlayerAndUsedByABusiness() throws {
        var (e, id) = try game()
        var pid = 0
        e.update { s, _, _ in
            let i = s.companyIndex(id)!
            let m = member(&s, role: "waiter")
            pid = m.id
            s[staffAt: i].append(m)
        }
        let record = try XCTUnwrap(e.state.holdings.record(AssetRef(kind: .employmentContract, id: pid)))
        XCTAssertEqual(record.owner, e.state.playerOwner)
        XCTAssertEqual(record.usedBy, id)
        XCTAssertEqual(e.state.staff(ofBusiness: id).map { $0.id }, [pid])
        XCTAssertNil(e.state.company(id)?.raw["staff"])
        XCTAssertNil(e.state.company(id)?.raw["mgrWage"])
        XCTAssertNil(e.state.company(id)?.raw["mgrBonus"])
    }

    func testStaffEditsWriteBackToTheContracts() throws {
        var (e, id) = try game()
        var pid = 0
        e.update { s, _, _ in
            let i = s.companyIndex(id)!
            let m = member(&s, role: "waiter")
            pid = m.id
            s[staffAt: i].append(m)
            s[staffAt: i][0].noticeWeeks = 6
        }
        XCTAssertEqual(e.state.staff(ofBusiness: id).first { $0.id == pid }?.noticeWeeks, 6)
        e.update { s, _, _ in s[staffAt: s.companyIndex(id)!] = [] }
        XCTAssertTrue(e.state.staff(ofBusiness: id).isEmpty)
        XCTAssertFalse(e.state.holdings.contains(AssetRef(kind: .employmentContract, id: pid)))
    }

    func testAManagerIsAStaffContractWithAManagerRoleAndOnlyOnePerBusiness() throws {
        var (e, id) = try game()
        e.update { s, _, _ in
            s.appointManager(personID: 8001, ofBusiness: id, monthlyWage: 500_000, profitShare: 0.05)
            s.appointManager(personID: 8002, ofBusiness: id, monthlyWage: 600_000)
        }
        let managers = e.state.holdings.used(by: id, kind: .employmentContract).filter { StaffMember(raw: $0.detail).isManager }
        XCTAssertEqual(managers.map { $0.ref.id }, [8002])
        XCTAssertEqual(e.state.company(id)?.managerID, 8002)
        XCTAssertEqual(e.state.managerWage(ofBusiness: id), 600_000)
        XCTAssertEqual(e.state.managerProfitShare(ofBusiness: id), 0)
        XCTAssertFalse(e.state.staff(ofBusiness: id).contains { $0.isManager })
        e.update { s, _, _ in s.clearManager(ofBusiness: id) }
        XCTAssertNil(e.state.company(id)?.managerID)
        XCTAssertNil(e.state.managerContract(ofBusiness: id))
        XCTAssertEqual(e.state.managerWage(ofBusiness: id), 0)
    }

    func testManagerPayIsPaidLikeOtherStaff() throws {
        var (e, id) = try game()
        e.update { s, _, _ in
            let m = member(&s, role: "waiter", wage: 400_000)
            s[staffAt: s.companyIndex(id)!].append(m)
            s.appointManager(personID: s.makeID(), ofBusiness: id, monthlyWage: 900_000)
        }
        let s = e.state
        let co = try XCTUnwrap(s.company(id))
        let country = World(state: s, data: e.data).country(co)
        let both = Payroll.weeklyCost(s.payrollMembers(of: co), country: country)
        let staffOnly = Payroll.weeklyCost(s.staff(of: co), country: country)
        XCTAssertGreaterThan(both, staffOnly)
        XCTAssertEqual(both - staffOnly, 900_000 * 12 / 52 * country.payrollFactor(monthlyWage: 900_000), accuracy: 0.01)
    }

    func testHeadOfficeStaffAreContractsWithoutABusiness() throws {
        var (e, id) = try game()
        e.update { s, _, _ in
            s.hireHeadOfficeStaff(personID: 8100, role: "pa", name: "Assistant", monthlyWage: 250_000)
            let m = member(&s, role: "waiter")
            s[staffAt: s.companyIndex(id)!].append(m)
        }
        let record = try XCTUnwrap(e.state.holdings.record(AssetRef(kind: .employmentContract, id: 8100)))
        XCTAssertNil(record.usedBy)
        XCTAssertEqual(record.owner, e.state.playerOwner)
        XCTAssertTrue(e.state.hasHeadOffice("pa"))
        XCTAssertEqual(e.state.allStaffContracts.count, 2)
        XCTAssertEqual(e.state.staff(ofBusiness: id).count, 1)
    }

    func testThePlayerPayrollCoversEveryBusinessAndTheHeadOffice() throws {
        var (e, id) = try game()
        e.update { s, _, _ in
            s[staffAt: s.companyIndex(id)!].append(member(&s, role: "waiter"))
            s.hireHeadOfficeStaff(personID: 8100, role: "pa", name: "Assistant", monthlyWage: 250_000)
        }
        let withOffice = PlayerPayroll.weeklyCost(e.state, data: e.data)
        let business = PlayerPayroll.weeklyCost(e.state, businessID: id, data: e.data)
        let office = PlayerPayroll.headOfficeWeeklyCost(e.state, data: e.data)
        XCTAssertGreaterThan(business, 0)
        XCTAssertGreaterThan(office, 0)
        XCTAssertEqual(withOffice, business + office, accuracy: 0.01)
    }

    func testSellingABusinessHandsItsContractsToTheBuyer() throws {
        var (e, id) = try game()
        var pid = 0
        e.update { s, _, _ in
            let m = member(&s, role: "waiter")
            pid = m.id
            s[staffAt: s.companyIndex(id)!].append(m)
            s.appointManager(personID: 8200, ofBusiness: id, monthlyWage: 700_000)
            s.handContractsToBuyer(ofBusiness: id, buyer: .venture(77))
        }
        for ref in [AssetRef(kind: .employmentContract, id: pid), AssetRef(kind: .employmentContract, id: 8200)] {
            let record = try XCTUnwrap(e.state.holdings.record(ref))
            XCTAssertEqual(record.owner, .venture(77))
            XCTAssertNil(record.usedBy)
        }
        XCTAssertTrue(e.state.staff(ofBusiness: id).isEmpty)
        XCTAssertNil(e.state.company(id)?.managerID)
        XCTAssertTrue(e.state.allStaffContracts.isEmpty)
    }

    func testSellingACompanyEndsItsContractsOnThePlayersPayroll() throws {
        var (e, id) = try game()
        var pid = 0
        e.update { s, d, fc in
            let m = member(&s, role: "waiter")
            pid = m.id
            s[staffAt: s.companyIndex(id)!].append(m)
            s.people[pid] = Person(raw: ["id": .number(Double(pid)), "name": .string("Sam"), "hired": .number(Double(id))])
            _ = CompanySale.complete(&s, companyIndex: s.companyIndex(id)!, buyer: "A rival", price: 1_000_000, data: d, context: fc)
        }
        XCTAssertTrue(e.state.staff(ofBusiness: id).isEmpty)
        XCTAssertFalse(e.state.holdings.contains(AssetRef(kind: .employmentContract, id: pid)))
        XCTAssertEqual(e.state.people[pid]?.employerID, 0)
    }

    func testMovingContractsBetweenBusinessesKeepsTheManagerOut() throws {
        var (e, id) = try game()
        var other = 0
        e.update { s, _, _ in
            var co = s.companies[s.companyIndex(id)!]
            co.id = s.makeID()
            other = co.id
            s.companies.append(co)
            let m = member(&s, role: "waiter")
            s[staffAt: s.companyIndex(id)!].append(m)
            s.appointManager(personID: 8300, ofBusiness: id, monthlyWage: 700_000)
            s.moveContracts(from: id, to: other)
        }
        XCTAssertEqual(e.state.staff(ofBusiness: other).count, 1)
        XCTAssertEqual(e.state.managerContract(ofBusiness: id)?.id, 8300)
        XCTAssertNil(e.state.managerContract(ofBusiness: other))
    }

    func testClosingABusinessPaysNoticeAndSeveranceAsBefore() throws {
        var (e, id) = try game()
        var pid = 0
        e.update { s, _, _ in
            var m = member(&s, role: "waiter")
            m.hiredWeek = s.week - 260
            pid = m.id
            s[staffAt: s.companyIndex(id)!].append(m)
        }
        let quote = try XCTUnwrap(Dismissal.quote(e.state, companyID: id, staffID: pid, reason: .redundancy, data: e.data))
        XCTAssertGreaterThan(quote.severance, 0)
        let before = e.state.cash
        e.update { s, d, _ in _ = Dismissal.dismiss(&s, companyID: id, staffID: pid, reason: .redundancy, data: d) }
        XCTAssertTrue(e.state.staff(ofBusiness: id).isEmpty)
        XCTAssertLessThan(e.state.cash, before)
    }

    func testAStaffMemberSavedWithTheOldLocationKeysStillLoads() throws {
        var (e, id) = try game()
        var pid = 0
        e.update { s, _, _ in
            let i = s.companyIndex(id)!
            var m = member(&s, role: "waiter")
            pid = m.id
            m.raw["loc"] = .number(123)
            m.raw["own"] = .bool(true)
            var list = s[staffAt: i]
            list.append(m)
            s[staffAt: i] = list
        }
        let back = try JSONDecoder().decode(GameState.self, from: JSONEncoder().encode(e.state))
        let loaded = try XCTUnwrap(back.staff(ofBusiness: id).first { $0.id == pid })
        XCTAssertEqual(loaded.role, "waiter")
        XCTAssertEqual(loaded.monthlyWage, 300_000)
    }
}
