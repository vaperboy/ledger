import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

struct LoanApplyState {
    var assessment: LoanAssessment
    var currency: Currency
    var officer: Persona?
}

extension MBTalkRouter {
    static func lenderParty(_ officer: Persona?) -> MBTalkParty {
        guard let p = officer else { return MBTalkParty(name: "The bank", role: "Lender", icon: .bank) }
        return MBTalkParty(name: p.name, role: "Loan officer at your bank", face: p.face)
    }

    static func loanApplication(_ s: LoanApplyState) -> MBTalk {
        let lender: MBTalkParty = lenderParty(s.officer)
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
        let example: String = a.examplesAtMaximum.first.map { cur.display($0.monthlyPayment) } ?? ""
        var details: [MBChatOffer.Detail] = [
            MBChatOffer.Detail(label: "Interest rate", value: NumberStyle.home.percent(a.yearlyRate, decimals: 2) + " a year"),
            MBChatOffer.Detail(label: "Repayment period", value: months)
        ]
        if !example.isEmpty { details.append(MBChatOffer.Detail(label: "Monthly at the maximum", value: example)) }
        details.append(MBChatOffer.Detail(label: "Arrangement fee", value: NumberStyle.home.percent(a.feeRate, decimals: 2)))
        details.append(MBChatOffer.Detail(label: "Your credit band", value: a.creditBand))
        messages.append(MBChatMessage(id: "loan.a\(messages.count)", kind: .offer,
                                      offer: MBChatOffer(kindLine: "Maximum approved amount", amount: a.maximum / cur.rate, symbol: symbol, details: details)))
        if a.personalGuarantee {
            messages.append(MBChatMessage(id: "loan.a\(messages.count)", kind: .system, text: "You would be personally liable"))
        }
        for c in a.conditions { their(c) }
        return MBTalk(id: "loan.application", kind: .advisor, party: lender, title: "Loan application", status: .needsAnswer, messages: messages,
                      options: [MBChatOption(id: "choose", title: "Choose an amount", role: .positive)])
    }

    static func loanAgreementCard(_ q: LoanApplicationQuote, _ cur: Currency) -> MBChatOffer {
        MBChatOffer(kindLine: "Loan agreement", amount: q.amount / cur.rate, symbol: cur.country.currencySymbol, details: [
            MBChatOffer.Detail(label: "Term", value: "\(q.termMonths) months"),
            MBChatOffer.Detail(label: "Arrangement fee", value: cur.display(q.fee)),
            MBChatOffer.Detail(label: "Monthly instalment", value: cur.display(q.monthlyPayment))
        ])
    }

    static func loanAmountTrack(_ a: LoanAssessment, amount: Double, _ cur: Currency) -> MBPayTrackModel {
        let r: Double = cur.rate
        return MBPayTrackModel(theirAsk: a.maximum / r, yourOffer: amount / r, range: (a.minimum / r)...(a.maximum / r),
                               marks: [MBPayTrackModel.Mark(label: "Maximum", value: a.maximum / r)], currency: cur.country.currencySymbol)
    }
}

struct BankLoanApplyFlow: View {
    @Environment(GameStore.self) var store
    @Environment(\.dismiss) private var dismiss
    var prefill: Double? = nil
    @State private var talk: MBTalk?
    @State private var seen = 0
    @State private var step = 1
    @State private var amount = 0.0
    @State private var term = 36
    @State private var payInto: LoanPayout = .current
    @State private var name = ""
    @State private var proof: LoanDocuments.IncomeProof = .none
    @State private var papers: LoanDocuments.CompanyPapers = .none
    @State private var refusal: String?
    @State private var assessment: LoanAssessment?
    @State private var quote: LoanApplicationQuote?
    @State private var clauses: [LoanClause] = []
    @State private var showSchedule = false
    @State private var seq = 0

    private let kind = "cons"

    private struct QuoteKey: Equatable {
        var amount: Double
        var term: Int
    }

    private enum PaperStage { case name, proof, company, final }

    var body: some View {
        Group {
            if let talk {
                MBChatScreen(talk: talk, seen: seen, onAnswer: { (o: MBChatOption) -> MBTalkStep? in answer(o) },
                             onPayChange: { (id: String, v: Double) -> Void in payChanged(id, v) })
            } else {
                Color.clear
            }
        }
        .task { build() }
        .task(id: QuoteKey(amount: amount, term: term)) {
            try? await Task.sleep(nanoseconds: 50_000_000)
            guard !Task.isCancelled, step >= 2, let e = store.engine else { return }
            quote = e.loanApplicationQuote(kind: kind, amount: amount, termMonths: term, companyID: nil)
        }
    }

