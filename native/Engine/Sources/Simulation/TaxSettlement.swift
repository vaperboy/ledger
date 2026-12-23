import Foundation
import GameCore
import Countries
import Finance
import Businesses
import Investments

public enum TaxSettlement {
    static let refreshWeeks = 4
    static let planMargin = 0.02
    static let collectionMargin = 0.06
    static let planMonths = 12
    static let finalNoticeExpiryDays = 14

    static func ownedCompanyValue(_ s: GameState, data: GameData) -> Double {
        s.companies.filter { $0.status != .sold }.reduce(0) { $0 + Valuation.companyValue($1, state: s, trades: data.catalog) * $1.ownership / 100 }
    }

    static func withholdWealthTax(_ s: inout GameState, data: GameData, context: FinanceContext) {
        guard context.homeCountry(s).wealthRate > 0 else { return }
        let nw = Valuation.netWorth(s, trades: data.catalog).total
        PersonalFinance.withholdWealthTax(&s, context: context, netWorth: nw, ownedCompanyValue: ownedCompanyValue(s, data: data))
    }

    static func refresh(_ s: inout GameState, data: GameData, context: FinanceContext) {
        if let last = s.rest["taxEst"], !last.isNull, s.week - last["week"].int < refreshWeeks, s.week >= last["week"].int { return }
        let nw = Valuation.netWorth(s, trades: data.catalog).total
        let owned = ownedCompanyValue(s, data: data)
        let b = PersonalFinance.breakdown(s, context: context, netWorth: nw, ownedCompanyValue: owned)
        s.rest["taxEst"] = b.json

        let base = context.homeCurrency(s).scaledPrice(10000)
        var line = PersonalFinance.creditLine(s, base: base, netWorth: nw)
        if line < s.overdraftLimit { line = max(line, min(s.overdraftLimit, -s.cash)) }
        s.overdraftLimit = line

    }

    static func isQuarterEnd(week: Int, day: Int) -> Bool {
        GameCalendar.isMonthEnd(week: week, day: day) && GameCalendar.date(week: week, dayOffset: day).month % 3 == 2
    }

    static func nextBillText(_ s: GameState) -> String {
        let last = s.week * 7 + s.day + 100
        let end = (s.week * 7 + s.day...last).first { isQuarterEnd(week: $0 / 7, day: $0 % 7) } ?? last
        return GameCalendar.dateString(week: end / 7, dayOffset: end % 7)
    }

    static func issueBill(_ s: inout GameState, context: FinanceContext) {
        TaxBills.adoptOldBalance(&s)
        var r = TaxBills.record(s)
        let floor = context.homeCurrency(s).scaledPrice(TaxBills.billFloor)
        guard r.accrued > 0, r.accrued >= floor || r.dueDay != nil else { return }
        r.billed += r.accrued
        r.accrued = 0
        let fresh = r.dueDay == nil
        if fresh {
            r.dueDay = s.contractDay + TaxBills.termDays
            r.sent = [TaxBills.termDays]
            r.collectedDay = nil
        }
        TaxBills.store(&s, r)
        if fresh { notify(&s, context: context, daysLeft: TaxBills.termDays) }
    }

    static func day(_ s: inout GameState, data: GameData, context: FinanceContext) {
        TaxBills.adoptOldBalance(&s)
        var r = TaxBills.record(s)
        guard let due = r.dueDay, TaxBills.billDue(s) > 0 else { return }
        let today = s.contractDay
        if today <= due {
            let left = due - today
            let crossed = ([TaxBills.termDays] + TaxBills.reminderDays).filter { left <= $0 && !r.sent.contains($0) }
            guard !crossed.isEmpty else { return }
            r.sent += crossed
            TaxBills.store(&s, r)
            notify(&s, context: context, daysLeft: left)
            return
        }
        let firstLateDay = r.lateDay == nil
        if firstLateDay {
            r.lateDay = today
            r.penalty = jsRound(r.billed * TaxBills.penaltyShare)
            r.chargedDay = due
            s.credit = clamp(s.credit - Payments.missedInstalmentCreditDrop, 0, 100)
        }
        let home = context.homeCountry(s)
        let rate = Banking.overdraftRate(state: s, country: home, home: home, personal: true)
        r.interest += r.billed * rate / 365 * Double(max(0, today - max(r.chargedDay, due)))
        r.chargedDay = today
        TaxBills.store(&s, r)
        let cur = context.homeCurrency(s)
        if firstLateDay {
            TaxBills.removeReminders(&s)
            s.addMessage(from: "Tax office", title: "Tax bill of \(cur.amount(TaxBills.billDue(s))): late",
                         body: "The bill was not paid in time. A penalty of \(cur.amount(r.penalty)) was added, interest is charged every day and your credit rating fell. "
                             + "No new loans or payment contracts until it is paid. Pay it in Bank.",
                         tone: "bad", action: TaxBills.noticeAction, sev: 3, ownID: TaxBills.noticeID(&s))
        }
        if today - due >= TaxBills.collectionDaysLate {
            collect(&s, context: context)
        } else if today - due >= TaxBills.finalNoticeDaysLate, !r.finalNotice {
            r.finalNotice = true
            TaxBills.store(&s, r)
            sendFinalNotice(&s, due: due, context: context)
        }
    }

