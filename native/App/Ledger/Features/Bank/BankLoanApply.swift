import SwiftUI
import GameCore
import Countries
import Finance
import Businesses
import Simulation

struct LoanApplyState {
    var assessment: LoanAssessment
    var currency: Currency
    var creditWord: String = ""
}

extension MBTalkRouter {
    static var lenderParty: MBTalkParty { MBTalkParty(name: "The bank", role: "Lender", icon: .bank) }

    static func loanApplication(_ s: LoanApplyState) -> MBTalk {
        let lender: MBTalkParty = lenderParty
        let a: LoanAssessment = s.assessment
        let cur: Currency = s.currency
        let symbol: String = cur.country.currencySymbol
        var messages: [MBChatMessage] = []
        func their(_ text: String) {
            messages.append(MBChatMessage(id: "loan.a\(messages.count)", kind: .theirs, sender: lender, text: text))
        }
        guard a.approved else {
            their("The bank would not lend to you now.")
            their((a.refusal ?? "The bank would not lend to you at the moment."))
            return MBTalk(id: "loan.application", kind: .advisor, party: lender, title: "Loan application", status: .closed, messages: messages)
        }
        their("Here is what the bank can offer.")
        let months: String = a.termOptions.min().map { (lo: Int) -> String in
            let hi: Int = a.termOptions.max() ?? lo
            return lo == hi ? "\(lo) months" : "\(lo) to \(hi) months"
        } ?? "\(a.defaultTermMonths) months"
        let example: LoanExample? = a.examplesAtMaximum.first { (x: LoanExample) -> Bool in x.termMonths == a.defaultTermMonths }
        var details: [MBChatOffer.Detail] = [
            MBChatOffer.Detail(label: "Interest rate", value: Figures.percent(a.yearlyRate, decimals: 2) + " a year"),
            MBChatOffer.Detail(label: "Repayment period", value: months)
        ]
        if let example { details.append(MBChatOffer.Detail(label: "Each month, over \(example.termMonths) months", value: cur.amount(example.monthlyPayment))) }
        details.append(MBChatOffer.Detail(label: "Arrangement fee", value: Figures.percent(a.feeRate, decimals: 3)))
        details.append(MBChatOffer.Detail(label: "Your credit", value: s.creditWord))
        messages.append(MBChatMessage(id: "loan.a\(messages.count)", kind: .offer,
                                      offer: MBChatOffer(kindLine: "Maximum approved amount", amount: a.maximum / cur.rate, symbol: symbol, details: details)))
        return MBTalk(id: "loan.application", kind: .advisor, party: lender, title: "Loan application", status: .needsAnswer, messages: messages,
                      options: [MBChatOption(id: "choose", title: "Choose an amount", role: .positive)])
    }

    static func loanAgreementCard(_ q: LoanApplicationQuote, _ cur: Currency) -> MBChatOffer {
        MBChatOffer(kindLine: "Loan agreement", amount: q.amount / cur.rate, symbol: cur.country.currencySymbol, details: [
            MBChatOffer.Detail(label: "Term", value: "\(q.termMonths) months"),
            MBChatOffer.Detail(label: "Monthly payment", value: cur.amount(q.monthlyPayment)),
            MBChatOffer.Detail(label: "Arrangement fee", value: cur.amount(q.fee)),
            MBChatOffer.Detail(label: "You get", value: cur.amount(q.disbursal))
        ])
    }

    static let loanShares: [(id: String, label: String, share: Double)] = [
        ("pct.25", "25%", 0.25), ("pct.50", "50%", 0.5), ("pct.75", "75%", 0.75), ("pct.100", "Maximum", 1)
    ]