    private func build() {
        guard talk == nil, let e = store.engine else { return }
        let a: LoanAssessment = e.loanAssessment(kind: kind, companyID: nil)
        assessment = a
        name = e.state.player.name
        var t: MBTalk = MBTalkRouter.loanApplication(LoanApplyState(assessment: a, currency: e.homeCurrency, officer: e.loanOfficer()))
        if let want = prefill, a.approved {
            startChoosing(a)
            amount = min(a.maximum, max(a.minimum, want))
            seen = t.messages.count
            let block: MBTalkStep = chooseStep(a, e)
            t.messages += block.messages
            t.options = block.options
        }
        talk = t
    }

    private func startChoosing(_ a: LoanAssessment) {
        let unit: Double = max(1, (a.maximum / 100).rounded())
        let suggested: Double = (a.maximum * 0.6 / unit).rounded() * unit
        amount = min(a.maximum, max(a.minimum, suggested))
        term = a.defaultTermMonths
        payInto = a.payoutAccounts.first?.id ?? .current
        step = 2
    }

    private func payChanged(_ id: String, _ v: Double) {
        guard let a = assessment else { return }
        if id.hasPrefix("loan.amount"), let e = store.engine {
            let unit: Double = max(1, (a.maximum / 100).rounded())
            amount = min(a.maximum, max(a.minimum, (v * e.homeCurrency.rate / unit).rounded() * unit))
        } else if id.hasPrefix("loan.term") {
            term = Int(v.rounded())
        }
    }

    private func their(_ text: String) -> MBChatMessage {
        seq += 1
        return MBChatMessage(id: "loan.m\(seq)", kind: .theirs, sender: MBTalkRouter.lenderParty(store.engine?.loanOfficer()), text: text)
    }

    private func line(_ kind: MBChatMessage.Kind, text: String = "") -> MBChatMessage {
        seq += 1
        return MBChatMessage(id: "loan.m\(seq)", kind: kind, text: text)
    }

    private func amountTrack(_ a: LoanAssessment, _ cur: Currency) -> MBChatMessage {
        seq += 1
        return MBChatMessage(id: "loan.amount\(seq)", kind: .payTrack, payTrack: MBTalkRouter.loanAmountTrack(a, amount: amount, cur))
    }

    private func termTrack(_ a: LoanAssessment) -> MBChatMessage {
        let lo: Int = a.termOptions.min() ?? a.defaultTermMonths
        let hi: Int = max(lo + 1, a.termOptions.max() ?? a.defaultTermMonths)
        seq += 1
        return MBChatMessage(id: "loan.term\(seq)", kind: .payTrack, payTrack: MBPayTrackModel(
            theirAsk: Double(hi), yourOffer: Double(term), range: Double(lo)...Double(hi),
            marks: [MBPayTrackModel.Mark(label: "Usual", value: Double(a.defaultTermMonths))]))
    }

    private func figures(_ q: LoanApplicationQuote, _ cur: Currency) -> MBChatMessage {
        let code: String = cur.country.currencyCode
        seq += 1
        return MBChatMessage(id: "loan.m\(seq)", kind: .figures, figures: [
            MBChatFigure(label: "Each month", value: q.monthlyPayment / cur.rate, currency: code),
            MBChatFigure(label: "Interest in all", value: q.totalInterest / cur.rate, currency: code),
            MBChatFigure(label: "Paid out", value: q.disbursal / cur.rate, currency: code, tone: .gain)
        ])
    }

    private func chooseOptions(_ a: LoanAssessment, _ q: LoanApplicationQuote) -> [MBChatOption] {
        var options: [MBChatOption] = [
            MBChatOption(id: "pct.25", title: "25%"),
            MBChatOption(id: "pct.50", title: "50%"),
            MBChatOption(id: "pct.75", title: "75%"),
            MBChatOption(id: "pct.100", title: "Maximum")
        ]
        if a.payoutAccounts.count > 1 {
            for acc in a.payoutAccounts { options.append(MBChatOption(id: "into.\(acc.id.rawValue)", title: "Pay it into \(acc.name)")) }
        }
        let valid: Bool = amount >= a.minimum && amount <= a.maximum + 0.5 && q.refusal == nil
        options.append(MBChatOption(id: "continue", title: "Continue", role: .positive, blockedReason: valid ? nil : (q.refusal ?? "Choose an amount within the limits.")))
        return options
    }

    private func chooseStep(_ a: LoanAssessment, _ e: GameEngine) -> MBTalkStep {
        let q: LoanApplicationQuote = e.loanApplicationQuote(kind: kind, amount: amount, termMonths: term, companyID: nil)
        let cur: Currency = e.homeCurrency
        return MBTalkStep(messages: [
            their("How much would you like to borrow?"), amountTrack(a, cur),
            their("Over how many months?"), termTrack(a), figures(q, cur)
        ], options: chooseOptions(a, q), status: .needsAnswer)
    }