    private static func notify(_ s: inout GameState, context: FinanceContext, daysLeft: Int) {
        TaxBills.removeReminders(&s)
        guard let due = TaxBills.record(s).dueDay else { return }
        let amount = context.homeCurrency(s).amount(TaxBills.billDue(s))
        let date = GameCalendar.dateString(week: 0, dayOffset: due)
        let when = daysLeft >= TaxBills.termDays ? "due \(date)" : daysLeft <= 0 ? "due today" : daysLeft == 1 ? "1 day left" : "\(daysLeft) days left"
        s.addMessage(from: "Tax office", title: "Tax bill of \(amount): \(when)",
                     body: "Pay \(amount) in Bank by \(date). You can pay part of it or all of it. After that date there is a penalty and interest.",
                     tone: daysLeft <= 7 ? "bad" : "n", action: TaxBills.noticeAction, ownID: TaxBills.noticeID(&s))
    }

    private static func sendFinalNotice(_ s: inout GameState, due: Int, context: FinanceContext) {
        guard !s.messages.contains(where: { $0.status == "open" && $0.actionID == PersonalFinance.dueAction }) else { return }
        let owed = TaxBills.billDue(s)
        let cur = context.homeCurrency(s)
        let date = GameCalendar.dateString(week: 0, dayOffset: due + TaxBills.collectionDaysLate)
        s.postEvent(kind: "ask", from: "Tax office", title: "Tax bill of \(cur.amount(owed)): final notice",
                    body: "\(cur.amount(owed)) of tax is still not paid. Choose how to pay it. On \(date) the tax office takes it itself: from your account, "
                        + "keeping next week's wages and rent, then from your investments, and the rest as a payment plan at a higher rate.",
                    tone: "bad", options: [.option("Sell investments", "Funds and crypto are sold for as much as it takes. Tax on the gains goes on your next bill."),
                                           .option("Loan against your companies", "A bank loan secured on your share of the companies you own, over 5 years."),
                                           .option("Payment plan", "The tax office lets you pay in 12 monthly instalments, with interest."),
                                           .option("Take it from the account", "The balance is charged now and the account may go overdrawn.")],
                    action: PersonalFinance.dueAction, data: .object(["owed": .number(owed)]), expiryDays: finalNoticeExpiryDays)
    }

    static func nextWeekCommitments(_ s: GameState, context: FinanceContext) -> Double {
        let rent = s.companies.filter { $0.status.isLive }.reduce(0) { $0 + s.totalWeeklyRent(of: $1) }
        return context.weeklyPayroll(s) + rent
    }

    static func collect(_ s: inout GameState, context: FinanceContext) {
        let total = TaxBills.billDue(s)
        guard total > 0 else { return }
        let cur = context.homeCurrency(s)
        let fromAccount = min(total, max(0, (s.cash - nextWeekCommitments(s, context: context)).rounded(.down)))
        TaxBills.charge(&s, fromAccount, label: "Tax office: collected from your account")
        var sold = 0.0
        var left = TaxBills.billDue(s)
        if left > 0 {
            let before = s.cash
            sellInvestments(&s, need: left, currency: cur)
            sold = min(left, max(0, (s.cash - before).rounded(.down)))
            TaxBills.charge(&s, sold, label: "Tax office: collected from your investments")
            PersonalFinance.withholdNow(&s, context: context)
        }
        left = TaxBills.billDue(s)
        if left > 0 { startPlan(&s, owed: left, margin: collectionMargin, name: "Tax collection plan") }
        var r = TaxBills.record(s)
        r.collectedDay = s.contractDay
        TaxBills.store(&s, r)
        var parts: [String] = []
        if fromAccount > 0 { parts.append("\(cur.amount(fromAccount)) came from your account") }
        if sold > 0 { parts.append("\(cur.amount(sold)) from your investments") }
        if left > 0 { parts.append("\(cur.amount(left)) is now a payment plan over \(planMonths) months") }
        s.addMessage(from: "Tax office", title: "The tax office collected your late bill",
                     body: "Your bill of \(cur.amount(total)) was collected. " + parts.joined(separator: ", ") + ". Your companies were not touched.",
                     tone: "bad", sev: 3, ownID: TaxBills.noticeID(&s))
    }

