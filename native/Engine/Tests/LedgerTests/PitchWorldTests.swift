import XCTest
import GameCore
import Finance
import Businesses
import Ventures
@testable import Simulation

final class PitchWorldTests: XCTestCase {
    private let anna = OwnerRef.player("cp-NO-1")

    private func game(seed: Int = 5) throws -> GameEngine {
        var e = try GameEngine.newTestGame(countryCode: "NO", playerName: "T", seed: seed, computerPlayers: .full)
        e.update { s, d, _ in
            PlayerMarketWeek.run(&s, data: d)
            Ledger.move(&s, 50_000_000, why: "Test funds")
        }
        return e
    }

    private func start(_ e: inout GameEngine, name: String = "Harbour Bakery", style: PitchStyle = .sampleBox, goalTimes: Double = 5, weeks: Int = 8) throws -> Int {
        let builder = e.pitchBuilder(cityID: nil)
        let trade = try XCTUnwrap(builder.trades.first)
        let result = e.startPitch(name: name, style: style, goal: builder.leastGoal * goalTimes, deadlineWeeks: weeks, tradeID: trade.id, cityID: builder.cityID)
        XCTAssertTrue(result.isDone, result.words)
        return try XCTUnwrap(e.state.pitchWorld.pitches.last).id
    }

    private func backFromComputer(_ e: inout GameEngine, _ pitchID: Int, _ owner: OwnerRef, _ amount: Double) {
        e.update { s, _, c in
            var pitches = s.pitchWorld
            var market = s.marketWorld
            guard let pitch = pitches.pitch(pitchID), case .success(let outcome) = PitchRules.back(pitch: pitch, owner: owner, amount: amount, week: s.week, leastBacking: 1) else { return XCTFail("backing") }
            pitches.replace(outcome.pitch)
            s.applyPitchPayments(outcome.payments, name: pitch.name, world: &pitches, market: &market)
            s.pitchWorld = pitches
            s.marketWorld = market
        }
    }

    private func pitch(_ e: GameEngine, _ id: Int) throws -> Pitch { try XCTUnwrap(e.state.pitchWorld.pitch(id)) }

    private func runWeek(_ e: inout GameEngine) {
        e.update { s, d, c in
            s.week += 1
            VentureWorldWeek.run(&s, data: d, currency: c.homeCurrency(s), context: c)
        }
    }

    private func totalMoney(_ e: GameEngine) -> Double {
        let s = e.state
        return s.cash + s.marketWorld.computerCash.values.reduce(0, +) + s.pitchWorld.pitches.reduce(0) { $0 + $1.held } + s.ventureWorld.ventures.reduce(0) { $0 + $1.cash } + s.pitchWorld.spentOnPitches
    }

    func testStartingAPitchChargesSamplesAndMarketingEachWithItsOwnLabel() throws {
        var e = try game()
        let option = try XCTUnwrap(e.pitchBuilder(cityID: nil).styles.first { $0.id == PitchStyle.sampleBox.rawValue })
        let before = e.state.cash
        let id = try start(&e)
        XCTAssertEqual(e.state.cash, before - option.totalCost, accuracy: 0.01)
        let lines = e.state.statement.prefix(2)
        XCTAssertEqual(Set(lines.map(\.label)), ["Samples for Harbour Bakery", "Marketing for Harbour Bakery"])
        XCTAssertEqual(lines.first { $0.label.hasPrefix("Samples") }?.amount ?? 0, -option.samplesCost, accuracy: 0.01)
        XCTAssertEqual(lines.first { $0.label.hasPrefix("Marketing") }?.amount ?? 0, -option.marketingCost, accuracy: 0.01)
        XCTAssertEqual(try pitch(e, id).spent, option.totalCost, accuracy: 0.01)
    }

