import XCTest
import GameCore
import Finance
import Businesses
@testable import Simulation

final class SecuredLoanTests: XCTestCase {
    private let building = AssetRef(kind: .building, id: 501)
    private let machine = AssetRef(kind: .equipment, id: 502)
    private let van = AssetRef(kind: .vehicle, id: 503)

    private func player() throws -> GameEngine {
        var e = try GameEngine.newGame(countryCode: "UK", playerName: "Tester", seed: 5)
        e.update { s, _, _ in
            s.loans.removeAll(); s.credit = 90
            try? s.holdings.add(HoldingRecord(ref: building, owner: s.playerOwner, detail: ["value": .number(2_000_000), "insured": .bool(true)]))
            try? s.holdings.add(HoldingRecord(ref: machine, owner: s.playerOwner, usedBy: nil, detail: ["line": .string("oven"), "rec": .object(["bv": .number(100_000)])]))
            try? s.holdings.add(HoldingRecord(ref: van, owner: s.playerOwner, detail: ["bv": .number(50_000)]))
        }
        return e
    }

    func testABuildingCanBeMortgagedUpToSeventyPercentOfItsValue() throws {
        let e = try player()
        XCTAssertEqual(e.loanOffer(kind: "secured", amount: 1, security: building).maximum, 1_400_000, accuracy: 0.5)
    }

    func testMachinesAndVehiclesAreSecurityToo() throws {
        let e = try player()
        XCTAssertEqual(e.loanOffer(kind: "secured", amount: 1, security: machine).maximum, 70_000, accuracy: 0.5)
        XCTAssertEqual(e.loanOffer(kind: "secured", amount: 1, security: van).maximum, 35_000, accuracy: 0.5)
    }

    func testABuildingThatSecuresALoanMustBeInsured() throws {
        var e = try player()
        e.update { s, _, _ in XCTAssertTrue(s.setInsurance(on: building, insured: false)) }
        XCTAssertEqual(e.loanOffer(kind: "secured", amount: 1, security: building).maximum, 0)
        XCTAssertTrue(e.loanAssessment(kind: "secured", security: building).refusal?.contains("insured") ?? false)
        let docs = LoanDocuments(fullName: "Tester")
        guard case .refused(let why) = e.applyForLoan(kind: "secured", amount: 100_000, termMonths: 60, security: building, documents: docs, agreed: true) else { return XCTFail("refused") }
        XCTAssertTrue(why.contains("insured"))
        e.update { s, _, _ in XCTAssertTrue(s.setInsurance(on: building, insured: true)) }
        XCTAssertGreaterThan(e.loanOffer(kind: "secured", amount: 1, security: building).maximum, 0)
    }

    func testInsuranceCannotBeDroppedWhileALoanIsSecuredOnTheBuilding() throws {
        var e = try player()
        let docs = LoanDocuments(fullName: "Tester")
        guard case .approved(let loanID, _, _) = e.applyForLoan(kind: "secured", amount: 500_000, termMonths: 60, security: building, documents: docs, agreed: true) else { return XCTFail("approved") }
        e.update { s, _, _ in
            XCTAssertFalse(s.canDropInsurance(on: building))
            XCTAssertFalse(s.setInsurance(on: building, insured: false))
            XCTAssertTrue(s.holdings.record(building)?.isInsured ?? false)
        }
        e.update { s, _, ctx in
            s.cash += 10_000_000
            XCTAssertTrue(Banking.repay(loanID: loanID, amount: 10_000_000, state: &s, context: ctx))
            XCTAssertTrue(s.setInsurance(on: building, insured: false))
        }
    }

    func testALoanOnABuildingLowersWhatIsLeftToBorrowOnIt() throws {
        var e = try player()
        let docs = LoanDocuments(fullName: "Tester")
        guard case .approved(let loanID, _, _) = e.applyForLoan(kind: "secured", amount: 1_000_000, termMonths: 60, security: building, documents: docs, agreed: true) else { return XCTFail("approved") }
        let loan = try XCTUnwrap(e.state.loans.first { $0.id == loanID })
        XCTAssertEqual(loan.kind, "secured")
        XCTAssertEqual(loan.security, building)
        XCTAssertEqual(e.loanOffer(kind: "secured", amount: 1, security: building).maximum, 400_000, accuracy: 0.5)
        guard case .refused = e.applyForLoan(kind: "secured", amount: 500_000, termMonths: 60, security: building, documents: docs, agreed: true) else { return XCTFail("over the limit") }
    }

    func testASecuredLoanNeedsSomethingTheOwnerHolds() throws {
        var e = try player()
        e.update { s, _, _ in try? s.holdings.add(HoldingRecord(ref: AssetRef(kind: .building, id: 900), owner: .venture(3), detail: ["value": .number(9_000_000), "insured": .bool(true)])) }
        XCTAssertEqual(e.loanOffer(kind: "secured", amount: 1, security: AssetRef(kind: .building, id: 900)).maximum, 0, "not the player's")
        XCTAssertEqual(e.loanOffer(kind: "secured", amount: 1, security: AssetRef(kind: .building, id: 12345)).maximum, 0, "not held at all")
        XCTAssertEqual(e.loanOffer(kind: "secured", amount: 1).maximum, 0, "nothing chosen")
    }

    func testSecuredLoansDoNotUseUpTheUnsecuredLimit() throws {
        var e = try player()
        let before = e.loanOffer(kind: "cons", amount: 1).maximum
        let docs = LoanDocuments(fullName: "Tester")
        guard case .approved = e.applyForLoan(kind: "secured", amount: 500_000, termMonths: 60, security: building, documents: docs, agreed: true) else { return XCTFail("approved") }
        XCTAssertEqual(e.loanOffer(kind: "cons", amount: 1).maximum, before, accuracy: 0.5)
    }

    func testEquipmentFinanceIsALoanSecuredOnTheMachine() throws {
        var e = try GameEngine.newGame(countryCode: "UK", playerName: "T", seed: 7)
        e.update { s, _, _ in Ledger.move(&s, 60_000_000, why: "Test funds") }
        guard case .success(let id) = e.startCompany(tradeID: "cafe", cityID: e.state.player.cityID) else { return XCTFail("start") }
        let machine = try XCTUnwrap(e.equipmentNeeds(companyID: id).first { !$0.isVehicle && !$0.isSoftware && $0.kind != "svc" })
        let offer = try XCTUnwrap(e.equipmentOffers(companyID: id, equipmentID: machine.equipmentID).first { $0.cls == 2 })
        XCTAssertEqual(e.buyEquipmentItem(companyID: id, equipmentID: machine.equipmentID, offer: offer, quantity: 5, payment: .finance), .ok)
        let loan = try XCTUnwrap(e.state.loans.last { $0.kind == "secured" })
        let ref = try XCTUnwrap(loan.security)
        XCTAssertEqual(ref.kind, .equipment)
        XCTAssertEqual(e.state.holdings.record(ref)?.usedBy, id)
        XCTAssertNil(loan.raw["co"])
    }
}
