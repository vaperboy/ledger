import Foundation
import GameCore
import Countries

public enum TaxPaymentResult: Equatable, Sendable {
    case paid(Double)
    case refused(String)
}

public enum TaxBills {
    public struct Record: Codable, Equatable, Sendable {
        public var accrued = 0.0
        public var billed = 0.0
        public var dueDay: Int?
        public var penalty = 0.0
        public var interest = 0.0
        public var paid = 0.0
        public var paidYear = 0
        public var added = 0.0
        public var sent: [Int] = []
        public var lateDay: Int?
        public var chargedDay = 0
        public var finalNotice = false
        public var collectedDay: Int?
        public var notices = 0
    }

    static let key = "taxBill"
    public static let noticeAction = "taxbill"
    public static let termDays = 30
    public static let reminderDays = [15, 7, 3, 1]
    public static let finalNoticeDaysLate = 15
    public static let collectionDaysLate = 30
    public static let penaltyShare = 0.05
    public static let billFloor = 500.0
    public static let paymentLabel = "Tax office: tax paid"
    public static let blockedText = "Your tax bill is late. Pay it in Bank before you take a new loan or payment contract."

    public static func record(_ s: GameState) -> Record {
        if let stored = s.rest[key]?.decoded(as: Record.self) { return stored }
        var r = Record()
        let t = s.tax
        r.paid = max(0, t.withheld + t.paidDividend + t.paidGains + t.paidInterest + t.paidWealth)
        r.paidYear = GameCalendar.year(week: s.week)
        return r
    }

    public static func store(_ s: inout GameState, _ r: Record) { s.rest[key] = JSONValue(encoding: r) }

    public static func noticeID(_ s: inout GameState) -> Int {
        var r = record(s)
        r.notices += 1
        store(&s, r)
        return -r.notices
    }

    public static func accrue(_ s: inout GameState, _ amount: Double) {
        guard amount.isFinite, amount != 0 else { return }
        var r = record(s)
        r.accrued += amount
        r.added += amount
        store(&s, r)
    }

    public static func adoptOldBalance(_ s: inout GameState) {
        let old = s.tax.pending
        guard old > 0 else { return }
        var r = record(s)
        r.billed += old
        if r.dueDay == nil { r.dueDay = s.contractDay + termDays }
        store(&s, r)
        s.tax.pending = 0
    }

    public static func billDue(_ s: GameState) -> Double {
        let r = record(s)
        return r.billed + r.penalty + jsRound(r.interest) + max(0, s.tax.pending)
    }

    public static func owed(_ s: GameState) -> Double { billDue(s) + max(0, record(s).accrued) }

    public static func hasBill(_ s: GameState) -> Bool { billDue(s) > 0 }

    public static func isLate(_ s: GameState) -> Bool {
        guard let due = record(s).dueDay else { return false }
        return s.contractDay > due && billDue(s) > 0
    }

    public static func blockedReason(_ s: GameState) -> String? { isLate(s) ? blockedText : nil }

    public static func pay(_ s: inout GameState, amount: Double) -> TaxPaymentResult {
        adoptOldBalance(&s)
        let total = owed(s)
        guard total > 0 else { return .refused("There is no tax to pay.") }
        guard amount.isFinite, jsRound(amount) > 0 else { return .refused("Enter an amount above zero.") }
        let sum = min(jsRound(amount), total)
        guard s.cash >= sum else { return .refused("Not enough money in your account.") }
        charge(&s, sum, label: paymentLabel)
        return .paid(sum)
    }

    public static func charge(_ s: inout GameState, _ sum: Double, label: String) {
        guard sum > 0 else { return }
        Payments.playerPays(&s, sum, label: label)
        clear(&s, sum)
    }

    public static func clear(_ s: inout GameState, _ sum: Double) {
        adoptOldBalance(&s)
        var r = record(s)
        let hadBill = r.dueDay != nil
        var left = min(sum, owed(s))
        let penalty = min(left, r.penalty)
        r.penalty -= penalty
        left -= penalty
        let interest = min(left, jsRound(r.interest))
        r.interest = max(0, jsRound(r.interest) - interest)
        left -= interest
        s.stats.interestPaid += interest
        let billed = min(left, r.billed)
        r.billed -= billed
        left -= billed
        let early = min(left, max(0, r.accrued))
        r.accrued -= early
        countPaid(&s, &r, billed + early)
        let cleared = hadBill && r.billed + r.penalty + r.interest < 0.5
        if cleared { closeBill(&r) }
        store(&s, r)
        if cleared { closeNotices(&s) }
    }

    public static func settleYear(_ s: inout GameState, _ total: Double) {
        accrue(&s, total)
        var r = record(s)
        guard r.accrued < 0 else { return }
        var credit = -r.accrued
        r.accrued = 0
        let offset = min(credit, r.billed)
        r.billed -= offset
        credit -= offset
        let cleared = r.dueDay != nil && r.billed + r.penalty + r.interest < 0.5
        if cleared { closeBill(&r) }
        if credit > 0 {
            Payments.playerReceives(&s, credit, label: "Tax office: tax refund")
            countPaid(&s, &r, -credit)
        }
        store(&s, r)
        if cleared { closeNotices(&s) }
    }

    public static func paidThisYear(_ s: GameState) -> Double {
        let r = record(s)
        return r.paidYear == GameCalendar.year(week: s.week) ? r.paid : 0
    }

    private static func countPaid(_ s: inout GameState, _ r: inout Record, _ amount: Double) {
        let year = GameCalendar.year(week: s.week)
        if r.paidYear != year { r.paid = 0; r.paidYear = year }
        r.paid += amount
        s.stats.taxPaid += amount
    }

    private static func closeBill(_ r: inout Record) {
        r.billed = 0
        r.penalty = 0
        r.interest = 0
        r.dueDay = nil
        r.lateDay = nil
        r.sent = []
        r.finalNotice = false
    }

    public static func removeReminders(_ s: inout GameState) {
        s.messages.removeAll { $0.actionID == noticeAction }
    }

    private static func closeNotices(_ s: inout GameState) {
        removeReminders(&s)
        for i in s.messages.indices where s.messages[i].status == "open" && s.messages[i].actionID == PersonalFinance.dueAction {
            s.messages[i].set("status", "done")
            s.dequeueEvent(s.messages[i].id)
        }
    }
}