    func testAPitchNeedsAGoodNameGoalDeadlineAndMoneyForTheStyle() throws {
        var e = try game()
        let builder = e.pitchBuilder(cityID: nil)
        let trade = try XCTUnwrap(builder.trades.first)
        let cash = e.state.cash
        XCTAssertFalse(e.startPitch(name: " ", style: .writtenPage, goal: builder.leastGoal, deadlineWeeks: 8, tradeID: trade.id, cityID: builder.cityID).isDone)
        XCTAssertFalse(e.startPitch(name: "A", style: .writtenPage, goal: builder.leastGoal - 1, deadlineWeeks: 8, tradeID: trade.id, cityID: builder.cityID).isDone)
        XCTAssertFalse(e.startPitch(name: "A", style: .writtenPage, goal: builder.leastGoal, deadlineWeeks: 7, tradeID: trade.id, cityID: builder.cityID).isDone)
        XCTAssertFalse(e.startPitch(name: "A", style: .writtenPage, goal: builder.leastGoal, deadlineWeeks: 8, tradeID: "nothing", cityID: builder.cityID).isDone)
        e.update { s, _, _ in Ledger.set(&s, to: 10) }
        XCTAssertFalse(e.startPitch(name: "A", style: .launchEvent, goal: builder.leastGoal, deadlineWeeks: 8, tradeID: trade.id, cityID: builder.cityID).isDone)
        XCTAssertTrue(e.state.pitchWorld.pitches.isEmpty)
    }

    func testBackingHoldsTheMoneyWithALabelAndDoesNotChangeNetWorth() throws {
        var e = try game()
        let id = try start(&e)
        let worth = e.netWorth.total
        let cash = e.state.cash
        let amount = try pitch(e, id).goal * 0.2
        XCTAssertTrue(e.backPitch(pitchID: id, amount: amount).isDone)
        XCTAssertEqual(e.state.cash, cash - amount, accuracy: 0.01)
        XCTAssertEqual(e.state.statement.first?.label, "Backed Harbour Bakery, held until the goal is reached")
        XCTAssertEqual(try pitch(e, id).held, amount, accuracy: 0.01)
        XCTAssertEqual(e.netWorth.total, worth, accuracy: 1)
    }

    func testStartingLowersNetWorthByExactlyWhatWasSpent() throws {
        var e = try game()
        let worth = e.netWorth.total
        let option = try XCTUnwrap(e.pitchBuilder(cityID: nil).styles.first { $0.id == PitchStyle.sampleBox.rawValue })
        _ = try start(&e)
        XCTAssertEqual(e.netWorth.total, worth - option.totalCost, accuracy: 1)
    }

    func testBackingRefusesMoreThanTheGoalNeedsAndMoneyYouLack() throws {
        var e = try game()
        let id = try start(&e)
        let goal = try pitch(e, id).goal
        XCTAssertFalse(e.backPitch(pitchID: id, amount: goal + 1).isDone)
        XCTAssertFalse(e.backPitch(pitchID: id, amount: 0.5).isDone)
        e.update { s, _, _ in Ledger.set(&s, to: 100) }
        XCTAssertFalse(e.backPitch(pitchID: id, amount: goal / 2).isDone)
        XCTAssertEqual(try pitch(e, id).raised, 0)
    }