    static func loanAmountTerm(_ e: GameEngine, _ a: LoanAssessment, amount: Double) -> TalkTerm {
        let cur: Currency = e.homeCurrency
        var choices: [TalkChoice] = loanShares.map { (s: (id: String, label: String, share: Double)) -> TalkChoice in
            TalkChoice(id: s.id, label: s.label, value: cur.amount(e.loanShare(s.share, of: a)))
        }
        let matching: String? = loanShares.first { (s: (id: String, label: String, share: Double)) -> Bool in
            abs(e.loanShare(s.share, of: a) - amount) < 0.5
        }?.id
        if matching == nil { choices.append(TalkChoice(id: "custom", label: "What you need", value: cur.amount(amount))) }
        return TalkTerm(id: "amount", label: "Amount", choices: choices, selectedID: matching ?? "custom")
    }

    static func loanNameOption(_ name: String) -> MBChatOption {
        MBChatOption(id: "name", title: "Put the loan in my name, \(name)", consequence: "You sign at the end.", role: .positive)
    }

    static let loanTermsOption = MBChatOption(id: "terms", title: "Read the full agreement")
}

struct BankLoanApplyFlow: View {
    @Environment(GameStore.self) var store
    @Environment(\.dismiss) private var dismiss
    var prefill: Double? = nil
    @State private var talk: MBTalk?
    @State private var firstTerms: [TalkTerm] = []
    @State private var amount = 0.0
    @State private var term = 36
    @State private var payInto: LoanPayout = .current
    @State private var name = ""
    @State private var proof: LoanDocuments.IncomeProof = .none
    @State private var assessment: LoanAssessment?
    @State private var quote: LoanApplicationQuote?
    @State private var clauses: [LoanClause] = []
    @State private var showSchedule = false
    @State private var showTerms = false
    @State private var stage: PaperStage = .name
    @State private var seq = 0

    private let kind = "cons"

    private enum PaperStage { case name, proof, final }

    var body: some View {
        Group {
            if let talk {
                TalkScreen(talk: talk, terms: firstTerms, sendTitle: "Continue",
                           branch: TalkBranch(answer: { (o: MBChatOption) -> MBTalkStep? in answer(o) },
                                              select: { (_: TalkModel, term: String, choice: String) -> MBTalkStep? in choose(term, choice) },
                                              send: { (_: TalkModel) -> MBTalkStep? in proceed() }),
                           sheet: .bankSheet)
                    .mbSheet(isPresented: $showTerms, title: "Loan agreement", detent: .page) { agreementPages }
            } else {
                Color.clear
            }
        }
        .task { build() }
    }