    private static func sellInvestments(_ s: inout GameState, need: Double, currency cur: Currency) {
        let holdings = marketHoldings(s)
        var left = need * 1.02
        for h in holdings where left > 0 {
            let f = min(1, left / max(1, h.value))
            Brokerage.sell(&s, h.kind, h.symbol, fraction: f, currency: cur)
            left -= h.value * f
        }
    }

    private static func startPlan(_ s: inout GameState, owed: Double, margin: Double, name: String) {
        var plan = Loan(raw: [:])
        plan.id = s.makeID()
        plan.kind = "cons"
        plan.name = name
        plan.balance = owed
        plan.originalAmount = owed
        plan.margin = margin
        plan.termMonths = planMonths
        plan.startWeek = s.week
        plan.monthlyPayment = Banking.payment(principal: owed, margin: margin, months: Double(planMonths), state: s)
        s.loans.append(plan)
        TaxBills.clear(&s, owed)
    }

    public static func refusal(_ s: GameState, option idx: Int, data: GameData, context: FinanceContext) -> String? {
        let owed = TaxBills.billDue(s)
        guard owed > 0 else { return nil }
        let cur = context.homeCurrency(s)
        let need = max(0, owed - max(0, s.cash))
        switch idx {
        case 0:
            let worth = marketHoldings(s).reduce(0) { $0 + $1.value }
            return worth >= need * 1.02 ? nil : "Your investments are worth \(cur.amount(worth)), \(cur.amount(need * 1.02)) is needed."
        case 1:
            let nw = Valuation.netWorth(s, trades: data.catalog).total
            let collateral = ownedCompanyValue(s, data: data) * 0.5
            let off = Banking.offer(kind: "lomb", amount: need, state: s, netWorth: nw, collateral: collateral, forTax: true, context: context)
            let amount = need.rounded(.up)
            return amount <= off.maximum ? nil : "The bank would lend \(cur.amount(off.maximum)) against your companies, \(cur.amount(amount)) is needed."
        default:
            return nil
        }
    }

    @discardableResult
    public static func answer(_ s: inout GameState, message m: Message, option idx: Int, data: GameData, context: FinanceContext) -> Bool {
        TaxBills.adoptOldBalance(&s)
        let owed = TaxBills.billDue(s)
        guard owed > 0 else { return true }
        let cur = context.homeCurrency(s)
        let need = max(0, owed - max(0, s.cash))
        switch idx {
        case 0:
            let worth = marketHoldings(s).reduce(0) { $0 + $1.value }
            guard worth >= need * 1.02 else {
                s.note("Your investments are worth \(cur.amount(worth)), not enough for the \(cur.amount(owed)) owed. Choose another way.", tone: "bad")
                return false
            }
            if need > 0 { sellInvestments(&s, need: need, currency: cur) }
            PersonalFinance.withholdNow(&s, context: context)
            TaxBills.charge(&s, owed, label: "Tax office: bill paid from investments")
        case 1:
            let nw = Valuation.netWorth(s, trades: data.catalog).total
            let collateral = ownedCompanyValue(s, data: data) * 0.5
            let off = Banking.offer(kind: "lomb", amount: need, state: s, netWorth: nw, collateral: collateral, forTax: true, context: context)
            let amount = need.rounded(.up)
            guard amount <= off.maximum else {
                s.note("The bank would lend \(cur.amount(off.maximum)) against your companies, less than the \(cur.amount(amount)) needed. Choose another way.", tone: "bad")
                return false
            }
            if amount > 0 {
                guard case .ok(let loan) = Banking.take(kind: "lomb", amount: max(amount, cur.scaledPrice(5000)), termMonths: 60, state: &s, netWorth: nw,
                                                        collateral: collateral, forTax: true, context: context) else {
                    s.note("The bank declined the loan. Choose another way.", tone: "bad")
                    return false
                }
                if let li = s.loans.firstIndex(where: { $0.id == loan.id }) { s.loans[li].name = "Tax loan (secured on your companies)" }
            }
            TaxBills.charge(&s, owed, label: "Tax office: bill paid with a bank loan")
        case 2:
            startPlan(&s, owed: owed, margin: planMargin, name: "Tax payment plan")
            if let plan = s.loans.last {
                s.note("The tax office agreed a payment plan: \(cur.amount(plan.monthlyPayment)) a month for \(planMonths) months.", tone: "n")
            }
        default:
            TaxBills.charge(&s, owed, label: "Tax office: bill taken from your account")
        }
        return true
    }

