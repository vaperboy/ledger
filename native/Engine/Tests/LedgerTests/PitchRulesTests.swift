import XCTest
import GameCore
@testable import Ventures

final class PitchRulesTests: XCTestCase {
    private let founder = OwnerRef.player("anna")
    private let ann = OwnerRef.player("cp-NO-1")
    private let bob = OwnerRef.player("cp-NO-2")

    private func open(goal: Double = 100_000, weeks: Int = 8, style: PitchStyle = .sampleBox) throws -> Pitch {
        let outcome = try PitchRules.start(id: 1, name: "Harbour Bakery", founder: founder, style: style, goal: goal, deadlineWeeks: weeks, week: 10, tradeID: "cafe", cityID: "oslo",
                                           samplesCost: style.samplesCost, marketingCost: style.marketingCost, leastGoal: 10_000).get()
        return outcome.pitch
    }

    private func backed(_ pitch: Pitch, _ owner: OwnerRef, _ amount: Double, week: Int = 11) throws -> Pitch {
        try PitchRules.back(pitch: pitch, owner: owner, amount: amount, week: week, leastBacking: 100).get().pitch
    }

    func testStartingChargesSamplesAndMarketingAsTwoLabelledPayments() throws {
        let outcome = try PitchRules.start(id: 1, name: " Harbour Bakery ", founder: founder, style: .videoAndSamples, goal: 80_000, deadlineWeeks: 13, week: 10, tradeID: "cafe", cityID: nil,
                                           samplesCost: 3_000, marketingCost: 5_000, leastGoal: 10_000).get()
        XCTAssertEqual(outcome.pitch.name, "Harbour Bakery")
        XCTAssertEqual(outcome.pitch.deadlineWeek, 23)
        XCTAssertEqual(outcome.payments, [PitchPayment(owner: founder, amount: -3_000, reason: .samples), PitchPayment(owner: founder, amount: -5_000, reason: .marketing)])
        XCTAssertEqual(outcome.pitch.spent, 8_000)
        XCTAssertEqual(outcome.pitch.status, .open)
    }

    func testStartingRefusesEmptyNamesSmallGoalsAndOddDeadlines() {
        func start(name: String = "A", goal: Double = 50_000, weeks: Int = 8) -> Result<PitchOutcome, PitchError> {
            PitchRules.start(id: 1, name: name, founder: founder, style: .writtenPage, goal: goal, deadlineWeeks: weeks, week: 0, tradeID: nil, cityID: nil, samplesCost: 1, marketingCost: 1, leastGoal: 10_000)
        }
        XCTAssertEqual(start(name: "  ").failure, .emptyName)
        XCTAssertEqual(start(goal: 9_999).failure, .goalTooSmall(least: 10_000))
        XCTAssertEqual(start(weeks: 5).failure, .deadlineNotAllowed)
        XCTAssertNotNil(try? start().get())
    }

    func testBackingHoldsMoneyAndStopsAtTheGoal() throws {
        var pitch = try open(goal: 100_000)
        pitch = try backed(pitch, ann, 60_000)
        pitch = try backed(pitch, bob, 30_000)
        XCTAssertEqual(pitch.raised, 90_000)
        XCTAssertEqual(pitch.held, 90_000)
        XCTAssertEqual(pitch.room, 10_000)
        XCTAssertEqual(PitchRules.back(pitch: pitch, owner: ann, amount: 10_001, week: 11, leastBacking: 100).failure, .overGoal(room: 10_000))
        XCTAssertEqual(PitchRules.back(pitch: pitch, owner: ann, amount: 50, week: 11, leastBacking: 100).failure, .backingTooSmall(least: 100))
        XCTAssertEqual(PitchRules.back(pitch: pitch, owner: ann, amount: 5_000, week: 18, leastBacking: 100).failure, .pastDeadline)
        pitch = try backed(pitch, ann, 10_000)
        XCTAssertTrue(pitch.goalReached)
        XCTAssertEqual(pitch.backer(ann), 70_000)
    }

    func testTheConvertButtonOpensAtEightyInOneHundredOfTheGoal() throws {
        var pitch = try open(goal: 100_000)
        pitch = try backed(pitch, ann, 79_999)
        XCTAssertFalse(pitch.canConvert)
        XCTAssertEqual(PitchRules.convert(pitch: pitch, ventureID: VentureID(rawValue: 1), homeCountry: "NO", week: 12, shareValue: 1).failure, .belowConvertLine)
        pitch = try backed(pitch, bob, 20_001)
        XCTAssertTrue(pitch.canConvert)
    }