    func testMissingTheDeadlineRefundsEveryBackerInFullAndTheFounderLosesWhatWasSpent() throws {
        var e = try game()
        let startCash = e.state.cash
        let option = try XCTUnwrap(e.pitchBuilder(cityID: nil).styles.first { $0.id == PitchStyle.sampleBox.rawValue })
        let id = try start(&e)
        let goal = try pitch(e, id).goal
        XCTAssertTrue(e.backPitch(pitchID: id, amount: goal * 0.3).isDone)
        let annaBefore = e.state.marketWorld.computerCash["cp-NO-1"] ?? 0
        backFromComputer(&e, id, anna, goal * 0.2)
        XCTAssertEqual(e.state.marketWorld.computerCash["cp-NO-1"] ?? 0, annaBefore - goal * 0.2, accuracy: 0.01)
        let total = totalMoney(e)
        let deadline = try pitch(e, id).deadlineWeek
        e.update { s, _, _ in s.week = deadline - 1 }
        XCTAssertTrue(e.backPitch(pitchID: id, amount: goal * 0.1).isDone)
        XCTAssertEqual(try pitch(e, id).status, .open)
        runWeek(&e)
        let ended = try pitch(e, id)
        XCTAssertEqual(ended.status, .refunded)
        XCTAssertEqual(ended.held, 0)
        XCTAssertEqual(e.state.cash, startCash - option.totalCost, accuracy: 0.01)
        XCTAssertEqual(e.state.statement.first { $0.label.hasPrefix("Refund from Harbour Bakery") }?.label, "Refund from Harbour Bakery: goal not reached")
        XCTAssertEqual(totalMoney(e), total, accuracy: 0.5)
        XCTAssertEqual(e.state.ventureWorld.ventures.filter { $0.name == "Harbour Bakery" }.count, 0)
    }

    func testTheFounderCanWithdrawAndEveryoneIsRefunded() throws {
        var e = try game()
        let startCash = e.state.cash
        let option = try XCTUnwrap(e.pitchBuilder(cityID: nil).styles.first { $0.id == PitchStyle.sampleBox.rawValue })
        let id = try start(&e)
        XCTAssertTrue(e.backPitch(pitchID: id, amount: try pitch(e, id).goal * 0.25).isDone)
        XCTAssertTrue(e.withdrawPitch(pitchID: id).isDone)
        XCTAssertEqual(try pitch(e, id).status, .refunded)
        XCTAssertEqual(e.state.cash, startCash - option.totalCost, accuracy: 0.01)
        XCTAssertEqual(e.state.statement.first?.label, "Refund from Harbour Bakery: pitch withdrawn")
        XCTAssertFalse(e.withdrawPitch(pitchID: id).isDone)
    }

    func testTheConvertButtonWaitsForEightyInOneHundredOfTheGoal() throws {
        var e = try game()
        let id = try start(&e)
        let goal = try pitch(e, id).goal
        backFromComputer(&e, id, anna, goal * 0.79)
        XCTAssertFalse(try XCTUnwrap(e.pitchPage(id)).canConvert)
        let cash = e.state.cash
        XCTAssertFalse(e.convertPitch(pitchID: id).isDone)
        XCTAssertEqual(e.state.cash, cash)
        XCTAssertTrue(e.state.ventureWorld.ventures.allSatisfy { $0.name != "Harbour Bakery" })
        backFromComputer(&e, id, anna, goal * 0.02)
        XCTAssertTrue(try XCTUnwrap(e.pitchPage(id)).canConvert)
    }

    func testConvertingCreatesAVentureWithShareholdersAndACompanyFundedByTheBackers() throws {
        var e = try game()
        let id = try start(&e)
        let goal = try pitch(e, id).goal
        XCTAssertTrue(e.backPitch(pitchID: id, amount: goal * 0.2).isDone)
        backFromComputer(&e, id, anna, goal * 0.65)
        let total = totalMoney(e)
        let companies = e.state.companies.count
        let cash = e.state.cash
        let result = e.convertPitch(pitchID: id)
        XCTAssertTrue(result.isDone, result.words)
        let converted = try pitch(e, id)
        XCTAssertEqual(converted.status, .converted)
        let ventureID = try XCTUnwrap(converted.ventureID)
        let companyID = try XCTUnwrap(converted.companyID)
        XCTAssertEqual(e.state.companies.count, companies + 1)
        let company = try XCTUnwrap(e.state.company(companyID))
        XCTAssertEqual(company.name, "Harbour Bakery")
        XCTAssertEqual(company.status, .setup)
        let venture = try XCTUnwrap(e.state.ventureWorld.venture(VentureID(rawValue: ventureID)))
        XCTAssertEqual(venture.cash, 0)
        XCTAssertEqual(venture.company?.companyID, companyID)
        XCTAssertEqual(venture.company?.bookValue ?? 0, goal * 0.85, accuracy: 0.01)
        XCTAssertEqual(venture.director, e.state.playerOwner)
        XCTAssertEqual(venture.capTable.fraction(of: e.state.playerOwner), 0.2 / 0.85, accuracy: 0.001)
        XCTAssertEqual(venture.capTable.fraction(of: anna), 0.65 / 0.85, accuracy: 0.001)
        let setUp = try XCTUnwrap(e.state.statement.first { $0.label == "Set-up money from Harbour Bakery" })
        XCTAssertEqual(setUp.amount, goal * 0.85, accuracy: 0.01)
        let fee = e.homeCountry.registrationFee
        XCTAssertEqual(e.state.cash, cash + goal * 0.85 - fee, accuracy: 0.01)
        XCTAssertEqual(totalMoney(e) + fee, total, accuracy: 0.5)
        XCTAssertTrue(e.ventureRows.contains { $0.name == "Harbour Bakery" && $0.minePercent > 23.4 && $0.minePercent < 23.7 })
        XCTAssertFalse(e.convertPitch(pitchID: id).isDone)
    }

