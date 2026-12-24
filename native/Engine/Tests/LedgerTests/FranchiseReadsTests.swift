import XCTest
import GameCore
import Countries
import Finance
import Businesses
import Employees
@testable import Events
import Simulation

final class FranchiseReadsTests: XCTestCase {
    private func franchisor() throws -> (GameEngine, Int, Int) {
        var e = try ScenarioTests.engine("UK")
        let cafe = ScenarioTests.start(&e, "cafe")
        e.update { s, _, _ in
            let i = s.companyIndex(cafe)!
            s.companies[i].status = .open
            PlayerLevel.award(&s, PlayerLevel.threshold(LevelGates.level(.franchise)))
            _ = Payments.injectCash(&s, companyID: cafe, amount: 5_000_000)
        }
        XCTAssertEqual(e.startFranchise(companyID: cafe), .ok)
        let city = e.data.countries["UK"]!.cities[0].id
        e.update { s, _, _ in
            let i = s.companyIndex(cafe)!
            var f = s.companies[i].value("fr")
            f["app"] = .array([.object(["id": 900001, "name": "Theo Grant", "city": .string(city), "capital": 100_000_000, "skill": 70,
                                        "exp": 6, "pers": "eager", "age": 34, "pat": 4])])
            s.companies[i].set("fr", f)
        }
        return (e, cafe, 900001)
    }

    func testOutlookMatchesWhatTheOfferReallyGets() throws {
        let (e, cafe, applicant) = try franchisor()
        for royalty in [0.04, 0.06, 0.10] {
            var terms = e.standardTalkTerms(companyID: cafe)
            terms.royalty = royalty
            let outlook = try XCTUnwrap(e.franchiseOutlook(companyID: cafe, applicantID: applicant, terms: terms))
            var trial = e
            let result = try XCTUnwrap(trial.offerToApplicant(companyID: cafe, applicantID: applicant, terms: terms))
            XCTAssertEqual(outlook.chance, result.signed ? 1 : 0)
        }
    }

    func testPaysNowIsTheFeeReceivedOnSigning() throws {
        var (e, cafe, applicant) = try franchisor()
        var terms = e.standardTalkTerms(companyID: cafe)
        terms.royalty = 0.04
        let outlook = try XCTUnwrap(e.franchiseOutlook(companyID: cafe, applicantID: applicant, terms: terms))
        XCTAssertEqual(outlook.chance, 1)
        let before = e.state.cash
        XCTAssertEqual(e.offerToApplicant(companyID: cafe, applicantID: applicant, terms: terms)?.signed, true)
        XCTAssertEqual(e.state.cash - before, outlook.paysNow, accuracy: 1)
    }

    func testDeclineRemovesOnlyThatApplicant() throws {
        var (e, cafe, applicant) = try franchisor()
        XCTAssertFalse(e.declineFranchiseApplicant(companyID: cafe, applicantID: 1))
        XCTAssertTrue(e.declineFranchiseApplicant(companyID: cafe, applicantID: applicant))
        XCTAssertTrue(e.franchiseApplicants(companyID: cafe).isEmpty)
        XCTAssertTrue(e.franchiseSystem(companyID: cafe)["units"].array.isEmpty)
    }

    func testApplicantFaceStaysTheSameAndTheSaveIsUntouched() throws {
        let (e, cafe, applicant) = try franchisor()
        let face = try XCTUnwrap(e.franchiseApplicantFace(companyID: cafe, applicantID: applicant))
        XCTAssertEqual(e.franchiseApplicantFace(companyID: cafe, applicantID: applicant), face)
        XCTAssertNotNil(FaceKey(face))
    }

    func testUnitIncomeIsRoyaltyOnItsSales() throws {
        var (e, cafe, _) = try franchisor()
        e.update { s, _, _ in
            let i = s.companyIndex(cafe)!
            var f = s.companies[i].value("fr")
            f["units"] = .array([.object(["id": 7, "rev": 1000, "prof": 200, "roy": 0.06, "supp": 0, "share": 0])])
            s.companies[i].set("fr", f)
        }
        XCTAssertEqual(e.franchiseUnitIncome(companyID: cafe, unitID: 7), 60, accuracy: 0.001)
        XCTAssertEqual(e.franchiseUnitIncome(companyID: cafe, unitID: 8), 0)
    }

    func testNameCarriedAbroadIsWhatTheNewCompanyStartsWith() throws {
        var e = try ScenarioTests.engine("UK")
        let cafe = ScenarioTests.start(&e, "cafe")
        e.update { s, _, _ in
            let i = s.companyIndex(cafe)!
            s.companies[i].reputation = 60
            s.companies[i].awareness = 80
            s.companies[i].status = .open
            PlayerLevel.award(&s, PlayerLevel.threshold(LevelGates.level(.abroad)))
        }
        XCTAssertEqual(e.abroadNameCarried(companyID: cafe), 32)
        let option = try XCTUnwrap(e.abroadOptions(companyID: cafe).first)
        let id = try e.expandAbroad(companyID: cafe, countryCode: option.countryCode).get()
        XCTAssertGreaterThanOrEqual(try XCTUnwrap(e.state.company(id)).awareness, 32)
        XCTAssertEqual(e.state.company(id)?.status, .setup)
    }
}
