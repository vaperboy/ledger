import XCTest
import GameCore
import Countries
import Finance
import Employees
@testable import Businesses
@testable import Simulation
@testable import Events

final class QuestionReadsTests: XCTestCase {
    private func shopWithWorker() throws -> (GameEngine, Int, Int) {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: 7)
        e.update { s, _, _ in Ledger.move(&s, 80_000_000, why: "Test funds") }
        guard case .success(let id) = e.startCompany(tradeID: "cafe", cityID: e.state.player.cityID) else { throw SetupFailure("no company") }
        var days = 0
        while e.state.company(id)?.status != .open, days < 60 * 7 { e.nextDay(); days += 1 }
        e.update { s, _, _ in
            s.rest["ownHrsFixed"] = true
            if [nil, "office"].contains(s.premises(ofBusiness: id).kind) { s.growPremises(businessID: id, toSquareMetres: 900) }
        }
        var personID = 0
        e.update { s, d, _ in
            let p = Hiring.generateCandidate(role: "barista", company: s.company(id), tier: "mid", state: &s, data: d)
            s.people[p.id] = p
            personID = p.id
        }
        let wage = e.state.people[personID]!.askingMonthlyWage * 1.5
        XCTAssertEqual(e.hire(personID: personID, companyID: id, monthlyWage: wage), .ok)
        return (e, id, personID)
    }

    private func wage(_ e: GameEngine, _ company: Int, _ person: Int) -> Double {
        e.state.staff(ofBusiness: company).first { $0.id == person }?.monthlyWage ?? 0
    }

    func testThePayFiguresAreWhatGivingTheRaisePays() throws {
        var (e, company, person) = try shopWithWorker()
        e.update { s, d, _ in ContractTalk.employeeAsks(&s, companyIndex: s.companyIndex(company)!, staffID: person, topic: .payRise, data: d) }
        let message = try XCTUnwrap(e.state.messages.last { $0.actionID == "staffx" })
        let request = try XCTUnwrap(e.payRequest(messageID: message.id))
        XCTAssertEqual(request.personID, person)
        XCTAssertEqual(request.current, wage(e, company, person))
        XCTAssertGreaterThan(request.more, 0)
        XCTAssertEqual(request.choices.map { $0.kind }, [.give, .wait(weeks: ContractTalk.delayWeeks), .refuse])
        XCTAssertNil(request.managerName)
        XCTAssertTrue(e.answer(messageID: message.id, option: 0))
        XCTAssertEqual(wage(e, company, person), request.proposed)
        XCTAssertNil(e.payRequest(messageID: message.id))
    }

    func testAQuestionSaysWhatHappensWithoutAnAnswer() throws {
        var (e, company, person) = try shopWithWorker()
        e.update { s, d, _ in ContractTalk.employeeAsks(&s, companyIndex: s.companyIndex(company)!, staffID: person, topic: .payRise, data: d) }
        let message = try XCTUnwrap(e.state.messages.last { $0.actionID == "staffx" })
        XCTAssertEqual(e.noAnswerLine(messageID: message.id), "the request was turned down and morale suffers.")
        XCTAssertNil(e.noAnswerLine(messageID: -1))
    }

    func testAQuestionSaysWhichAnswerIsChosenWhenNobodyAnswers() throws {
        var (e, company, person) = try shopWithWorker()
        e.update { s, d, _ in ContractTalk.employeeAsks(&s, companyIndex: s.companyIndex(company)!, staffID: person, topic: .payRise, data: d) }
        let message = try XCTUnwrap(e.state.messages.last { $0.actionID == "staffx" })
        XCTAssertEqual(e.noAnswer(messageID: message.id), .picks(try XCTUnwrap(message.options.last)["label"].string))
        XCTAssertNil(e.noAnswer(messageID: -1))
    }

    func testEveryQuestionThatCanLapseHasPlainWords() {
        for (id, words) in NoAnswer.plain {
            XCTAssertNotNil(EventCatalogue.definition(id), id)
            XCTAssertTrue(words.hasSuffix(".") && !words.hasPrefix("Nobody"), id)
        }
        for definition in CodeEvents.definitions {
            guard case .choice = definition.ignoreOutcome.kind else {
                XCTAssertNotNil(NoAnswer.plain[definition.id], definition.id)
                continue
            }
        }
    }

    func testASoldCompanySaysWhatWasPaidAndWhatCameToYou() throws {
        var (e, company, _) = try shopWithWorker()
        e.update { s, d, c in Shareholders.sellOut(&s, s.companyIndex(company)!, why: "The owners voted to sell", data: d, context: c) }
        let message = try XCTUnwrap(e.state.messages.last { $0.title.hasSuffix(" is sold") })
        let data = message.value("data")
        XCTAssertGreaterThan(data["price"].double, 0)
        XCTAssertEqual(data["mine"].double, (data["price"].double * data["own"].double / 100).rounded(), accuracy: 1)
        XCTAssertEqual(data["why"].string, "The owners voted to sell")
    }
}
