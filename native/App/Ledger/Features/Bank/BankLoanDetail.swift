import SwiftUI
import GameCore
import Countries
import Finance
import Businesses
import Simulation

enum LoanSheetStep { case overview, instalment, payPart, payOff }

struct LoanDetailSummary: ScreenSummary {
    let name: String
    let number: String
    let balance: Double
    let principal: Double
    let repaid: Double
    let rateText: String
    let periodText: String
    let instalment: Double
    let thisMonthSettled: Bool
    let nextInstalmentText: String
    let lender: String
    let borrowerName: String
    let arrangementFee: Double
    let currency: Currency
    let accountBalance: Double

    private struct Box: ScreenSummary {
        let value: LoanDetailSummary?
    }

    @MainActor static func make(_ store: GameStore, _ loanID: Int) -> LoanDetailSummary? {
        store.summary("bank.loan.\(loanID)", { (e: GameEngine) -> Box in Box(value: build(e, loanID)) })?.value
    }

    private static func build(_ e: GameEngine, _ loanID: Int) -> LoanDetailSummary? {
        guard let rec = e.loanRecords().first(where: { $0.id == loanID }) else { return nil }
        let cur: Currency = e.homeCurrency
        return LoanDetailSummary(
            name: rec.name, number: rec.number, balance: rec.balance, principal: rec.principal,
            repaid: rec.principal > 0 ? max(0, min(1, 1 - rec.balance / rec.principal)) : 0,
            rateText: Figures.percent(rec.yearlyRate, decimals: 2) + " a year",
            periodText: "\(rec.termMonths.countText("month")) (\(rec.monthsLeft) left)",
            instalment: rec.instalment, thisMonthSettled: rec.thisMonthSettled, nextInstalmentText: rec.nextInstalmentText,
            lender: rec.lender, borrowerName: rec.borrowerName, arrangementFee: rec.arrangementFee,
            currency: cur, accountBalance: e.state.cash)
    }
}

private struct LoanPayoffQuoteValue {
    let balance: Double
    let accrued: Double
    let total: Double
}

struct LoanDetailSheet: View {
    @Environment(GameStore.self) var store
    @Environment(\.dismiss) private var systemDismiss
    @Environment(\.popupClose) private var popupClose
    var loanID: Int

    @State private var step: LoanSheetStep = .overview
    @State private var shown: LoanDetailSummary?
    @State private var schedule: [LoanScheduleRow]?
    @State private var payPart: Double = 0
    @State private var payText: String = ""
    @State private var quote: LoanPayoffQuoteValue?
    @State private var paidOff = false
    @State private var sealed = false
    @State private var hold: Double = 0
    @State private var settled = false

    private func close() { if let popupClose { popupClose() } else { systemDismiss() } }

    private func go(_ next: LoanSheetStep) {
        withAnimation(MBMotion.enter) { step = next }
    }

    var body: some View {
        let live: LoanDetailSummary? = LoanDetailSummary.make(store, loanID)
        Group {
            if let s = live ?? shown {
                VStack(alignment: .leading, spacing: MB.Space.gutter) {
                    if step != .overview {
                        MBRoundButton(icon: .back, label: "Back") { go(.overview) }
                    }
                    Group {
                        switch step {
                        case .overview: overview(s)
                        case .instalment: instalmentStep(s)
                        case .payPart: payPartStep(s)
                        case .payOff: payOffStep(s)
                        }
                    }
                    .id(step)
                    .transition(.asymmetric(insertion: .opacity.combined(with: .offset(x: 12)), removal: .opacity.combined(with: .offset(x: -12))))
                }
            } else {
                MBEmptyState.nothingYet(title: "This loan is paid off.", action: nil)
            }
        }
        .onAppear { shown = live }
        .onChange(of: live) { _, new in if let new { shown = new } }
    }

    private func overview(_ s: LoanDetailSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.gutter) {
            VStack(spacing: MB.Space.s) {
                ZStack {
                    MBRingGauge(value: paidOff ? 1 : s.repaid, label: "Repaid", tone: .brass, size: .s96)
                        .mbGaugeSettle(paidOff ? 1 : s.repaid)
                    if paidOff {
                        MBSeal(text: "Paid", feel: nil, cue: nil)
                            .mbSealLand(sealed)
                            .scaleEffect(1 + hold * 0.02)
                    }
                }
                MBRollingFigure(value: paidOff ? 0 : s.balance, currency: s.currency, role: .heroFigure, kind: .cost)
                Text(s.principal > 0 ? "left to pay of " + s.currency.amount(s.principal) : "left to pay").mbText(.caption)
            }
            .frame(maxWidth: .infinity)
            HStack(spacing: MB.Space.s) {
                Button("Pay off early") { enterPayOff() }
                    .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                    .accessibilityIdentifier("loan-payoff")
                Button("Pay back part") { go(.payPart) }
                    .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                    .accessibilityIdentifier("loan-pay-part")
            }
            terms(s)
            scheduleBlock(s)
        }
        .mbSheetFooter {
            if !s.thisMonthSettled {
                Button("Pay this month's instalment") { go(.instalment) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                    .accessibilityIdentifier("loan-pay-instalment")
            } else {
                Text("This month's instalment is paid. It is not taken again on the due date.").mbText(.caption)
            }
        }
    }

