import XCTest
import Foundation
import GameCore
import Countries
import Finance
import Businesses
import Employees
@testable import Events
import Simulation

final class FranchiseReadsTests: XCTestCase {
    private func franchisor(capital: Int = 100_000_000) throws -> (GameEngine, Int, Int) {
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
            f["app"] = .array([.object(["id": 900001, "name": "Theo Grant", "city": .string(city), "capital": .number(Double(capital)), "skill": 85,
                                        "exp": 6, "pers": "eager", "age": 34, "pat": 4])])
            s.companies[i].set("fr", f)
        }
        return (e, cafe, 900001)
    }

    private func grid(_ e: GameEngine, _ cafe: Int) -> [Franchising.TalkTerms] {
        var out: [Franchising.TalkTerms] = []
        for royalty in [0.04, 0.06, 0.10] {
            for fee in [1.0, 0.5] {
                for help in ["none", "c50"] {
                    var t = e.standardTalkTerms(companyID: cafe)
                    t.royalty = royalty
                    t.feeFactor = fee
                    t.help = help
                    t.profitShare = 0.25
                    out.append(t)
                }
            }
        }
        return out
    }

    func testOutlookMatchesWhatTheOfferReallyGets() throws {
        for capital in [0, 60_000, 100_000_000] {
            let (e, cafe, applicant) = try franchisor(capital: capital)
            let co = try XCTUnwrap(e.state.company(cafe))
            let a = try XCTUnwrap(e.franchiseApplicants(companyID: cafe).first)
            for terms in grid(e, cafe) {
                let outlook = try XCTUnwrap(e.franchiseOutlook(companyID: cafe, applicantID: applicant, terms: terms))
                let margin = Franchising.talkMargin(e.state, company: co, applicant: a, terms: terms, data: e.data, context: e.context)
                XCTAssertEqual(margin >= 0, outlook.yes)
                var trial = e
                let result = try XCTUnwrap(trial.offerToApplicant(companyID: cafe, applicantID: applicant, terms: terms))
                XCTAssertEqual(result.signed, outlook.yes && !outlook.cashShort)
            }
        }
    }

    func testPaysNowIsTheFeeReceivedOnSigning() throws {
        var (e, cafe, applicant) = try franchisor()
        e.update { s, _, _ in
            let i = s.companyIndex(cafe)!
            var f = s.companies[i].value("fr")
            f["brand"] = 100
            f["cmE"] = 10
            s.companies[i].set("fr", f)
        }
        let terms = try XCTUnwrap(grid(e, cafe).first { e.franchiseOutlook(companyID: cafe, applicantID: applicant, terms: $0)?.yes == true && $0.help == "none" })
        let outlook = try XCTUnwrap(e.franchiseOutlook(companyID: cafe, applicantID: applicant, terms: terms))
        let before = e.state.cash
        XCTAssertEqual(e.offerToApplicant(companyID: cafe, applicantID: applicant, terms: terms)?.signed, true)
        XCTAssertGreaterThan(outlook.paysNow, 0)
        XCTAssertEqual(e.state.cash - before, outlook.paysNow, accuracy: 1)
    }

    func testARefusedOfferCostsPatienceUntilTheyWalk() throws {
        var (e, cafe, applicant) = try franchisor(capital: 0)
        let terms = e.standardTalkTerms(companyID: cafe)
        for left in [3, 2, 1] {
            XCTAssertEqual(e.offerToApplicant(companyID: cafe, applicantID: applicant, terms: terms)?.walkedAway, false)
            XCTAssertEqual(e.franchiseApplicants(companyID: cafe).first?.patience, left)
        }
        XCTAssertEqual(e.offerToApplicant(companyID: cafe, applicantID: applicant, terms: terms)?.walkedAway, true)
        XCTAssertTrue(e.franchiseApplicants(companyID: cafe).isEmpty)
    }

    func testReadingIsUncertainAtFirstAndNarrowsWithEachRound() {
        XCTAssertEqual(Franchising.talkReading(margin: 0.1, rounds: 0, bias: 0), .either)
        XCTAssertEqual(Franchising.talkReading(margin: 0.1, rounds: 1, bias: 0), .either)
        XCTAssertEqual(Franchising.talkReading(margin: 0.1, rounds: 2, bias: 0), .likely)
        XCTAssertEqual(Franchising.talkReading(margin: -0.1, rounds: 2, bias: 0), .unlikely)
        XCTAssertEqual(Franchising.talkReading(margin: -0.1, rounds: 0, bias: 1), .likely)
        XCTAssertEqual(Franchising.talkReading(margin: 0.1, rounds: 0, bias: -1), .unlikely)
        XCTAssertEqual(Franchising.talkReading(margin: -1, rounds: 0, bias: 1), .unlikely)
        XCTAssertEqual(Franchising.talkReading(margin: 1, rounds: 0, bias: -1), .likely)
    }

    func testTimeForEveryCountryTrialAbroad() throws {
        var e = try ScenarioTests.engine("UK")
        let cafe = ScenarioTests.start(&e, "cafe")
        e.update { s, _, _ in
            let i = s.companyIndex(cafe)!
            s.companies[i].status = .open
            PlayerLevel.award(&s, PlayerLevel.threshold(LevelGates.level(.abroad)))
        }
        let options = e.abroadOptions(companyID: cafe)
        let start = Date()
        var first: TimeInterval = 0
        for (n, option) in options.enumerated() {
            let trial = try XCTUnwrap(e.abroadTrial(companyID: cafe, countryCode: option.countryCode))
            XCTAssertTrue(trial.weeklyThere().isFinite)
            if n == 0 { first = Date().timeIntervalSince(start) }
        }
        print("ABROAD_TRIALS countries=\(options.count) first=\(first) all=\(Date().timeIntervalSince(start))")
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
