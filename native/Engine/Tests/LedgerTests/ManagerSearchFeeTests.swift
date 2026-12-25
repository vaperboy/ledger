import XCTest
import GameCore
import Finance
import Businesses
import Simulation

final class ManagerSearchFeeTests: XCTestCase {
    private func game(_ country: String = "UK") throws -> (GameEngine, Int) {
        var e = try GameEngine.newTestGame(countryCode: country, playerName: "T", seed: 7)
        e.update { s, _, _ in Ledger.move(&s, 500_000_000, why: "Test funds") }
        guard case .success(let id) = e.startCompany(tradeID: "cafe", cityID: e.state.player.cityID) else { throw SetupFailure("no cafe") }
        return (e, id)
    }

    private func companyCash(_ e: GameEngine, _ id: Int) -> Double { e.state.cash }

    func testSearchChargesTheReferenceFeeToTheCompany() throws {
        for country in ["UK", "US", "JP"] {
            var (e, id) = try game(country)
            let fee = ManagerModel.searchFee(currency: e.homeCurrency)
            let before = companyCash(e, id)
            XCTAssertNotNil(e.searchManagers(companyID: id))
            XCTAssertEqual(before - companyCash(e, id), jsRound(fee), accuracy: 0.5, country)
            XCTAssertEqual(fee, e.homeCurrency.scaledPrice(15000), country)
            XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
        }
    }

    func testNoSecondCopyOfTheFeeLiteral() throws {
        let native = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        var hits: [String] = []
        for dir in ["Engine/Sources/Businesses", "App/Ledger/Features"] {
            guard let walker = FileManager.default.enumerator(at: native.appendingPathComponent(dir), includingPropertiesForKeys: nil) else { continue }
            for case let url as URL in walker where url.pathExtension == "swift" {
                let name = url.lastPathComponent
                let isManager = dir.hasPrefix("Engine") ? name.hasPrefix("Manager") : true
                guard isManager, let text = try? String(contentsOf: url, encoding: .utf8) else { continue }
                for (n, line) in text.components(separatedBy: "\n").enumerated() where line.contains("scaledPrice(15000)") && !line.contains("static func searchFee") {
                    hits.append("\(name):\(n + 1)")
                }
            }
        }
        hits.removeAll { $0.hasPrefix("CompanyFranchise.swift") }
        XCTAssertTrue(hits.isEmpty, "Use ManagerModel.searchFee(currency:) instead: \(hits)")
    }

    func testFeeIsFifteenThousandAtTheReferenceLevel() throws {
        let (e, _) = try game()
        XCTAssertEqual(ManagerModel.searchFee(currency: e.homeCurrency), e.homeCurrency.scaledPrice(15000))
    }

    func testThePaidShortlistIsKeptOnTheCompany() throws {
        var (e, id) = try game()
        let found = try XCTUnwrap(e.searchManagers(companyID: id))
        XCTAssertEqual(e.successorCandidates(companyID: id).map { $0.id }, found.map { $0.id })
        XCTAssertTrue(e.hasManagerShortlist(companyID: id))
    }

    func testHiringFromTheShortlistClearsIt() throws {
        var (e, id) = try game()
        let found = try XCTUnwrap(e.searchManagers(companyID: id))
        XCTAssertEqual(e.hireManager(personID: found[0].id, companyID: id, monthlyWage: found[0].askingMonthlyWage * 1.2), .ok)
        XCTAssertTrue(e.successorCandidates(companyID: id).isEmpty)
        XCTAssertFalse(e.hasManagerShortlist(companyID: id))
    }

    func testTheChanceOfAYesFollowsThePayAndTheAnswer() throws {
        var (e, id) = try game()
        let found = try XCTUnwrap(e.searchManagers(companyID: id))
        let person = found[0]
        let before = e.state
        func chance(_ wage: Double) throws -> Double { try XCTUnwrap(e.hireYesChance(post: .manager, companyID: id, personID: person.id, monthlyWage: wage)) }
        let ask = person.askingMonthlyWage
        XCTAssertEqual(try chance(ask * 0.5), 0)
        XCTAssertEqual(try chance(ask * 3), 1)
        XCTAssertLessThanOrEqual(try chance(ask * 0.9), try chance(ask))
        XCTAssertEqual(e.state.week, before.week)
        XCTAssertEqual(e.state.people[person.id]?.value("neg").isNull, true)
        XCTAssertEqual(e.hireOffer(post: .manager, companyID: id, personID: person.id, monthlyWage: ask * 3), .hired)
        XCTAssertNil(e.hireYesChance(post: .manager, companyID: id, personID: person.id, monthlyWage: ask))
    }

    func testTheCvLineUsesPlainWords() {
        XCTAssertEqual(GameEngine.cvImpression(claimed: 80, experience: 7), "Says: very good \u{00B7} 7 years")
        XCTAssertEqual(GameEngine.cvImpression(claimed: 55, experience: 1), "Says: good \u{00B7} 1 year")
        XCTAssertEqual(GameEngine.cvImpression(claimed: 10, experience: nil), "Says: a beginner")
    }
}