    private var agreementPages: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            ForEach(clauses) { (c: LoanClause) in
                VStack(alignment: .leading, spacing: MB.Space.xs) {
                    Text(c.title).mbText(.bodyStrong, color: MB.ink)
                    Text(c.body).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(.horizontal, MB.Space.page)
    }

    private func build() {
        guard talk == nil, let e = store.engine else { return }
        let a: LoanAssessment = e.loanAssessment(kind: kind)
        assessment = a
        name = e.state.player.name
        var t: MBTalk = MBTalkRouter.loanApplication(LoanApplyState(assessment: a, currency: e.homeCurrency, creditWord: Banking.creditWord(e.state.credit)))
        if let want = prefill, a.approved {
            startChoosing(a, e)
            amount = min(a.maximum, max(a.minimum, e.wholeLoanAmount(want)))
            let block: MBTalkStep = chooseStep(a, e)
            t.messages += block.messages
            t.options = []
            firstTerms = block.terms ?? []
        }
        talk = t
    }

    private func startChoosing(_ a: LoanAssessment, _ e: GameEngine) {
        amount = e.loanShare(0.5, of: a)
        term = a.defaultTermMonths
        payInto = a.payoutAccounts.first?.id ?? .current
    }

    private func their(_ text: String) -> MBChatMessage {
        seq += 1
        return MBChatMessage(id: "loan.m\(seq)", kind: .theirs, sender: MBTalkRouter.lenderParty, text: text)
    }

    private func line(_ kind: MBChatMessage.Kind, text: String = "") -> MBChatMessage {
        seq += 1
        return MBChatMessage(id: "loan.m\(seq)", kind: kind, text: text)
    }

    private func figures(_ q: LoanApplicationQuote, _ cur: Currency) -> MBChatMessage {
        let code: String = cur.country.currencySymbol
        return MBChatMessage(id: "loan.figures", kind: .figures, figures: [
            MBChatFigure(label: "Each month", value: q.monthlyPayment / cur.rate, currency: code),
            MBChatFigure(label: "Interest in all", value: q.totalInterest / cur.rate, currency: code),
            MBChatFigure(label: "Paid out", value: q.disbursal / cur.rate, currency: code, tone: .gain)
        ])
    }

    private func loanTerms(_ e: GameEngine, _ a: LoanAssessment) -> [TalkTerm] {
        var months: [Int] = a.termOptions.sorted()
        if !months.contains(term) { months = (months + [term]).sorted() }
        var list: [TalkTerm] = [
            MBTalkRouter.loanAmountTerm(e, a, amount: amount),
            TalkTerm(id: "term", label: "Term", choices: months.map { (m: Int) -> TalkChoice in
                TalkChoice(id: "term.\(m)", label: "\(m) months")
            }, selectedID: "term.\(term)")
        ]
        if a.payoutAccounts.count > 1 {
            list.append(TalkTerm(id: "into", label: "Pay into", choices: a.payoutAccounts.map { (acc: LoanPayoutAccount) -> TalkChoice in
                TalkChoice(id: "into.\(acc.id.rawValue)", label: acc.name)
            }, selectedID: "into.\(payInto.rawValue)"))
        }
        return list
    }

    private func sendReason(_ a: LoanAssessment, _ q: LoanApplicationQuote) -> String? {
        let valid: Bool = amount >= a.minimum && amount <= a.maximum + 0.5 && q.refusal == nil
        return valid ? nil : (q.refusal ?? "Choose an amount within the limits.")
    }

    private func chooseStep(_ a: LoanAssessment, _ e: GameEngine) -> MBTalkStep {
        let q: LoanApplicationQuote = e.loanApplicationQuote(kind: kind, amount: amount, termMonths: term)
        quote = q
        let cur: Currency = e.homeCurrency
        return MBTalkStep(messages: [their("How much would you like to borrow, and over how many months?"), figures(q, cur)],
                          options: [], status: .needsAnswer, terms: loanTerms(e, a), sendTitle: "Continue", sendBlockedReason: sendReason(a, q))
    }

    private func choose(_ termID: String, _ choiceID: String) -> MBTalkStep? {
        guard let e = store.engine, let a = assessment else { return nil }
        let cur: Currency = e.homeCurrency
        if termID == "amount", let s = MBTalkRouter.loanShares.first(where: { (x: (id: String, label: String, share: Double)) -> Bool in x.id == choiceID }) {
            amount = e.loanShare(s.share, of: a)
        } else if termID == "term", let m = Int(choiceID.dropFirst(5)) {
            term = m
        } else if termID == "into", let p = LoanPayout(rawValue: String(choiceID.dropFirst(5))) {
            payInto = p
        }
        let q: LoanApplicationQuote = e.loanApplicationQuote(kind: kind, amount: amount, termMonths: term)
        quote = q
        return MBTalkStep(messages: [figures(q, cur)], options: [], status: .needsAnswer, terms: loanTerms(e, a),
                          sendTitle: "Continue", sendBlockedReason: sendReason(a, q))
    }

    private func proceed() -> MBTalkStep? {
        guard let e = store.engine, let a = assessment else { return nil }
        let cur: Currency = e.homeCurrency
        let q: LoanApplicationQuote = currentQuote(e)
        guard q.refusal == nil, amount >= a.minimum, amount <= a.maximum + 0.5 else {
            return MBTalkStep(messages: [their(q.refusal ?? "That amount is outside what the bank can lend.")], options: [], status: .needsAnswer,
                              terms: loanTerms(e, a), sendTitle: "Continue", sendBlockedReason: sendReason(a, q))
        }
        quote = q
        clauses = e.loanAgreement(kind: kind, amount: amount, termMonths: term)
        var step: MBTalkStep = agreementStep(q, a, cur)
        step.terms = []
        return step
    }

    private func currentQuote(_ e: GameEngine) -> LoanApplicationQuote {
        if let q = quote, q.amount == amount, q.termMonths == term { return q }
        return e.loanApplicationQuote(kind: kind, amount: amount, termMonths: term)
    }

    private func answer(_ o: MBChatOption) -> MBTalkStep? {
        guard let e = store.engine, let a = assessment else { return nil }
        let cur: Currency = e.homeCurrency
        switch o.id {
        case "choose":
            startChoosing(a, e)
            return chooseStep(a, e)
        case "schedule":
            showSchedule = true
            let q: LoanApplicationQuote = currentQuote(e)
            return MBTalkStep(messages: [scheduleCard(q, cur)], options: papersOptions(.final, q), status: .needsAnswer)
        case "terms":
            showTerms = true
            return MBTalkStep(messages: [], options: papersOptions(stage, currentQuote(e)), status: .needsAnswer)
        case "sign":
            return apply(a, cur)
        case "again":
            return MBTalkStep(messages: [their("Check your papers, then sign again.")], options: papersOptions(.final, currentQuote(e)), status: .needsAnswer)
        default:
            break
        }
        let q: LoanApplicationQuote = currentQuote(e)
        if o.id == "name" { return paperStep(after: .name, q) }
        if o.id.hasPrefix("proof."), let p = LoanDocuments.IncomeProof(rawValue: String(o.id.dropFirst(6))) {
            proof = p
            return paperStep(after: .proof, q)
        }
        return nil
    }

    private func agreementStep(_ q: LoanApplicationQuote, _ a: LoanAssessment, _ cur: Currency) -> MBTalkStep {
        seq += 1
        let messages: [MBChatMessage] = [
            their("Here is your loan. What name should the loan carry?"),
            MBChatMessage(id: "loan.m\(seq)", kind: .offer, offer: MBTalkRouter.loanAgreementCard(q, cur)),
            line(.system, text: "First payment due \(q.firstPaymentText)")
        ]
        return MBTalkStep(messages: messages, options: papersOptions(.name, q), status: .needsAnswer)
    }

    private func paperStep(after stage: PaperStage, _ q: LoanApplicationQuote) -> MBTalkStep {
        var next: PaperStage = .final
        switch stage {
        case .name: next = q.needsIncomeProof ? .proof : .final
        default: next = .final
        }
        let prompt: String
        switch next {
        case .proof: prompt = "What proof of income can you show?"
        default: prompt = "That is everything. Sign when you are ready."
        }
        return MBTalkStep(messages: [their(prompt)], options: papersOptions(next, q), status: .needsAnswer)
    }

    private func papersOptions(_ next: PaperStage, _ q: LoanApplicationQuote) -> [MBChatOption] {
        stage = next
        switch next {
        case .name:
            return [MBTalkRouter.loanNameOption(name), MBTalkRouter.loanTermsOption]
        case .proof:
            return [MBTalkRouter.loanTermsOption] + LoanDocuments.IncomeProof.allCases.filter { $0 != .none }.map { (p: LoanDocuments.IncomeProof) -> MBChatOption in
                MBChatOption(id: "proof.\(p.rawValue)", title: Self.label(p))
            }
        case .final:
            var options: [MBChatOption] = []
            if !showSchedule { options.append(MBChatOption(id: "schedule", title: "Show the repayment schedule")) }
            options.append(MBTalkRouter.loanTermsOption)
            options.append(MBChatOption(id: "sign", title: "Sign the loan", consequence: "Signing accepts the loan agreement.", role: .positive, holds: true))
            return options
        }
    }

    private func scheduleCard(_ q: LoanApplicationQuote, _ cur: Currency) -> MBChatMessage {
        var details: [MBChatOffer.Detail] = q.schedule.prefix(6).map { (r: LoanScheduleRow) -> MBChatOffer.Detail in
            MBChatOffer.Detail(label: r.dateText, value: cur.compact(r.payment))
        }
        let more: Int = q.schedule.count - 6
        if more > 0 { details.append(MBChatOffer.Detail(label: "and \(more) more", value: "")) }
        seq += 1
        return MBChatMessage(id: "loan.m\(seq)", kind: .offer, offer: MBChatOffer(
            kindLine: "Repayment schedule", amount: q.monthlyPayment / cur.rate, symbol: cur.country.currencySymbol, unit: "a month", details: details))
    }

    private func apply(_ a: LoanAssessment, _ cur: Currency) -> MBTalkStep {
        BankDisplay.shared.heldBalance = store.engine?.state.accountBalance
        let docs = LoanDocuments(fullName: name, incomeProof: proof)
        let result: LoanApplicationOutcome? = store.act({ (e: inout GameEngine) -> LoanApplicationOutcome in
            e.applyForLoan(kind: kind, amount: amount, termMonths: term, documents: docs, agreed: true, payInto: payInto)
        })
        let q: LoanApplicationQuote? = quote
        switch result {
        case .approved(let loanID, _, let disbursed)?:
            let lender: String = store.engine?.loanRecords().first(where: { $0.id == loanID })?.lender ?? "The bank"
            let rate: String = Figures.percent(q?.yearlyRate ?? a.yearlyRate, decimals: 2)
            let text: String = "\(lender) lent you \(cur.amount(amount)) over \(term) months at \(rate) a year."
            let moment = MBEvent(id: "loan.approved.\(loanID)", level: .moment, family: .dealSigned, title: "Loan approved", text: text,
                                 amount: disbursed, currencyCode: cur.country.currencyCode, companyID: nil, face: nil, crest: nil,
                                 layout: .contract, seal: "Approved", painting: "moment.loan", feel: .momentRise, sound: .momentRise,
                                 link: nil, choices: [], messageID: nil)
            dismiss()
            store.events.post(moment)
            return MBTalkStep(messages: [line(.system, text: "Loan approved")], options: [], status: .resolved)
        case .refused(let why)?:
            BankDisplay.shared.heldBalance = nil
            return MBTalkStep(messages: [their(why), line(.system, text: "Turned down")],
                              options: [MBChatOption(id: "again", title: "Check my papers", role: .neutral)], status: .needsAnswer)
        case nil:
            BankDisplay.shared.heldBalance = nil
            store.show("The bank could not be reached.", tone: "bad")
            return MBTalkStep(messages: [their("The bank could not take your signature just now. Sign again in a moment."), line(.system, text: "Not signed")],
                              options: papersOptions(.final, q ?? currentQuoteFallback()), status: .needsAnswer)
        }
    }

    private func currentQuoteFallback() -> LoanApplicationQuote {
        quote ?? LoanApplicationQuote(kind: kind, amount: amount, termMonths: term, minimum: 0, maximum: 0, minTermMonths: term, maxTermMonths: term,
                                      creditBand: "", yearlyRate: 0, feeRate: 0, fee: 0, disbursal: 0, monthlyPayment: 0, totalRepaid: 0,
                                      totalInterest: 0, firstPaymentText: "", paymentDayText: "", schedule: [], refusal: nil,
                                      needsIncomeProof: false)
    }

    private static func label(_ p: LoanDocuments.IncomeProof) -> String {
        switch p {
        case .none: return "None"
        case .payslips: return "Payslips"
        case .taxReturn: return "Last tax return"
        case .bankStatements: return "Bank statements"
        }
    }

}