    private func currentQuote(_ e: GameEngine) -> LoanApplicationQuote {
        if let q = quote, q.amount == amount, q.termMonths == term { return q }
        return e.loanApplicationQuote(kind: kind, amount: amount, termMonths: term, companyID: nil)
    }

    private func answer(_ o: MBChatOption) -> MBTalkStep? {
        guard let e = store.engine, let a = assessment else { return nil }
        let cur: Currency = e.homeCurrency
        switch o.id {
        case "choose":
            startChoosing(a)
            return chooseStep(a, e)
        case "pct.25", "pct.50", "pct.75", "pct.100":
            let f: Double = (Double(o.id.dropFirst(4)) ?? 100) / 100
            let unit: Double = max(1, (a.maximum / 100).rounded())
            amount = min(a.maximum, max(a.minimum, (a.maximum * f / unit).rounded() * unit))
            let q: LoanApplicationQuote = currentQuote(e)
            return MBTalkStep(messages: [their("\(cur.display(amount)) it is."), amountTrack(a, cur)],
                              options: chooseOptions(a, q), status: .needsAnswer)
        case "continue":
            let q: LoanApplicationQuote = currentQuote(e)
            guard q.refusal == nil, amount >= a.minimum, amount <= a.maximum + 0.5 else {
                return MBTalkStep(messages: [their((q.refusal ?? "That amount is outside what the bank can lend."))], options: chooseOptions(a, q), status: .needsAnswer)
            }
            quote = q
            clauses = e.loanAgreement(kind: kind, amount: amount, termMonths: term, companyID: nil)
            step = 3
            return agreementStep(q, a, cur)
        case "schedule":
            showSchedule = true
            let q: LoanApplicationQuote = currentQuote(e)
            return MBTalkStep(messages: [scheduleCard(q, cur)], options: papersOptions(.final, q), status: .needsAnswer)
        case "sign":
            return apply(a, cur)
        case "again":
            return MBTalkStep(messages: [their("Check your papers, then sign again.")], options: papersOptions(.final, currentQuote(e)), status: .needsAnswer)
        default:
            break
        }
        if o.id.hasPrefix("into."), let p = LoanPayout(rawValue: String(o.id.dropFirst(5))) {
            payInto = p
            let into: String = a.payoutAccounts.first(where: { $0.id == p })?.name ?? "the account"
            return MBTalkStep(messages: [their("Paid into \(into).")], options: chooseOptions(a, currentQuote(e)), status: .needsAnswer)
        }
        let q: LoanApplicationQuote = currentQuote(e)
        if o.id == "name" { return paperStep(after: .name, q) }
        if o.id.hasPrefix("proof."), let p = LoanDocuments.IncomeProof(rawValue: String(o.id.dropFirst(6))) {
            proof = p
            return paperStep(after: .proof, q)
        }
        if o.id.hasPrefix("papers."), let p = LoanDocuments.CompanyPapers(rawValue: String(o.id.dropFirst(7))) {
            papers = p
            return paperStep(after: .company, q)
        }
        return nil
    }

    private func agreementStep(_ q: LoanApplicationQuote, _ a: LoanAssessment, _ cur: Currency) -> MBTalkStep {
        seq += 1
        var messages: [MBChatMessage] = [
            their("Here is the agreement."),
            MBChatMessage(id: "loan.m\(seq)", kind: .offer, offer: MBTalkRouter.loanAgreementCard(q, cur)),
            line(.system, text: "First payment due \(q.firstPaymentText)")
        ]
        for c in clauses { messages.append(their("\(c.title)\n\(c.body)")) }
        messages.append(their("I need a few papers from you. What name should the loan carry?"))
        return MBTalkStep(messages: messages, options: papersOptions(.name, q), status: .needsAnswer)
    }

    private func paperStep(after stage: PaperStage, _ q: LoanApplicationQuote) -> MBTalkStep {
        var next: PaperStage = .final
        switch stage {
        case .name: next = q.needsIncomeProof ? .proof : (q.needsCompanyPapers ? .company : .final)
        case .proof: next = q.needsCompanyPapers ? .company : .final
        default: next = .final
        }
        let prompt: String
        switch next {
        case .proof: prompt = "What proof of income can you show?"
        case .company: prompt = "Which company papers can you show?"
        default: prompt = "That is everything. Sign when you are ready."
        }
        return MBTalkStep(messages: [their(prompt)], options: papersOptions(next, q), status: .needsAnswer)
    }