    private func term(_ title: String, _ value: String, subtitle: String? = nil, color: Color = MB.ink) -> some View {
        MBRow(title: title, subtitle: subtitle) { Text(value).mbText(.body, color: color) }
    }

    private func terms(_ s: LoanDetailSummary) -> some View {
        VStack(spacing: 0) {
            term("Interest rate", s.rateText)
            MBHairline()
            term("Repayment period", s.periodText)
            MBHairline()
            term("Monthly payment", s.currency.amount(s.instalment), subtitle: s.thisMonthSettled ? "This month's is paid" : nil)
            MBHairline()
            term("Next payment", s.nextInstalmentText)
            MBHairline()
            term("Lender", s.lender)
            MBHairline()
            term("Borrower", s.borrowerName)
            MBHairline()
            term("Paid out into", "Your account", subtitle: s.arrangementFee > 0.5 ? "Arrangement fee " + s.currency.compact(s.arrangementFee) : nil)
        }
        .frame(maxWidth: .infinity)
        .mbCard(lift: .flat)
    }

    private func scheduleBlock(_ s: LoanDetailSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Button(schedule == nil ? "Repayment schedule" : "Hide schedule") { toggleSchedule() }
                .buttonStyle(MBQuietButtonStyle())
                .accessibilityIdentifier("loan-schedule")
            if let rows = schedule {
                if rows.isEmpty {
                    MBEmptyState.nothingYet(title: "Nothing is left to schedule.", action: nil)
                } else {
                    LazyVStack(spacing: 0) {
                        ForEach(Array(rows.enumerated()), id: \.element.id) { (n: Int, r: LoanScheduleRow) in
                            MBRow(title: r.dateText, subtitle: "Payment \(r.number)") {
                                VStack(alignment: .trailing, spacing: MB.Space.xxs) {
                                    MBMoney(amount: r.payment, currency: s.currency, role: .rowFigure, kind: .cost)
                                    Text("Left " + s.currency.compact(r.balance)).mbText(.caption)
                                }
                            }
                            .mbStagger(n < 12 ? n : 0)
                        }
                    }
                    Text("At today's rate. The bank re-works the instalment each month at that month's rate.").mbText(.caption)
                }
            }
        }
    }

    private func toggleSchedule() {
        if schedule == nil {
            let rows: [LoanScheduleRow] = store.engine?.loanSchedule(loanID: loanID) ?? []
            withAnimation(MBMotion.enter) { schedule = rows }
        } else {
            withAnimation(MBMotion.enter) { schedule = nil }
        }
    }

    private func tile(_ title: String, _ value: Double, _ s: LoanDetailSummary, kind: MBMoneyKind, feedback: Bool, tint: Color? = nil, short: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text(title).mbText(.caption)
            MBRollingFigure(value: value, currency: s.currency, role: .cardFigure, kind: kind, tint: tint, feedback: feedback)
            if short { MBStatusPill(text: "Short", state: .bad) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbWell()
    }

    private func instalmentStep(_ s: LoanDetailSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.gutter) {
            Text("Pay this month's instalment now").mbText(.cardTitle)
            HStack(spacing: MB.Space.s) {
                tile("Your account", s.accountBalance, s, kind: .amount, feedback: true)
                tile("Left to pay", s.balance, s, kind: .cost, feedback: false)
            }
            .scaleEffect(settled ? 1 : 0.985)
            Text("\(s.currency.amount(s.instalment)) is taken today. It is not taken again at month end, and the loan keeps its schedule.").mbText(.caption)
            MBConfirmButton(title: "Pay " + s.currency.compact(s.instalment), doneTitle: "Paid", tone: .gold, action: payInstalment).direct()
        }
    }

    private func payInstalment() {
        guard BankPay.instalment(store, loanID: loanID) else { return }
        withAnimation(MBMotion.roll, completionCriteria: .logicallyComplete) {
            settled = true
        } completion: {
            settled = false
            go(.overview)
        }
    }

    private var payAmount: Double { max(0, min(payPart, shown?.balance ?? 0)) }

    private func setPart(_ v: Double) {
        payPart = v
        payText = v > 0 ? String(Int(v.rounded())) : ""
    }

    private func payPartStep(_ s: LoanDetailSummary) -> some View {
        let pay: Double = max(0, min(payPart, s.balance))
        let short: Bool = s.accountBalance < pay
        return VStack(alignment: .leading, spacing: MB.Space.gutter) {
            HStack(spacing: MB.Space.s) {
                MBChip(title: "One instalment") { setPart(min(s.balance, s.instalment)) }
                MBChip(title: "Half") { setPart((s.balance / 2).rounded()) }
                MBChip(title: "All") { setPart(s.balance) }
            }
            MBField(text: $payText, prefix: s.currency.country.currencySymbol, message: nil, isAmount: true)
                .accessibilityIdentifier("loan-part-amount")
                .onChange(of: payText) { _, new in
                    let cleaned: String = new.filter { $0.isNumber || $0 == "." }
                    payPart = Double(cleaned) ?? 0
                }
            HStack(spacing: MB.Space.s) {
                tile("You pay now", pay, s, kind: .cost, feedback: false)
                tile("Left after", max(0, s.balance - pay), s, kind: .cost, feedback: false)
                tile("Balance", s.accountBalance, s, kind: .amount, feedback: false, tint: short ? MB.loss : nil, short: short)
            }
            MBConfirmButton(title: pay > 0 ? "Pay back " + s.currency.compact(pay) : "Choose an amount", doneTitle: "Paid", tone: .gold, action: repayPart).direct()
                .disabled(pay <= 0 || short)
            if short { Text("Not enough in your account.").mbText(.caption, color: MB.loss) }
        }
    }

    private func repayPart() {
        guard let s = shown else { return }
        let pay: Double = payAmount
        let id: Int = loanID
        let full: Bool = pay >= s.balance - 0.5
        if store.act({ (g: inout GameEngine) -> Bool in g.repayLoan(id: id, amount: pay) }) == true {
            store.show(full ? "\(s.name) is paid off." : "\(s.currency.compact(pay)) paid back.", tone: "good")
            if full { finishPaidOff() } else { go(.overview) }
        } else {
            store.show("Not enough money to pay that back.", tone: "warn")
        }
    }

    private func enterPayOff() {
        guard let q = store.engine?.loanPayoffQuote(loanID: loanID) else {
            store.show("That loan is already paid off.", tone: "n")
            return
        }
        quote = LoanPayoffQuoteValue(balance: q.balance, accrued: q.accruedInterest, total: q.total)
        go(.payOff)
    }

    private func payOffStep(_ s: LoanDetailSummary) -> some View {
        let q: LoanPayoffQuoteValue = quote ?? LoanPayoffQuoteValue(balance: s.balance, accrued: 0, total: s.balance)
        let short: Bool = s.accountBalance < q.total
        return VStack(alignment: .leading, spacing: MB.Space.gutter) {
            VStack(spacing: 0) {
                MBRow(title: "Balance") { MBMoney(amount: q.balance, currency: s.currency, role: .rowFigure, kind: .cost, countsUp: true) }
                MBRow(title: "Interest since the last month end") { MBMoney(amount: q.accrued, currency: s.currency, role: .rowFigure, kind: .cost, countsUp: true) }
                MBHairline()
                MBRow(title: "Total") { MBMoney(amount: q.total, currency: s.currency, role: .bigFigure, kind: .cost, countsUp: true) }
            }
            Text("There is no early repayment fee, the interest still to come is saved and the loan ends today.").mbText(.caption)
            tile("Balance", s.accountBalance, s, kind: .amount, feedback: false, tint: short ? MB.loss : nil, short: short)
            MBConfirmButton(title: "Pay off " + s.currency.compact(q.total), doneTitle: "Paid off", tone: .gold, action: payOff).direct()
                .disabled(short)
        }
    }

    private func payOff() {
        guard let s = shown else { return }
        let id: Int = loanID
        let ok: Bool = store.act({ (g: inout GameEngine) -> Bool in g.payOffLoan(loanID: id) }) ?? false
        if ok {
            store.show("\(s.name) is paid off.", tone: "good")
            finishPaidOff()
        } else {
            store.show("Not enough money to pay \(s.name) off now.", tone: "warn")
        }
    }

    private func finishPaidOff() {
        paidOff = true
        go(.overview)
        withAnimation(MBMotion.reward, completionCriteria: .logicallyComplete) {
            sealed = true
        } completion: {
            withAnimation(MBMotion.clock(MBMotion.sweep).speed(MBMotion.speed), completionCriteria: .logicallyComplete) {
                hold = 1
            } completion: {
                close()
            }
        }
    }
}

@MainActor
enum BankPay {
    @discardableResult
    static func instalment(_ store: GameStore, loanID: Int) -> Bool {
        guard let e = store.engine, let l = e.state.loans.first(where: { $0.id == loanID }) else {
            store.show("That loan is already paid off.", tone: "n")
            return false
        }
        let cur: Currency = e.homeCurrency
        let result: Banking.EarlyInstalment? = store.act({ (g: inout GameEngine) -> Banking.EarlyInstalment in g.payLoanInstalmentNow(loanID: loanID) })
        switch result {
        case .paid(let amount)?:
            store.show("\(cur.compact(amount)) paid on \(l.name). It is not taken again at month end.", tone: "good")
            return true
        case .alreadySettled?:
            store.show("This month's instalment of \(l.name) is already paid.", tone: "n")
        case .notEnoughMoney?:
            store.show("Not enough money to pay that instalment now.", tone: "warn")
        case .noLoan?:
            store.show("That loan is already paid off.", tone: "n")
        case nil:
            break
        }
        return false
    }
}
