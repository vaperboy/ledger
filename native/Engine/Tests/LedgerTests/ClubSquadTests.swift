import XCTest
import Finance
import GameCore
import Businesses
import Simulation

final class ClubSquadTests: XCTestCase {
    private func club() throws -> (GameEngine, Int) {
        var e = try SpecialTradesTests.engine("NO")
        var id = 0
        if case .ok(let made) = e.foundClub(countryCode: "NO", allowRetired: true) { id = made } else { XCTFail("no club") }
        return (e, id)
    }

    private func total(_ list: [FootballModel.Player]) -> Double { list.reduce(0) { $0 + $1.points } }

    func testAnOldSaveGetsTheSameSquadEveryTimeWithoutRandomDraws() throws {
        let (e, id) = try club()
        XCTAssertTrue(e.state.company(id)!.value("fm")["pl"].isNull)
        let a = e.clubSquad(companyID: id), b = e.clubSquad(companyID: id)
        XCTAssertEqual(a, b)
        XCTAssertEqual(a.count, 20)
        XCTAssertEqual(Set(a.map(\.number)).count, 20)
        XCTAssertEqual(Set(a.compactMap(\.face)).count, 20)
        XCTAssertTrue(a.allSatisfy { $0.wage > 0 && $0.weeksLeft > 0 && $0.age >= 17 })
    }

    func testTheSquadKeepsTheStrengthAndWageBill() throws {
        var (e, id) = try club()
        let before = try XCTUnwrap(e.clubSummary(companyID: id))
        let generated = total(e.clubSquad(companyID: id))
        SpecialTradesTests.play(&e, days: 7)
        XCTAssertFalse(e.state.company(id)!.value("fm")["pl"].isNull)
        XCTAssertEqual(total(e.clubSquad(companyID: id)), generated, accuracy: 1e-6)
        let after = try XCTUnwrap(e.clubSummary(companyID: id))
        XCTAssertEqual(e.clubSquad(companyID: id).reduce(0) { $0 + $1.wage }, after.wageShare * after.yearlyRevenue / 52, accuracy: 1)
        XCTAssertEqual(after.wageShare, before.wageShare)
    }

    func testSigningAddsANamedPlayerAndSellingRemovesOne() throws {
        var (e, id) = try club()
        for _ in 0..<60 where e.transferWindow(companyID: id).name == nil { SpecialTradesTests.play(&e, days: 7) }
        let before = e.clubSquad(companyID: id)
        XCTAssertEqual(e.signPlayer(companyID: id, tier: 2), .ok)
        let signed = e.clubSquad(companyID: id)
        XCTAssertEqual(signed.count, before.count + 1)
        XCTAssertEqual(total(signed), total(before) + FootballModel.tiers[2].strength, accuracy: 1e-6)
        let star = try XCTUnwrap(signed.max { $0.id < $1.id })
        XCTAssertFalse(star.name.isEmpty)
        e.update { s, _, _ in
            s.addMessage(kind: "ask", from: "Club", title: "Bid", body: "", companyID: id, tone: "n", status: "open", options: [.option("Sell"), .option("Keep")],
                         action: "club24", data: .object(["who": .string(star.name), "pid": .number(Double(star.id)), "to": "B", "fee": 500, "pts": 5, "xw": 0.01]), expiresWeek: s.week + 2)
            FootballModel.answerBid(&s, message: s.messages.first { $0.title == "Bid" }!, option: 0)
        }
        let sold = e.clubSquad(companyID: id)
        XCTAssertFalse(sold.contains { $0.id == star.id })
        XCTAssertEqual(total(sold), total(signed) - 5, accuracy: 1e-6)
    }

    func testTheWinChanceAndTicketPriceComeFromTheMatchModel() throws {
        var (e, id) = try club()
        for _ in 0..<12 where e.clubNextFixture(companyID: id) == nil { SpecialTradesTests.play(&e, days: 7) }
        let next = try XCTUnwrap(e.clubNextFixture(companyID: id))
        XCTAssertGreaterThan(next.winChance, 0)
        XCTAssertLessThan(next.winChance, 1)
        let low = try XCTUnwrap(e.clubGate(companyID: id, level: -1)), high = try XCTUnwrap(e.clubGate(companyID: id, level: 1))
        XCTAssertEqual(low.price, FootballModel.ticketPrice(countryCode: "NO", tickets: -1), accuracy: 1)
        XCTAssertGreaterThan(high.price, low.price)
    }

    func testEveryLeagueHasATicketPrice() throws {
        let e = try SpecialTradesTests.engine("NO")
        for c in e.leagueCountries() {
            XCTAssertNotEqual(FootballModel.ticketPrice(countryCode: c.code, tickets: 0), FootballModel.ticketPrice(countryCode: "none", tickets: 0), c.code)
        }
    }

    func testASigningCostsTheFeeAndABidPaysOnce() throws {
        var (e, id) = try club()
        for _ in 0..<60 where e.transferWindow(companyID: id).name == nil { SpecialTradesTests.play(&e, days: 7) }
        let fee = e.signingFee(companyID: id, tier: 2)
        XCTAssertGreaterThan(fee, 1)
        let before = e.clubSquad(companyID: id)
        e.update { s, _, _ in Ledger.move(&s, fee - 1 - s.cash, why: "Test cash") }
        XCTAssertEqual(e.signPlayer(companyID: id, tier: 2), .cash)
        XCTAssertEqual(e.state.cash, fee - 1, accuracy: 0.01)
        XCTAssertEqual(e.clubSquad(companyID: id).count, before.count)
        e.update { s, _, _ in Ledger.move(&s, 1, why: "Test cash") }
        XCTAssertEqual(e.signPlayer(companyID: id, tier: 2), .ok)
        XCTAssertEqual(e.state.cash, 0, accuracy: 0.01)
        e.update { s, _, _ in
            s.addMessage(kind: "ask", from: "Club", title: "Bid", body: "", companyID: id, tone: "n", status: "open", options: [.option("Sell"), .option("Keep")],
                         action: "club24", data: .object(["who": "A", "to": "B", "fee": 500, "pts": 5, "xw": 0.01]), expiresWeek: s.week + 2)
            let bid = s.messages.first { $0.title == "Bid" }!
            FootballModel.answerBid(&s, message: bid, option: 0)
            FootballModel.answerBid(&s, message: s.messages.first { $0.title == "Bid" }!, option: 0)
        }
        XCTAssertEqual(e.state.cash, 500, accuracy: 0.01)
    }
}