    private func papersOptions(_ stage: PaperStage, _ q: LoanApplicationQuote) -> [MBChatOption] {
        switch stage {
        case .name:
            return [MBChatOption(id: "name", title: "Use \(name)", role: .positive)]
        case .proof:
            return LoanDocuments.IncomeProof.allCases.map { (p: LoanDocuments.IncomeProof) -> MBChatOption in
                MBChatOption(id: "proof.\(p.rawValue)", title: Self.label(p))
            }
        case .company:
            return LoanDocuments.CompanyPapers.allCases.map { (p: LoanDocuments.CompanyPapers) -> MBChatOption in
                MBChatOption(id: "papers.\(p.rawValue)", title: Self.label(p))
            }
        case .final:
            var options: [MBChatOption] = []
            if !showSchedule { options.append(MBChatOption(id: "schedule", title: "Show the repayment schedule")) }
            options.append(MBChatOption(id: "sign", title: "Sign the loan", consequence: "Holding to sign accepts the loan agreement.", role: .positive, holds: true))
            return options
        }
    }

    private func scheduleCard(_ q: LoanApplicationQuote, _ cur: Currency) -> MBChatMessage {
        var details: [MBChatOffer.Detail] = q.schedule.prefix(6).map { (r: LoanScheduleRow) -> MBChatOffer.Detail in
            MBChatOffer.Detail(label: r.dateText, value: cur.short(r.payment))
        }
        let more: Int = q.schedule.count - 6
        if more > 0 { details.append(MBChatOffer.Detail(label: "and \(more) more", value: "")) }
        seq += 1
        return MBChatMessage(id: "loan.m\(seq)", kind: .offer, offer: MBChatOffer(
            kindLine: "Repayment schedule", amount: q.monthlyPayment / cur.rate, symbol: cur.country.currencySymbol, unit: "a month", details: details))
    }

    private func apply(_ a: LoanAssessment, _ cur: Currency) -> MBTalkStep {
        BankDisplay.shared.heldBalance = store.engine?.state.accountBalance
        let docs = LoanDocuments(fullName: name, incomeProof: proof, companyPapers: papers)
        let result: LoanApplicationOutcome? = store.act({ (e: inout GameEngine) -> LoanApplicationOutcome in
            e.applyForLoan(kind: kind, amount: amount, termMonths: term, companyID: nil, documents: docs, agreed: true, payInto: payInto)
        })
        let q: LoanApplicationQuote? = quote
        switch result {
        case .approved(let loanID, _, let disbursed)?:
            let lender: String = store.engine?.loanRecords(companyID: nil).first(where: { $0.id == loanID })?.lender ?? "The bank"
            let rate: String = NumberStyle.home.percent(q?.yearlyRate ?? a.yearlyRate, decimals: 2)
            let text: String = "\(lender) lent you \(cur.display(amount)) over \(term) months at \(rate) a year."
            let moment = MBEvent(id: "loan.approved.\(loanID)", level: .moment, family: .dealSigned, title: "Loan approved", text: text,
                                 amount: disbursed, currencyCode: cur.country.currencyCode, companyID: nil, face: nil, crest: nil,
                                 layout: .contract, seal: "Approved", painting: "moment.loan", feel: .momentRise, sound: .momentRise,
                                 link: nil, choices: [], messageID: nil)
            dismiss()
            store.events.post(moment)
            return MBTalkStep(messages: [line(.system, text: "Loan approved")], options: [], status: .resolved)
        case .refused(let why)?:
            BankDisplay.shared.heldBalance = nil
            refusal = why
            return MBTalkStep(messages: [their(why), line(.system, text: "Turned down")],
                              options: [MBChatOption(id: "again", title: "Check my papers", role: .neutral)], status: .needsAnswer)
        case nil:
            BankDisplay.shared.heldBalance = nil
            store.show("The bank could not be reached.", tone: "bad")
            return MBTalkStep(messages: [], options: papersOptions(.final, q ?? currentQuoteFallback()), status: .needsAnswer)
        }
    }

    private func currentQuoteFallback() -> LoanApplicationQuote {
        quote ?? LoanApplicationQuote(kind: kind, amount: amount, termMonths: term, minimum: 0, maximum: 0, minTermMonths: term, maxTermMonths: term,
                                      creditBand: "", yearlyRate: 0, feeRate: 0, fee: 0, disbursal: 0, monthlyPayment: 0, totalRepaid: 0,
                                      totalInterest: 0, firstPaymentText: "", paymentDayText: "", schedule: [], refusal: nil,
                                      needsIncomeProof: false, needsCompanyPapers: false)
    }

    private static func label(_ p: LoanDocuments.IncomeProof) -> String {
        switch p {
        case .none: return "None"
        case .payslips: return "Payslips"
        case .taxReturn: return "Last tax return"
        case .bankStatements: return "Bank statements"
        }
    }

    private static func label(_ p: LoanDocuments.CompanyPapers) -> String {
        switch p {
        case .none: return "None"
        case .registration: return "Registration certificate"
        case .accounts: return "Annual report"
        }
    }
}