    func testSellingTheCompanyPaysTheVentureAndClearsWhatWasOwed() throws {
        var e = try game()
        let id = try start(&e)
        let goal = try pitch(e, id).goal
        backFromComputer(&e, id, anna, goal * 0.9)
        XCTAssertTrue(e.convertPitch(pitchID: id).isDone)
        let converted = try pitch(e, id)
        let companyID = try XCTUnwrap(converted.companyID)
        let ventureID = VentureID(rawValue: try XCTUnwrap(converted.ventureID))
        let cash = e.state.cash
        e.update { s, _, _ in VentureCompanyHook.settle(&s, companyID: companyID, proceeds: 40_000) }
        let venture = try XCTUnwrap(e.state.ventureWorld.venture(ventureID))
        XCTAssertEqual(venture.cash, 40_000, accuracy: 0.01)
        XCTAssertNil(venture.company)
        XCTAssertEqual(e.state.cash, cash - 40_000, accuracy: 0.01)
        XCTAssertEqual(e.state.statement.first?.label, "Sale of the company paid to Harbour Bakery")
        XCTAssertEqual(VentureStakes.value(e.state), VentureValuation.stakeValue(venture: venture, owner: e.state.playerOwner, marketValues: [:]), accuracy: 0.01)
    }

    func testACompanyThatIsGoneWithoutASaleLeavesTheVentureWithNothingToHold() throws {
        var e = try game()
        let id = try start(&e)
        backFromComputer(&e, id, anna, try pitch(e, id).goal)
        XCTAssertTrue(e.convertPitch(pitchID: id).isDone)
        let companyID = try XCTUnwrap(try pitch(e, id).companyID)
        let ventureID = VentureID(rawValue: try XCTUnwrap(try pitch(e, id).ventureID))
        e.update { s, _, _ in
            if let index = s.companyIndex(companyID) { s.companies[index].status = .bust }
            VentureCompanyHook.closeUnsold(&s)
        }
        let venture = try XCTUnwrap(e.state.ventureWorld.venture(ventureID))
        XCTAssertNil(venture.company)
        XCTAssertEqual(venture.cash, 0)
        XCTAssertEqual(VentureStakes.value(e.state), 0, accuracy: 0.01)
    }

