import SwiftUI
import GameCore
import Countries
import Finance
import Simulation

extension MBEmptyDrawing {
    static let emptyStatements = MBEmptyDrawing.glyph(.ledgerMark)
    static let emptyLoans = MBEmptyDrawing.glyph(.bank)
    static let emptyActivity = MBEmptyDrawing.glyph(.list)
    static let emptyDesk = MBEmptyDrawing.glyph(.question)
    static let emptyNews = MBEmptyDrawing.glyph(.newspaper)
    static let emptyReviews = MBEmptyDrawing.glyph(.star)
}

struct LoanCardSummary: Equatable, Sendable, Identifiable {
    let id: Int
    let name: String
    let balance: Double
    let repaid: Double
    let line: String
    let interestLine: String
    let missed: Int
    let currency: Currency
}

struct BankLoansSummary: ScreenSummary {
    let currency: Currency
    let owed: Double
    let monthly: Double
    let missed: Int
    let creditWord: String
    let bankRateText: String
    let loans: [LoanCardSummary]

    static func make(_ e: GameEngine) -> BankLoansSummary {
        let s = e.state
        let open: [Loan] = s.loans.filter { $0.balance > 0 }
        let cards: [LoanCardSummary] = open.map { (l: Loan) -> LoanCardSummary in
            let cur: Currency = l.companyID == 0 ? e.homeCurrency : (s.company(l.companyID).map { e.currency(for: $0) } ?? e.homeCurrency)
            let p: LoanPayoff? = e.loanPayoff(loanID: l.id)
            let rate: String = Currency.percent(p?.yearlyRate ?? Banking.rate(of: l, state: s), decimals: 2)
            let months: String = p?.monthsLeft.map { " · \($0) months to go" } ?? ""
            let interest: String = (p?.interestLeft ?? 0) > 0 ? "About \(cur.tidyShort(p?.interestLeft ?? 0)) interest still to come" : ""
            let repaid: Double = l.originalAmount > 0 ? max(0, min(1, 1 - l.balance / l.originalAmount)) : 0
            return LoanCardSummary(id: l.id, name: l.name, balance: l.balance, repaid: repaid,
                                   line: "\(rate) · \(cur.tidyShort(l.monthlyPayment)) a month" + months,
                                   interestLine: interest, missed: l.int("miss"), currency: cur)
        }
        return BankLoansSummary(currency: e.homeCurrency,
                                owed: open.reduce(0) { $0 + $1.balance },
                                monthly: open.reduce(0) { $0 + $1.monthlyPayment },
                                missed: open.reduce(0) { $0 + $1.int("miss") },
                                creditWord: Banking.creditWord(s.credit),
                                bankRateText: "Bank rate " + Currency.percent(s.economy.policyRate, decimals: 2),
                                loans: cards)
    }
}

struct LoanSheetItem: Identifiable {
    let id: Int
}

struct BankLoansTab: View {
    @Environment(GameStore.self) var store

    @State private var openLoan: LoanSheetItem?

    var body: some View {
        Group {
            if let s = store.summary("bank.loans", { (e: GameEngine) -> BankLoansSummary in BankLoansSummary.make(e) }) {
                VStack(spacing: MB.Space.gutter) {
                    Button("Apply for a loan") { MBHaptics.play(.tick); store.push(.loanTalk(nil)) }
                        .buttonStyle(MBPrimaryButtonStyle(size: .large))
                        .accessibilityIdentifier("bank-apply-loan")
                    owedCard(s)
                    if s.loans.isEmpty {
                        MBEmptyState(drawing: .emptyLoans, title: "You owe nothing. Loans you take show here with what is left to pay.", action: nil)
                            .frame(maxWidth: .infinity)
                            .mbCard()
                            .accessibilityIdentifier("empty-loans")
                    }
                    ForEach(s.loans) { (c: LoanCardSummary) in
                        loanCard(c, flat: s.loans.count > 8)
                    }
                }
            }
        }
        .mbSheet(item: $openLoan, title: { _ in "Loan" }, detent: .full) { (item: LoanSheetItem) in LoanDetailSheet(loanID: item.id) }
        .onAppear { openWithAmount() }
        .onChange(of: store.pendingLoanApply) { _, _ in openWithAmount() }
    }

    private func openWithAmount() {
        guard let amount = store.pendingLoanApply else { return }
        store.pendingLoanApply = nil
        store.push(.loanTalk(amount))
    }

    private func owedCard(_ s: BankLoansSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("You owe").mbText(.cardTitle)
                    if s.owed > 0 {
                        MBRollingFigure(value: s.owed, currency: s.currency, role: .bigFigure, kind: .cost)
                        Text("\(s.currency.tidyShort(s.monthly)) a month").mbText(.caption)
                    } else {
                        Text("Nothing").mbText(.bigFigure, color: MB.ink)
                    }
                }
                Spacer(minLength: MB.Space.s)
                VStack(alignment: .trailing, spacing: 4) {
                    if s.missed > 0 { MBStatusPill(text: "\(s.missed) missed", state: .bad) }
                    Text(s.creditWord).mbText(.name)
                    Text(s.bankRateText).mbText(.caption)
                }
            }
            if s.missed > 0 {
                Text("Pay it before the next week: a missed payment adds a penalty and hurts your credit.")
                    .mbText(.caption, color: MB.loss)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }

    private func loanCard(_ c: LoanCardSummary, flat: Bool) -> some View {
        Button { openLoan = LoanSheetItem(id: c.id) } label: {
            ZStack(alignment: .topTrailing) {
                HStack(spacing: MB.Space.l) {
                    MBRingGauge(value: c.repaid, label: "Repaid", tone: c.missed > 0 ? .loss : .brass, size: .s64)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(c.name).mbText(.name).lineLimit(1)
                        Text(c.line).mbText(.caption).lineLimit(2)
                        if !c.interestLine.isEmpty { Text(c.interestLine).mbText(.caption).lineLimit(2) }
                    }
                    Spacer(minLength: MB.Space.s)
                    VStack(alignment: .trailing, spacing: 2) {
                        MBRollingFigure(value: c.balance, currency: c.currency, role: .cardFigure, kind: .cost)
                        Text("left to pay").mbText(.micro)
                    }
                    MBIconView(.chevron, size: 14, color: MB.inkFaint)
                }
                if c.missed > 0 { MBStatusPill(text: "\(c.missed) missed", state: .bad) }
            }
            .frame(maxWidth: .infinity)
            .mbCard(lift: flat ? .flat : .card)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken(c))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("bank-loan-\(c.id)")
    }

    private func spoken(_ c: LoanCardSummary) -> String {
        let percent: Int = Int((c.repaid * 100).rounded())
        let missed: String = c.missed > 0 ? ", \(c.missed) missed instalment\(c.missed == 1 ? "" : "s")" : ""
        return "\(c.name), \(percent) percent repaid, \(c.currency.tidyShort(c.balance)) left to pay" + missed
    }
}
