import XCTest
import GameCore
import Countries
import Finance
import Businesses
import Property
@testable import Simulation

final class AwayNoticeTests: XCTestCase {
    private let noPass = PassStanding(season: 1, tier: 0, ready: 0)

    private func fresh(cash: Double = 500_000_000) throws -> GameEngine {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 7)
        e.update { s, _, _ in
            Ledger.set(&s, to: 0)
            s.loans.removeAll()
            s.messages.removeAll()
            s.tax = PersonalTaxYear(raw: ["ytd": 0, "paid": 0, "wage": 0, "div": 0, "ytdDiv": 0, "withheld": 0, "gain": 0, "int": 0, "shield": 0])
            Ledger.move(&s, cash, why: "Test funds")
        }
        return e
    }

    private func pass(_ e: inout GameEngine, days: Int) {
        for _ in 0..<days {
            e.update { s, data, ctx in
                s.day += 1
                if s.day > 6 { s.day = 0; s.week += 1 }
                TaxSettlement.day(&s, data: data, context: ctx)
            }
        }
    }

    private func notices(_ e: GameEngine, _ standing: PassStanding? = nil) -> [AwayNotice] {
        e.awayNotices(pass: standing ?? noPass, today: 100)
    }

    private func tax(_ e: GameEngine) -> AwayNotice? { notices(e).first { $0.page == .tax } }

    func testTheTaxBillIsToldOnceForEachReminderStep() throws {
        var e = try fresh()
        e.update { s, _, ctx in
            TaxBills.accrue(&s, 50_000)
            TaxSettlement.issueBill(&s, context: ctx)
        }
        var seen: [String] = []
        var urgent: [Bool] = []
        for _ in 0...TaxBills.termDays {
            let notice = try XCTUnwrap(tax(e))
            XCTAssertEqual(notice.category, .money)
            XCTAssertTrue(notice.body.hasSuffix("Pay it in Bank."), notice.body)
            if seen.last != notice.keys.first { seen.append(notice.keys[0]); urgent.append(notice.urgent) }
            pass(&e, days: 1)
        }
        XCTAssertEqual(seen.map { $0.split(separator: ".").last.map(String.init) }, ["30", "15", "7", "3", "1"])
        XCTAssertEqual(urgent, [false, false, false, true, true])
        XCTAssertEqual(tax(e)?.title, "Tax bill late")
        e.update { s, _, _ in TaxBills.clear(&s, TaxBills.billDue(s)) }
        XCTAssertNil(tax(e))
    }

    func testFinishedBuildingsAndPermitsAreNamed() throws {
        var e = try fresh()
        e.update { s, _, _ in
            s.note(BuildEffects.message(.constructionDone, name: "the new house in Old Town").text, tone: "good")
            s.note(BuildEffects.message(.permitGranted, name: "the new house in Harbour").text, tone: "good")
            s.note(BuildEffects.message(.crewShort, name: "the new house in Harbour").text, tone: "bad")
        }
        let found = notices(e).filter { $0.category == .property }
        XCTAssertEqual(found.map(\.body).sorted(), ["The new house in Old Town is finished. Open Map to use it.",
                                                    "The permit for the new house in Harbour is granted. Open Map to follow the work."])
        XCTAssertTrue(found.allSatisfy { $0.page == .map })
        e.update { s, _, _ in s.week += 2 }
        XCTAssertTrue(notices(e).filter { $0.category == .property }.isEmpty)
    }

    func testAPaidClaimIsToldForTwoWeeks() throws {
        var e = try fresh()
        e.update { s, _, _ in
            Claims.file(&s, ClaimDraft(companyID: 0, product: "building", title: "Fire damage", place: "Mill Lane", damage: 5_000, approved: 4_000,
                                       insured: 9_000, reliability: 90, book: "oth"))
        }
        XCTAssertTrue(notices(e).filter { $0.page == .insurance }.isEmpty)
        e.update { s, _, _ in
            s.week += 3
            Claims.runDay(&s)
        }
        XCTAssertEqual(notices(e).first { $0.page == .insurance }?.body, "Your insurer paid the claim for Mill Lane. Open Insurance to see it.")
        e.update { s, _, _ in s.week += 3 }
        XCTAssertTrue(notices(e).filter { $0.page == .insurance }.isEmpty)
    }

    func testARewardWaitingIsToldAndNothingWhenThereIsNone() throws {
        var e = try fresh()
        e.update { s, _, _ in s.rest["ldr"] = nil }
        XCTAssertTrue(notices(e).filter { $0.category == .rewards }.isEmpty)
        let season = notices(e, PassStanding(season: 2, tier: 5, ready: 1)).filter { $0.category == .rewards }
        XCTAssertEqual(season.map(\.keys), [["pass.2.5"]])
        XCTAssertEqual(season.first?.page, .pass)
    }

    func testNothingIsSentAfterTheGameIsOver() throws {
        var e = try fresh()
        e.update { s, _, _ in
            s.note(BuildEffects.message(.constructionDone, name: "the new house in Old Town").text, tone: "good")
            s.gameOver = .object(["w": .number(1)])
        }
        XCTAssertTrue(notices(e).isEmpty)
    }
}