    func testAVentureThatRunsACompanyCannotBeWoundUp() throws {
        var e = try game()
        let id = try start(&e)
        XCTAssertTrue(e.backPitch(pitchID: id, amount: try pitch(e, id).goal * 0.1).isDone)
        backFromComputer(&e, id, anna, try pitch(e, id).room)
        XCTAssertTrue(e.convertPitch(pitchID: id).isDone)
        let venture = try XCTUnwrap(e.state.ventureWorld.ventures.first { $0.name == "Harbour Bakery" })
        var voted = try VentureVoting.propose(venture: venture, by: e.state.playerOwner, decision: .windUp).get().venture
        let proposalID = try XCTUnwrap(voted.proposals.last).id
        for holder in voted.capTable.holdings {
            if case .success(let outcome) = VentureVoting.vote(venture: voted, proposalID: proposalID, voter: holder.owner, approve: true) { voted = outcome.venture }
        }
        XCTAssertEqual(VentureDecisions.execute(venture: voted, proposalID: proposalID).failure, .companyStillRun)
    }

    func testYouBackAComputersPitchAndOwnSharesOnceItReachesItsGoal() throws {
        var e = try game()
        let currency = e.homeCurrency
        e.update { s, d, c in
            var pitches = s.pitchWorld
            var market = s.marketWorld
            let scale = PitchScale(currency: currency)
            let started = try! PitchRules.start(id: pitches.takeID(), name: "Fjord Foods", founder: self.anna, style: .launchEvent, goal: scale.leastGoal * 4, deadlineWeeks: 13, week: s.week, tradeID: nil, cityID: nil,
                                                 samplesCost: scale.samples(.launchEvent), marketingCost: scale.marketing(.launchEvent), leastGoal: scale.leastGoal).get()
            pitches.pitches.append(started.pitch)
            s.applyPitchPayments(started.payments, name: "Fjord Foods", world: &pitches, market: &market)
            s.pitchWorld = pitches
            s.marketWorld = market
        }
        let id = try XCTUnwrap(e.state.pitchWorld.pitches.last).id
        backFromComputer(&e, id, anna, try pitch(e, id).goal * 0.25)
        XCTAssertTrue(e.pitchRows.contains { $0.id == id && $0.phase == .open && !$0.isYours })
        XCTAssertTrue(e.backPitch(pitchID: id, amount: try pitch(e, id).room).isDone)
        let total = totalMoney(e)
        runWeek(&e)
        let converted = try pitch(e, id)
        XCTAssertEqual(converted.status, .converted)
        let venture = try XCTUnwrap(e.state.ventureWorld.venture(VentureID(rawValue: try XCTUnwrap(converted.ventureID))))
        XCTAssertEqual(venture.cash, converted.raised, accuracy: 0.01)
        XCTAssertEqual(venture.capTable.fraction(of: e.state.playerOwner), 0.75, accuracy: 0.001)
        XCTAssertEqual(venture.director, anna)
        XCTAssertNil(venture.company)
        XCTAssertGreaterThanOrEqual(totalMoney(e), total - 1)
        XCTAssertTrue(e.ventureRows.contains { $0.name == "Fjord Foods" && $0.mineShares > 0 })
    }

    func testPitchesAndTheirBackersSurviveASave() throws {
        var e = try game()
        let id = try start(&e)
        XCTAssertTrue(e.backPitch(pitchID: id, amount: try pitch(e, id).goal * 0.1).isDone)
        let back = try JSONDecoder().decode(GameState.self, from: try JSONEncoder().encode(e.state))
        XCTAssertEqual(back.pitchWorld, e.state.pitchWorld)
        XCTAssertEqual(back.pitchWorld.pitches.first?.backings.count, 1)
    }

    func testThePageSaysWhatIsRaisedOfTheGoalAndListsBackersWithTheirPart() throws {
        var e = try game()
        let id = try start(&e)
        let goal = try pitch(e, id).goal
        XCTAssertTrue(e.backPitch(pitchID: id, amount: goal * 0.1).isDone)
        backFromComputer(&e, id, anna, goal * 0.3)
        let page = try XCTUnwrap(e.pitchPage(id))
        XCTAssertEqual(page.raised, goal * 0.4, accuracy: 0.01)
        XCTAssertEqual(page.goal, goal, accuracy: 0.01)
        XCTAssertEqual(page.progress, 0.4, accuracy: 0.001)
        XCTAssertEqual(page.backers.map(\.isYou), [false, true])
        XCTAssertEqual(page.backers.first?.name, "State fund")
        XCTAssertEqual(page.backers.map(\.percent).reduce(0, +), 100, accuracy: 0.01)
        XCTAssertTrue(page.youAreFounder)
        XCTAssertFalse(page.canConvert)
        XCTAssertEqual(page.convertLineMoney, goal * 0.8, accuracy: 0.01)
        XCTAssertEqual(page.weeksLeft, 8)
        XCTAssertEqual(page.styleLooks, "Looks inviting")
    }