    struct Holding { var kind: Brokerage.Kind; var symbol: String; var value: Double }

    static func marketHoldings(_ s: GameState) -> [Holding] {
        var out: [Holding] = []
        let kinds: [(Brokerage.Kind, String)] = [(.fund, "funds"), (.crypto, "crypto")]
        for (kind, key) in kinds {
            for sym in (s.rest[StateKey.investments]?[key].object.keys.sorted() ?? []) {
                let v = Brokerage.positionValue(s, kind, sym)
                if v > 0 { out.append(Holding(kind: kind, symbol: sym, value: v)) }
            }
        }
        return out
    }
}

public extension GameEngine {
    func taxEstimate() -> PersonalFinance.TaxBreakdown {
        if let b = PersonalFinance.storedEstimate(state) { return b }
        let nw = Valuation.netWorth(state, trades: data.catalog).total
        return PersonalFinance.breakdown(state, context: context, netWorth: nw, ownedCompanyValue: TaxSettlement.ownedCompanyValue(state, data: data))
    }

    func lastTaxAssessment() -> PersonalFinance.TaxBreakdown? { PersonalFinance.lastAssessment(state) }
}

public enum TaxAccountState: String, Equatable, Sendable {
    case none, building, due, soon, late, finalNotice, collected
}

public struct TaxAccount: Equatable, Sendable {
    public var accrued: Double
    public var billed: Double
    public var dueDay: Int?
    public var daysLeft: Int?
    public var dueText: String
    public var nextBillText: String
    public var penalty: Double
    public var interest: Double
    public var paidThisYear: Double
    public var estimateYear: Double
    public var state: TaxAccountState
    public var blockedReason: String?
    public var bill: Double { billed + penalty + interest }
    public var owed: Double { accrued + bill }
    public var isLate: Bool { state == .late || state == .finalNotice }
}

public extension GameEngine {
    static let taxSoonDays = 7
    static let taxCollectedShownDays = 30

    var taxAccount: TaxAccount {
        let r = TaxBills.record(state)
        let today = state.contractDay
        let billed = r.billed + max(0, state.tax.pending)
        let penalty = r.penalty, interest = jsRound(r.interest)
        let accrued = max(0, r.accrued)
        let dueDay = r.dueDay ?? (state.tax.pending > 0 ? today + TaxBills.termDays : nil)
        var status: TaxAccountState = accrued > 0 ? .building : .none
        var dueText = ""
        if let due = dueDay, billed + penalty + interest > 0 {
            if today > due {
                let late = today - due
                status = late >= TaxBills.finalNoticeDaysLate ? .finalNotice : .late
                dueText = late == 1 ? "1 day late" : "\(late) days late"
            } else {
                status = due - today <= Self.taxSoonDays ? .soon : .due
                dueText = "Due \(GameCalendar.dateString(week: 0, dayOffset: due))"
            }
        } else if let collected = r.collectedDay, today - collected < Self.taxCollectedShownDays {
            status = .collected
        }
        return TaxAccount(accrued: accrued, billed: billed, dueDay: dueDay, daysLeft: dueDay.map { max(0, $0 - today) }, dueText: dueText,
                          nextBillText: TaxSettlement.nextBillText(state), penalty: penalty, interest: interest, paidThisYear: TaxBills.paidThisYear(state), estimateYear: taxEstimate().annual,
                          state: status, blockedReason: TaxBills.blockedReason(state))
    }

    @discardableResult
    mutating func payTax(_ amount: Double) -> TaxPaymentResult {
        var out = TaxPaymentResult.refused("There is no tax to pay.")
        update { s, _, _ in out = TaxBills.pay(&s, amount: amount) }
        return out
    }

    @discardableResult
    mutating func payTaxBillIfAffordable() -> Bool {
        let due = TaxBills.billDue(state)
        guard due > 0, state.cash >= due else { return false }
        if case .paid = payTax(due) { return true }
        return false
    }
}