    func testRefundGivesEveryBackerExactlyWhatTheyPutIn() throws {
        var pitch = try open()
        pitch = try backed(pitch, ann, 12_345.67)
        pitch = try backed(pitch, bob, 20_000)
        pitch = try backed(pitch, ann, 500.33)
        let outcome = try PitchRules.refund(pitch: pitch, week: 18).get()
        XCTAssertEqual(outcome.pitch.status, .refunded)
        XCTAssertEqual(outcome.pitch.held, 0)
        XCTAssertEqual(outcome.payments.reduce(0) { $0 + $1.amount }, pitch.raised, accuracy: 1e-9)
        XCTAssertEqual(outcome.payments.first { $0.owner == ann }?.amount ?? 0, 12_846.0, accuracy: 1e-9)
        XCTAssertTrue(outcome.payments.allSatisfy { $0.reason == .refund })
        XCTAssertEqual(PitchRules.refund(pitch: outcome.pitch, week: 19).failure, .notOpen)
    }

    func testConvertingMakesAVentureWhoseSharesFollowTheMoney() throws {
        var pitch = try open(goal: 100_000)
        pitch = try backed(pitch, founder, 20_000)
        pitch = try backed(pitch, ann, 50_000)
        pitch = try backed(pitch, bob, 15_000)
        let conversion = try PitchRules.convert(pitch: pitch, ventureID: VentureID(rawValue: 7), homeCountry: "NO", week: 14, shareValue: 10).get()
        let venture = conversion.venture
        XCTAssertEqual(venture.cash, 85_000)
        XCTAssertEqual(venture.capTable.totalShares, 8_500)
        XCTAssertEqual(venture.capTable.shares(of: founder), 2_000)
        XCTAssertEqual(venture.capTable.shares(of: ann), 5_000)
        XCTAssertEqual(venture.capTable.shares(of: bob), 1_500)
        XCTAssertEqual(venture.director, founder)
        XCTAssertEqual(conversion.pitch.status, .converted)
        XCTAssertEqual(conversion.pitch.ventureID, 7)
        XCTAssertEqual(conversion.pitch.held, 0)
    }

    func testOnlyTheFounderWithdraws() throws {
        let pitch = try open()
        XCTAssertEqual(PitchRules.cancel(pitch: pitch, by: ann, week: 12).failure, .notFounder)
        XCTAssertNotNil(try? PitchRules.cancel(pitch: pitch, by: founder, week: 12).get())
    }

    func testBackersLikeAnAttractiveStyleAndACheaperGoal() throws {
        let plain = try open(goal: 100_000, style: .writtenPage)
        let grand = try open(goal: 100_000, style: .launchEvent)
        let cash = 4_000_000.0
        XCTAssertGreaterThan(PitchBackerChoice.score(pitch: grand, cash: cash), PitchBackerChoice.score(pitch: plain, cash: cash))
        let dear = try open(goal: 2_000_000, style: .launchEvent)
        XCTAssertGreaterThan(PitchBackerChoice.score(pitch: grand, cash: cash), PitchBackerChoice.score(pitch: dear, cash: cash))
        let half = try backed(plain, ann, 50_000)
        XCTAssertGreaterThan(PitchBackerChoice.attractiveness(half), PitchBackerChoice.attractiveness(plain))
    }

    func testATicketIsASmallPartOfTheBackersCashAndNeverMoreThanIsNeeded() throws {
        let pitch = try open(goal: 100_000)
        XCTAssertEqual(PitchBackerChoice.ticket(pitch: pitch, cash: 4_000_000, leastBacking: 100), 15_000)
        XCTAssertEqual(PitchBackerChoice.ticket(pitch: pitch, cash: 100_000, leastBacking: 100), 5_000)
        XCTAssertEqual(PitchBackerChoice.ticket(pitch: pitch, cash: 1_000, leastBacking: 100), 0)
        let nearlyFull = try backed(pitch, ann, 95_000)
        XCTAssertEqual(PitchBackerChoice.ticket(pitch: nearlyFull, cash: 4_000_000, leastBacking: 100), 5_000)
    }

    func testBackersNeverPickTheirOwnPitchAndPicksRepeatForTheSameWeek() throws {
        var pitch = try open(goal: 100_000, style: .launchEvent)
        pitch.deadlineWeek = 1_000_000
        for week in 11..<400 {
            XCTAssertNil(PitchBackerChoice.choose(backer: founder, cash: 4_000_000, pitches: [pitch], week: week, leastBacking: 100))
            let first = PitchBackerChoice.choose(backer: ann, cash: 4_000_000, pitches: [pitch], week: week, leastBacking: 100)
            XCTAssertEqual(first, PitchBackerChoice.choose(backer: ann, cash: 4_000_000, pitches: [pitch], week: week, leastBacking: 100))
        }
        let picks = (11..<2_000).filter { PitchBackerChoice.choose(backer: ann, cash: 4_000_000, pitches: [pitch], week: $0, leastBacking: 100) != nil }.count
        XCTAssertGreaterThan(picks, 0)
        XCTAssertLessThan(picks, 200)
    }
}

private extension Pitch {
    func backer(_ owner: OwnerRef) -> Double { backed(by: owner) }
}