    func testTwoYearsOfPitchesFundingConversionAndRefundsKeepEveryUnitOfMoney() throws {
        var e = try game(seed: 7)
        let fee = e.homeCountry.registrationFee
        let startTotal = totalMoney(e)
        var seen: [Int: (founder: OwnerRef, status: PitchStatus)] = [:]
        for week in 1...104 {
            runWeek(&e)
            playerMoves(&e, week: week)
            let companies = e.state.ventureWorld.ventures.filter { $0.director == e.state.playerOwner && $0.name.hasPrefix("Mine ") }.count
            for p in e.state.pitchWorld.pitches {
                seen[p.id] = (p.founder, p.status)
                XCTAssertLessThanOrEqual(p.raised, p.goal + 0.01)
                XCTAssertGreaterThan(p.goal, 0)
            }
            XCTAssertEqual(totalMoney(e) + Double(companies) * fee, startTotal, accuracy: 1, "week \(week)")
        }
        let me = e.state.playerOwner
        XCTAssertGreaterThanOrEqual(seen.values.filter { $0.founder == me && $0.status == .converted }.count, 2)
        XCTAssertGreaterThanOrEqual(seen.values.filter { $0.founder == me && $0.status == .refunded }.count, 1)
        XCTAssertGreaterThanOrEqual(seen.values.filter { $0.founder != me && $0.status == .converted }.count, 1)
        XCTAssertGreaterThanOrEqual(seen.values.filter { $0.founder != me && $0.status == .refunded }.count, 1)
        for venture in e.state.ventureWorld.ventures { XCTAssertEqual(venture.capTable.holdings.filter { $0.shares <= 0 }.count, 0) }
        XCTAssertTrue(e.state.statement.allSatisfy { !$0.label.isEmpty })
    }

    private func playerMoves(_ e: inout GameEngine, week: Int) {
        let me = e.state.playerOwner
        let builder = e.pitchBuilder(cityID: nil)
        guard let trade = builder.trades.first else { return XCTFail("no trade") }
        let mine = e.state.pitchWorld.open.filter { $0.founder == me }
        if [1, 35, 70].contains(week) {
            XCTAssertTrue(e.startPitch(name: "Mine \(week)", style: .launchEvent, goal: builder.leastGoal * 3, deadlineWeeks: 26, tradeID: trade.id, cityID: builder.cityID).isDone)
        }
        if week == 20 {
            XCTAssertTrue(e.startPitch(name: "Never \(week)", style: .writtenPage, goal: builder.leastGoal * 500, deadlineWeeks: 8, tradeID: trade.id, cityID: builder.cityID).isDone)
        }
        for pitch in mine {
            if pitch.name.hasPrefix("Never"), pitch.raised == 0 { _ = e.backPitch(pitchID: pitch.id, amount: 1_000) }
            if pitch.name.hasPrefix("Mine"), pitch.raised == 0 { _ = e.backPitch(pitchID: pitch.id, amount: pitch.goal * 0.2) }
            if pitch.canConvert { _ = e.convertPitch(pitchID: pitch.id) }
        }
        if week % 5 == 0, let other = e.state.pitchWorld.open.first(where: { $0.founder != me && $0.room > 0 }) {
            _ = e.backPitch(pitchID: other.id, amount: max(builder.leastGoal / 10, other.room / 4))
        }
    }
}
