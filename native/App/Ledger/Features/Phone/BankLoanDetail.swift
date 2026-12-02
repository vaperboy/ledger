import SwiftUI
import GameCore
import Countries
import Finance
import Businesses
import Simulation

enum LoanSheetStep { case overview, instalment, payPart, payOff }

struct GuaranteeLine: Equatable, Sendable {
    let guaranteed: Bool
    let unavailable: String?
    let counter: Double?
    let lastOffer: Double
}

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
    let personallyGuaranteed: Bool
    let missedInstalments: Int
    let currency: Currency
    let accountBalance: Double
    let guarantee: GuaranteeLine?

    private struct Box: ScreenSummary {
        let value: LoanDetailSummary?
    }

    @MainActor static func make(_ store: GameStore, _ loanID: Int) -> LoanDetailSummary? {
        store.summary("bank.loan.\(loanID)", { (e: GameEngine) -> Box in Box(value: build(e, loanID)) })?.value
    }

    private static func build(_ e: GameEngine, _ loanID: Int) -> LoanDetailSummary? {
        guard let l = e.state.loans.first(where: { $0.id == loanID }) else { return nil }
        let owner: Int? = l.companyID == 0 ? nil : l.companyID
        guard let rec = e.loanRecords(companyID: owner).first(where: { $0.id == loanID }) else { return nil }
        let cur: Currency = rec.companyID == 0 ? e.homeCurrency : (e.state.company(rec.companyID).map { e.currency(for: $0) } ?? e.homeCurrency)
        var line: GuaranteeLine?
        if rec.personallyGuaranteed, let t = e.guaranteeTerms(loanID: loanID) {
            line = GuaranteeLine(guaranteed: t.guaranteed, unavailable: t.unavailable?.tidyText, counter: t.counter, lastOffer: t.lastOffer)
        }
        return LoanDetailSummary(
            name: rec.name, number: rec.number, balance: rec.balance, principal: rec.principal,
            repaid: rec.principal > 0 ? max(0, min(1, 1 - rec.balance / rec.principal)) : 0,
            rateText: Currency.percent(rec.yearlyRate, decimals: 2) + " a year",
            periodText: "\(rec.termMonths) months (\(rec.monthsLeft) left)",
            instalment: rec.instalment, thisMonthSettled: rec.thisMonthSettled, nextInstalmentText: rec.nextInstalmentText,
            lender: rec.lender, borrowerName: rec.borrowerName, arrangementFee: rec.arrangementFee,
            personallyGuaranteed: rec.personallyGuaranteed, missedInstalments: rec.missedInstalments,
            currency: cur, accountBalance: e.state.cash, guarantee: line)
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
                    MBRingGauge(value: paidOff ? 1 : s.repaid, label: "Repaid", tone: s.missedInstalments > 0 ? .loss : .brass, size: .s96)
                        .mbGaugeSettle(paidOff ? 1 : s.repaid)
                    if paidOff {
                        MBSeal(text: "Paid", feel: nil, cue: nil)
                            .mbSealLand(sealed)
                            .scaleEffect(1 + hold * 0.02)
                    }
                }
                MBRollingFigure(value: paidOff ? 0 : s.balance, currency: s.currency, role: .heroFigure, kind: .cost)
                Text("left to pay of " + s.currency.tidyDisplay(s.principal)).mbText(.caption)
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
            if let g = s.guarantee { guaranteeCard(s, g) }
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
            term("Monthly payment", s.currency.tidyDisplay(s.instalment), subtitle: s.thisMonthSettled ? "This month's is paid" : nil)
            MBHairline()
            term("Next payment", s.nextInstalmentText)
            MBHairline()
            term("Lender", s.lender)
            MBHairline()
            term("Borrower", s.borrowerName)
            MBHairline()
            term("Paid out into", "Your account", subtitle: s.arrangementFee > 0.5 ? "Arrangement fee " + s.currency.tidyShort(s.arrangementFee) : nil)
            if s.personallyGuaranteed {
                MBHairline()
                term("Guarantee", "You are personally liable", color: MB.caution)
            }
            if s.missedInstalments > 0 {
                MBHairline()
                term("Missed instalments", "\(s.missedInstalments)", color: MB.loss)
            }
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
                                    Text("Left " + s.currency.tidyShort(r.balance)).mbText(.caption)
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

    private func guaranteeCard(_ s: LoanDetailSummary, _ g: GuaranteeLine) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Personal guarantee").mbText(.cardTitle)
            Text(MBTalkRouter.guaranteeExplanation).mbText(.body)
            if let why = g.unavailable {
                Text(why).mbText(.caption, color: MB.caution)
                    .accessibilityIdentifier("loan-guarantee-unavailable")
            } else {
                Button("Talk to the bank about it") {
                    close()
                    store.push(.bankerTalk(loanID))
                }
                .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                .accessibilityIdentifier("loan-guarantee-talk")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard(lift: .flat)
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
            Text("\(s.currency.tidyDisplay(s.instalment)) is taken today. It is not taken again at month end, and the loan keeps its schedule.").mbText(.caption)
            MBHoldButton(title: "Hold to pay " + s.currency.tidyShort(s.instalment), doneTitle: "Paid", tone: .gold, action: payInstalment)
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
                tile("Available", s.accountBalance, s, kind: .amount, feedback: false, tint: short ? MB.loss : nil, short: short)
            }
            MBHoldButton(title: pay > 0 ? "Hold to pay back " + s.currency.tidyShort(pay) : "Choose an amount", doneTitle: "Paid", tone: .gold, action: repayPart)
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
            store.show(full ? "\(s.name) is paid off." : "\(s.currency.tidyShort(pay)) paid back.", tone: "good")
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
                MBRow(title: "Balance") { MBMoney(amount: q.balance, currency: s.currency, role: .rowFigure, kind: .cost) }
                MBRow(title: "Interest since the last month end") { MBMoney(amount: q.accrued, currency: s.currency, role: .rowFigure, kind: .cost) }
                MBHairline()
                MBRow(title: "Total") { MBMoney(amount: q.total, currency: s.currency, role: .bigFigure, kind: .cost) }
            }
            Text("There is no early repayment fee, the interest still to come is saved and the loan ends today.").mbText(.caption)
            tile("Available", s.accountBalance, s, kind: .amount, feedback: false, tint: short ? MB.loss : nil, short: short)
            MBHoldButton(title: "Hold to pay off " + s.currency.tidyShort(q.total), doneTitle: "Paid off", tone: .gold, action: payOff)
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
            withAnimation(MBMotion.timed(.linear, 1.2).speed(MBMotion.speed), completionCriteria: .logicallyComplete) {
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
        let cur: Currency = l.companyID == 0 ? e.homeCurrency : (e.state.company(l.companyID).map { e.currency(for: $0) } ?? e.homeCurrency)
        let result: Banking.EarlyInstalment? = store.act({ (g: inout GameEngine) -> Banking.EarlyInstalment in g.payLoanInstalmentNow(loanID: loanID) })
        switch result {
        case .paid(let amount)?:
            store.show("\(cur.tidyShort(amount)) paid on \(l.name). It is not taken again at month end.", tone: "good")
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

extension MBTalkRouter {
    static let guaranteeExplanation: String = "You guaranteed this loan personally. The guarantee stays with you until the bank agrees to release it for a higher margin."

    static func guaranteeOptions(_ margin: Double) -> [MBChatOption] {
        [
            MBChatOption(id: "offer", title: "Offer \(Currency.percent(margin, decimals: 1)) a year", role: .positive, holds: true),
            MBChatOption(id: "later", title: "Not now", role: .postpone),
        ]
    }

    static func guaranteeTrack(_ margin: Double, counter: Double?, id: String) -> MBChatMessage {
        MBChatMessage(id: id, kind: .payTrack, payTrack: MBPayTrackModel(
            theirAsk: counter ?? margin, yourOffer: margin, range: 0.001...0.05,
            marks: counter.map { [MBPayTrackModel.Mark(label: "Their counter", value: $0)] } ?? [], asPercent: true))
    }

    static func guaranteeTalk(_ s: LoanDetailSummary) -> MBTalk {
        let party = MBTalkParty(name: s.lender, role: "Lender", icon: .bank)
        let raw: Double = s.guarantee?.counter ?? s.guarantee?.lastOffer ?? 0
        let margin: Double = raw >= 0.001 ? min(raw, 0.05) : 0.01
        let id = "guarantee.\(s.number)"
        return MBTalk(
            id: id, kind: .advisor, party: party, title: "Personal guarantee", status: .needsAnswer,
            messages: [
                MBChatMessage(id: id + ".0", kind: .theirs, sender: party, text: guaranteeExplanation),
                guaranteeTrack(margin, counter: s.guarantee?.counter, id: id + ".1"),
            ],
            options: guaranteeOptions(margin))
    }
}

struct BankerTalkHost: View {
    let loanID: Int

    @Environment(GameStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var talk: MBTalk?
    @State private var party: MBTalkParty?
    @State private var offer: Double = 0.01
    @State private var turn = 0

    var body: some View {
        Group {
            if let talk {
                MBChatScreen(talk: talk, onAnswer: { (o: MBChatOption) -> MBTalkStep? in answer(o) },
                             onPayChange: { (_: String, v: Double) -> Void in offer = v })
            } else {
                Color.clear
            }
        }
        .onAppear(perform: build)
    }

    private func build() {
        guard talk == nil, let s = LoanDetailSummary.make(store, loanID), s.guarantee?.unavailable == nil else { return }
        let t: MBTalk = MBTalkRouter.guaranteeTalk(s)
        party = t.party
        let raw: Double = s.guarantee?.counter ?? s.guarantee?.lastOffer ?? 0
        offer = raw >= 0.001 ? min(raw, 0.05) : 0.01
        talk = t
    }

    private func answer(_ option: MBChatOption) -> MBTalkStep? {
        guard let party else { return nil }
        if option.role == .postpone {
            dismiss()
            return nil
        }
        let id: Int = loanID
        let margin: Double = offer
        turn += 1
        let base = "guarantee.\(id).r\(turn)"
        func line(_ text: String) -> MBChatMessage { MBChatMessage(id: base, kind: .theirs, sender: party, text: text) }
        func card(_ title: String, _ m: Double, _ decision: MBChatOffer.Decision?) -> MBChatMessage {
            MBChatMessage(id: base + ".card", kind: .offer, offer: MBChatOffer(kindLine: title, amount: m * 100, unit: "% a year extra", decision: decision))
        }
        let result: LoanGuarantee.Answer? = store.act({ (g: inout GameEngine) -> LoanGuarantee.Answer in
            g.offerGuaranteeRelease(loanID: id, extraMargin: margin)
        })
        switch result {
        case .released(let m)?:
            let pct: String = Currency.percent(m, decimals: 2)
            return MBTalkStep(messages: [line("The bank agreed: the guarantee is released for \(pct) a year extra."), card("Guarantee released", m, .signed)],
                              options: [], status: .resolved)
        case .counter(let m, let isFinal)?:
            offer = m
            let pct: String = Currency.percent(m, decimals: 2)
            let text: String = "The bank would do it for \(pct) a year extra" + (isFinal ? " and will not go lower." : ".")
            var messages: [MBChatMessage] = [line(text), card("Bank counter", m, nil)]
            if !isFinal { messages.append(MBTalkRouter.guaranteeTrack(m, counter: m, id: base + ".track")) }
            return MBTalkStep(messages: messages, options: isFinal ? [] : MBTalkRouter.guaranteeOptions(m), status: isFinal ? .closed : .needsAnswer)
        case .refused?:
            return MBTalkStep(messages: [line("The bank refused that offer.")], options: MBTalkRouter.guaranteeOptions(margin), status: .needsAnswer)
        case .walkedAway?:
            return MBTalkStep(messages: [line("The bank ended the talk. It will not discuss this again for now.")], options: [], status: .closed)
        case .notPossible(let why)?:
            return MBTalkStep(messages: [line(why.tidyText)], options: [], status: .closed)
        case nil:
            return MBTalkStep(messages: [MBChatMessage(id: base, kind: .system, text: "That offer could not be made right now.")],
                              options: MBTalkRouter.guaranteeOptions(margin), status: .needsAnswer)
        }
    }
}
