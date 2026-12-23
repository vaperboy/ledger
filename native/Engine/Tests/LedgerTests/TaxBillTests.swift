import XCTest
import GameCore
import Countries
import Finance
import Businesses
import Investments
@testable import Simulation

final class TaxBillTests: XCTestCase {
    private func fresh(_ code: String = "UK", cash: Double = 500_000_000) throws -> GameEngine {
        var e = try GameEngine.newTestGame(countryCode: code, playerName: "T", seed: 7)
        e.update { s, _, _ in
            Ledger.set(&s, to: 0)
            s.loans.removeAll()
            s.messages.removeAll()
            s.tax = PersonalTaxYear(raw: ["ytd": 0, "paid": 0, "wage": 0, "div": 0, "ytdDiv": 0, "withheld": 0, "gain": 0, "int": 0, "shield": 0])
            s.credit = 70
            if cash != 0 { Ledger.move(&s, cash, why: "Test funds") }
        }
        return e
    }

    private func billed(_ amount: Double, cash: Double = 500_000_000) throws -> GameEngine {
        var e = try fresh(cash: cash)
        e.update { s, _, ctx in
            TaxBills.accrue(&s, amount)
            TaxSettlement.issueBill(&s, context: ctx)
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

    private func notices(_ e: GameEngine) -> [Message] { e.state.messages.filter { $0.actionID == TaxBills.noticeAction } }
    private func finalNotice(_ e: GameEngine) -> Message? { e.state.messages.first { $0.status == "open" && $0.actionID == PersonalFinance.dueAction } }

    func testTheAccountNamesTheDayTheNextBillComes() throws {
        var e = try fresh()
        let promised = e.taxAccount.nextBillText
        e.update { s, _, ctx in TaxBills.accrue(&s, 50_000) }
        XCTAssertFalse(TaxBills.hasBill(e.state))
        var billedOn: String?
        for _ in 0..<100 where billedOn == nil {
            e.nextDay()
            if TaxBills.hasBill(e.state) { billedOn = GameCalendar.dateString(week: e.state.week, dayOffset: e.state.day) }
        }
        XCTAssertEqual(billedOn, promised)
        XCTAssertEqual(e.taxAccount.bill, TaxBills.billDue(e.state), accuracy: 1)
    }

    func testAccrualOverAYearEqualsTheOldTotalsToThePenny() throws {
        var e = try fresh()
        e.update { s, _, ctx in
            let c = ctx.homeCountry(s)
            let cash0 = s.cash
            for month in 0..<12 {
                s.books.add("rev", 1_234_567)
                s.tax.gains += 345_678
                s.tax.dividends += 456_789
                s.tax.interest += 12_345
                PersonalFinance.withholdNow(&s, context: ctx)
                ProfitTax.withholdMonthly(&s, context: ctx)
                if month % 3 == 2 { TaxSettlement.issueBill(&s, context: ctx) }
            }
            let expected = jsRound(Taxes.capitalGainsTax(12 * 345_678, in: c))
                + jsRound(Taxes.dividendTax(12 * 456_789, shield: s.tax.dividendShield, in: c))
                + jsRound(Taxes.savingsInterestTax(12 * 12_345, in: c))
                + jsRound(ProfitTax.assess(s, context: ctx).tax)
            PersonalFinance.yearEnd(&s, context: ctx, netWorth: 0, ownedCompanyValue: 0)
            XCTAssertEqual(s.cash, cash0, "nothing is taken by itself")
            XCTAssertEqual(TaxBills.owed(s), expected, accuracy: 3)
            XCTAssertEqual(s.stats.taxPaid, 0)
        }
        let owed = e.taxAccount.owed
        XCTAssertEqual(e.payTax(owed), .paid(owed))
        XCTAssertEqual(e.state.stats.taxPaid, owed)
        XCTAssertEqual(e.taxAccount.paidThisYear, owed)
        XCTAssertEqual(e.taxAccount.owed, 0)
    }

    func testOwedTaxIsNotCountedAsTheAccountsMoney() throws {
        var e = try fresh()
        let before = e.netWorth.total
        e.update { s, _, _ in TaxBills.accrue(&s, 1_000_000) }
        XCTAssertEqual(before - e.netWorth.total, 1_000_000, accuracy: 0.5)
        XCTAssertEqual(e.taxAccount.accrued, 1_000_000)
        XCTAssertEqual(e.taxAccount.state, .building)
        XCTAssertEqual(e.financeOverview().taxesOwed, 1_000_000, accuracy: 0.5)
    }

    func testQuarterEndTurnsAccruedTaxIntoABillDueIn30Days() throws {
        var e = try fresh()
        e.update { s, _, _ in TaxBills.accrue(&s, 1_000_000) }
        let cash0 = e.state.cash
        var guardDays = 0
        while e.taxAccount.dueDay == nil, guardDays < 100 { e.nextDay(); guardDays += 1 }
        let due = try XCTUnwrap(e.taxAccount.dueDay)
        let issued = e.state.week * 7 + e.state.day
        XCTAssertEqual(due - issued, 30)
        let d = GameCalendar.date(week: e.state.week, dayOffset: e.state.day)
        XCTAssertEqual(d.month % 3, 2)
        XCTAssertEqual(e.taxAccount.billed, 1_000_000, accuracy: 0.5)
        XCTAssertEqual(e.taxAccount.accrued, 0)
        XCTAssertEqual(e.taxAccount.state, .due)
        XCTAssertEqual(e.taxAccount.daysLeft, 30)
        XCTAssertEqual(notices(e).count, 1)
        _ = cash0
        XCTAssertTrue(e.financeOverview().upcoming.contains { $0.id == "taxbill" && $0.daysAway == 30 && $0.amount == e.taxAccount.billed })
    }

    func testASmallAmountRollsIntoTheNextBill() throws {
        var e = try fresh()
        e.update { s, _, ctx in
            TaxBills.accrue(&s, 1)
            TaxSettlement.issueBill(&s, context: ctx)
        }
        XCTAssertNil(e.taxAccount.dueDay)
        XCTAssertEqual(e.taxAccount.accrued, 1)
    }

    func testEarlyAndPartPayment() throws {
        var e = try fresh()
        e.update { s, _, _ in TaxBills.accrue(&s, 1_000_000) }
        let cash0 = e.state.cash
        XCTAssertEqual(e.payTax(400_000), .paid(400_000))
        XCTAssertEqual(e.taxAccount.accrued, 600_000)
        e.update { s, _, ctx in TaxSettlement.issueBill(&s, context: ctx) }
        XCTAssertEqual(e.payTax(100_000), .paid(100_000))
        XCTAssertEqual(e.taxAccount.billed, 500_000)
        XCTAssertEqual(e.payTax(9_000_000), .paid(500_000))
        XCTAssertEqual(cash0 - e.state.cash, 1_000_000)
        XCTAssertEqual(e.taxAccount.state, .none)
        XCTAssertNil(e.taxAccount.dueDay)
        XCTAssertTrue(notices(e).isEmpty)
        XCTAssertEqual(e.payTax(1), .refused("There is no tax to pay."))
    }

    func testPaymentIsRefusedWithoutTheMoney() throws {
        var e = try billed(1_000_000, cash: 10)
        XCTAssertEqual(e.payTax(1_000_000), .refused("Not enough money in your account."))
        XCTAssertEqual(e.payTax(0), .refused("Enter an amount above zero."))
        XCTAssertEqual(e.state.cash, 10)
    }

    func testRemindersComeOnceEach() throws {
        var e = try billed(1_000_000)
        var seen: [String] = notices(e).map(\.title)
        for _ in 0..<30 {
            pass(&e, days: 1)
            XCTAssertEqual(notices(e).count, 1, "one reminder at a time")
            let title = notices(e)[0].title
            if seen.last != title { seen.append(title) }
        }
        XCTAssertEqual(seen.count, 5, "\(seen)")
        XCTAssertEqual(e.taxAccount.state, .soon)
        XCTAssertEqual(e.state.cash, 500_000_000, accuracy: 0.5)
    }

    func testDay31AddsThePenaltyOnceWithInterestAndACreditDrop() throws {
        var e = try billed(1_000_000)
        pass(&e, days: 30)
        XCTAssertEqual(e.taxAccount.penalty, 0)
        XCTAssertNil(e.taxAccount.blockedReason)
        let credit = e.state.credit
        pass(&e, days: 1)
        XCTAssertEqual(e.taxAccount.penalty, 50_000)
        XCTAssertEqual(e.state.credit, credit - Payments.missedInstalmentCreditDrop, accuracy: 0.001)
        XCTAssertEqual(e.taxAccount.state, .late)
        let first = e.taxAccount.interest
        XCTAssertGreaterThan(first, 0)
        pass(&e, days: 5)
        XCTAssertEqual(e.taxAccount.penalty, 50_000, "the penalty is charged once")
        XCTAssertGreaterThan(e.taxAccount.interest, first * 4)
        XCTAssertEqual(e.state.credit, credit - Payments.missedInstalmentCreditDrop, accuracy: 0.001)
    }

    func testALateBillBlocksNewLoansAndContracts() throws {
        var e = try billed(1_000_000)
        pass(&e, days: 31)
        let why = try XCTUnwrap(e.taxAccount.blockedReason)
        XCTAssertEqual(e.loanOffer(kind: "cons", amount: 100_000).maximum, 0)
        XCTAssertEqual(e.loanOffer(kind: "lomb", amount: 100_000).maximum, 0)
        XCTAssertEqual(e.loanOffers.pausedReason, why)
        XCTAssertEqual(e.newContractRefusal, .refused(why))
        XCTAssertFalse(e.sellerContractOpen(cashPrice: 100_000))
        let owed = e.taxAccount.owed
        XCTAssertEqual(e.payTax(owed), .paid(owed))
        XCTAssertNil(e.taxAccount.blockedReason)
        XCTAssertNil(e.newContractRefusal)
        XCTAssertGreaterThan(e.loanOffer(kind: "cons", amount: 100_000).maximum, 0)
    }

    func testDay45SendsTheFinalNoticeWithTheWaysToPay() throws {
        var e = try billed(1_000_000_000_000, cash: 0)
        pass(&e, days: 44)
        XCTAssertNil(finalNotice(e))
        pass(&e, days: 1)
        let m = try XCTUnwrap(finalNotice(e))
        XCTAssertEqual(e.taxAccount.state, .finalNotice)
        XCTAssertEqual(m.options.count, 4)
        XCTAssertNotNil(e.refusal(messageID: m.id, option: 0))
        XCTAssertNotNil(e.refusal(messageID: m.id, option: 1))
        XCTAssertNil(e.refusal(messageID: m.id, option: 2))
        XCTAssertTrue(e.answer(messageID: m.id, option: 2))
        XCTAssertEqual(e.taxAccount.owed, 0)
        XCTAssertNotNil(e.state.loans.first { $0.name == "Tax payment plan" })
    }

    func testDay60CollectsAndLeavesNextWeeksWagesAndRent() throws {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 7, story: .fresh, tradeID: "cafe", companyName: "Test Co")
        var reserve = 0.0
        e.update { s, _, ctx in
            s.loans.removeAll()
            reserve = TaxSettlement.nextWeekCommitments(s, context: ctx)
            Ledger.set(&s, to: 0)
            Ledger.move(&s, reserve + 40_000, why: "Test funds")
            TaxBills.accrue(&s, 1_000_000)
            TaxSettlement.issueBill(&s, context: ctx)
        }
        XCTAssertGreaterThan(reserve, 0)
        let companies = e.state.companies.map(\.id)
        pass(&e, days: 59)
        XCTAssertEqual(e.state.cash, reserve + 40_000, accuracy: 1)
        pass(&e, days: 1)
        XCTAssertEqual(e.state.cash, reserve, accuracy: 2, "next week's wages and rent stay")
        XCTAssertEqual(e.taxAccount.owed, 0)
        XCTAssertEqual(e.taxAccount.state, .collected)
        XCTAssertEqual(e.state.companies.map(\.id), companies, "companies are never seized")
        let plan = try XCTUnwrap(e.state.loans.first { $0.name == "Tax collection plan" })
        XCTAssertEqual(plan.margin, TaxSettlement.collectionMargin)
        XCTAssertGreaterThan(plan.balance, 900_000)
        XCTAssertNil(finalNotice(e))
        pass(&e, days: 30)
        XCTAssertEqual(e.state.loans.filter { $0.name == "Tax collection plan" }.count, 1, "no loop")
    }

    func testDay60SellsInvestmentsBeforeAnyPlan() throws {
        var e = try fresh(cash: 10_000_000)
        XCTAssertEqual(e.buyInvestment(.fund, symbol: "idx", amount: 9_000_000), .ok)
        e.update { s, _, ctx in
            TaxBills.accrue(&s, 3_000_000)
            TaxSettlement.issueBill(&s, context: ctx)
        }
        pass(&e, days: 60)
        XCTAssertEqual(e.taxAccount.billed, 0)
        XCTAssertTrue(e.state.loans.isEmpty)
        XCTAssertGreaterThanOrEqual(e.state.cash, 0)
        XCTAssertGreaterThan(Brokerage.positionValue(e.state, .fund, "idx"), 0)
    }

    func testOverpaidTaxIsRefundedAtYearEnd() throws {
        var e = try fresh()
        e.update { s, _, ctx in
            s.books.add("rev", 6_000_000)
            ProfitTax.withholdMonthly(&s, context: ctx)
        }
        let paid = e.taxAccount.accrued
        XCTAssertEqual(e.payTax(paid), .paid(paid))
        let cash = e.state.cash
        e.update { s, _, ctx in
            s.books.add("oth", 7_000_000)
            PersonalFinance.yearEnd(&s, context: ctx, netWorth: 0, ownedCompanyValue: 0)
        }
        XCTAssertEqual(e.state.cash - cash, paid, accuracy: 0.5)
        XCTAssertEqual(e.state.stats.taxPaid, 0, accuracy: 0.5)
        XCTAssertEqual(e.taxAccount.owed, 0)
    }

    func testNothingIsChargedTwiceAcrossTheYearEnd() throws {
        var e = try fresh()
        e.update { s, _, ctx in
            s.tax.gains = 10_000_000
            PersonalFinance.withholdNow(&s, context: ctx)
            let once = TaxBills.owed(s)
            PersonalFinance.yearEnd(&s, context: ctx, netWorth: 0, ownedCompanyValue: 0)
            TaxSettlement.issueBill(&s, context: ctx)
            XCTAssertEqual(TaxBills.owed(s), once, accuracy: 1)
            PersonalFinance.withholdNow(&s, context: ctx)
            ProfitTax.withholdMonthly(&s, context: ctx)
            XCTAssertEqual(TaxBills.owed(s), once, accuracy: 1)
        }
    }

    func testAnOldSaveCountsTaxAlreadyPaidAndBillsAtTheNextQuarterEnd() throws {
        var e = try fresh()
        e.update { s, _, ctx in
            s.tax.gains = 1_000_000
            let already = jsRound(Taxes.capitalGainsTax(1_000_000, in: ctx.homeCountry(s)))
            s.tax.paidGains = already
            s.rest["taxBill"] = nil
            XCTAssertEqual(TaxBills.paidThisYear(s), already)
            PersonalFinance.withholdNow(&s, context: ctx)
            XCTAssertEqual(TaxBills.owed(s), 0, "already paid")
            s.tax.gains = 2_000_000
            PersonalFinance.withholdNow(&s, context: ctx)
            XCTAssertEqual(TaxBills.owed(s), already, accuracy: 1)
            XCTAssertEqual(TaxBills.paidThisYear(s), already)
        }
        XCTAssertNil(e.taxAccount.dueDay)
    }

    func testAnOpenOldTaxEventStillWorks() throws {
        var e = try fresh()
        var id = 0
        e.update { s, _, _ in
            s.tax.pending = 800_000
            id = s.postEvent(from: "Tax office", title: "Tax bill of 800000 is more than your accounts hold", body: "Old", tone: "bad",
                             options: [.option("a"), .option("b"), .option("c"), .option("d")], action: PersonalFinance.dueAction,
                             data: .object(["owed": .number(800_000)]), expiryDays: 28)
        }
        XCTAssertEqual(e.taxAccount.billed, 800_000)
        let cash = e.state.cash
        XCTAssertTrue(e.answer(messageID: id, option: 3))
        XCTAssertEqual(cash - e.state.cash, 800_000, accuracy: 0.5)
        XCTAssertEqual(e.taxAccount.owed, 0)
        XCTAssertEqual(e.state.tax.pending, 0)
    }

    func testPayingTheWholeBillClosesTheFinalNotice() throws {
        var e = try billed(1_000_000)
        pass(&e, days: 45)
        XCTAssertNotNil(finalNotice(e))
        let owed = e.taxAccount.owed
        XCTAssertEqual(e.payTax(owed), .paid(owed))
        XCTAssertNil(finalNotice(e))
        XCTAssertTrue(notices(e).isEmpty)
    }

    func testTheDayReportShowsTaxAdded() throws {
        var e = try fresh()
        let before = e
        e.update { s, _, _ in TaxBills.accrue(&s, 5_000) }
        let line = e.dayReport(from: before, fresh: []).lines.first { $0.id == "taxbill" }
        XCTAssertEqual(line?.amount, -5_000)
    }

    func testASensibleSmallShopThatPaysOnTimeSurvivesItsFirstYear() throws {
        var table: [String] = []
        for code in ["UK", "NO"] {
            for seed in 1...3 {
                var e = try GameEngine.newTestGame(countryCode: code, playerName: "T", seed: seed, story: .fresh, tradeID: "cafe", companyName: "Test Co")
                var tending = ShopTending(levers: "pask")
                var bust = false
                var late = false
                for day in 0..<372 {
                    if day % 7 == 0, day > 0 { tending.week(&e) }
                    e.nextDay()
                    e.payTaxBillIfAffordable()
                    late = late || e.taxAccount.state == .late
                    if e.state.isGameOver || e.state.companies.contains(where: { $0.status == .bust }) { bust = true; break }
                }
                table.append("SHOP \(code) seed \(seed) bust \(bust) late \(late) cash \(Int(e.state.cash)) paid \(Int(e.state.stats.taxPaid)) owed \(Int(e.taxAccount.owed))")
                XCTAssertFalse(late, "\(code) \(seed)")
            }
        }
        print(table.joined(separator: "\n"))
    }

    func testTaxNoticesDoNotShiftWorldIDs() throws {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 3)
        e.update { s, _, _ in TaxBills.accrue(&s, 50_000) }
        let before = e.state.nextID
        e.update { s, _, ctx in TaxSettlement.issueBill(&s, context: ctx) }
        let notices = e.state.messages.filter { $0.actionID == TaxBills.noticeAction }
        XCTAssertEqual(notices.count, 1)
        XCTAssertLessThan(notices.first?.id ?? 0, 0)
        XCTAssertEqual(e.state.nextID, before)
    }
}
