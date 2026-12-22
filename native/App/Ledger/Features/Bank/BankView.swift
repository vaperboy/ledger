import SwiftUI
import GameCore
import Countries
import Finance
import Simulation

struct LoanCardSummary: Equatable, Sendable, Identifiable {
    let id: Int
    let name: String
    let balance: Double
    let repaid: Double
    let line: String
    let securityText: String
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
    let offers: LoanOffers
    let debt: HomeDebtSummary?
    let hasContracts: Bool

    static func make(_ e: GameEngine) -> BankLoansSummary {
        let s = e.state
        let open: [Loan] = s.loans.filter { $0.balance > 0 }
        let cards: [LoanCardSummary] = open.map { (l: Loan) -> LoanCardSummary in
            let cur: Currency = e.homeCurrency
            let p: LoanPayoff? = e.loanPayoff(loanID: l.id)
            let rate: String = Figures.percent(p?.yearlyRate ?? Banking.rate(of: l, state: s), decimals: 2)
            let months: String = p?.monthsLeft.map { " · \($0) months to go" } ?? ""
            let interest: String = (p?.interestLeft ?? 0) > 0 ? "About \(cur.compact(p?.interestLeft ?? 0)) interest still to come" : ""
            let repaid: Double = l.originalAmount > 0 ? max(0, min(1, 1 - l.balance / l.originalAmount)) : 0
            return LoanCardSummary(id: l.id, name: l.name, balance: l.balance, repaid: repaid,
                                   line: "\(rate) · \(cur.compact(l.monthlyPayment)) a month" + months,
                                   securityText: l.security != nil || l.kind == "lomb" ? "Secured" : "Unsecured",
                                   interestLine: interest, missed: l.int("miss"), currency: cur)
        }
        return BankLoansSummary(currency: e.homeCurrency,
                                owed: open.reduce(0) { $0 + $1.balance },
                                monthly: open.reduce(0) { $0 + $1.monthlyPayment },
                                missed: open.reduce(0) { $0 + $1.int("miss") },
                                creditWord: Banking.creditWord(s.credit),
                                bankRateText: "Bank rate " + Figures.percent(s.economy.policyRate, decimals: 2),
                                loans: cards, offers: e.loanOffers, debt: HomeDebtSummary.make(e),
                                hasContracts: !ContractListSummary.running(e).rows.isEmpty)
    }
}

struct LoanSheetItem: Identifiable {
    let id: Int
}

struct LoanApplyRequest: Hashable {
    var prefill: Double?
}

struct BankLoansTab: View {
    @Environment(GameStore.self) var store

    @State private var openLoan: LoanSheetItem?
    @Binding var applying: LoanApplyRequest?

    var body: some View {
        Group {
            if let s = store.summary("bank.loans", { (e: GameEngine) -> BankLoansSummary in BankLoansSummary.make(e) }) {
                VStack(spacing: MB.Space.gutter) {
                    if let debt = s.debt { BankDebtNotice(summary: debt) }
                    Button("Apply for a loan") { MBHaptics.play(.tick); applying = LoanApplyRequest(prefill: nil) }
                        .buttonStyle(MBPrimaryButtonStyle(size: .large))
                        .accessibilityIdentifier("bank-apply-loan")
                    owedCard(s)
                    ContractRowsCard(source: .running)
                    offersCard(s)
                    if s.loans.isEmpty && !s.hasContracts {
                        MBEmptyState(drawing: .emptyLoans, title: "You owe nothing. Every loan you take shows here with what is left to pay.")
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

    private func open(_ loanID: Int) {
        if store.engine?.contractStatus(loanID) != nil {
            store.push(.contract(loanID))
        } else {
            openLoan = LoanSheetItem(id: loanID)
        }
    }

    private func openWithAmount() {
        guard let amount = store.pendingLoanApply else { return }
        store.pendingLoanApply = nil
        applying = LoanApplyRequest(prefill: amount)
    }

    private func owedCard(_ s: BankLoansSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: MB.Space.xs) {
                    Text("You owe").mbText(.cardTitle)
                    if s.owed > 0 {
                        MBRollingFigure(value: s.owed, currency: s.currency, role: .bigFigure, kind: .cost)
                        Text("\(s.currency.compact(s.monthly)) a month").mbText(.caption)
                    } else {
                        Text("Nothing").mbText(.bigFigure, color: MB.ink)
                    }
                }
                Spacer(minLength: MB.Space.s)
                VStack(alignment: .trailing, spacing: MB.Space.xs) {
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

    private func offersCard(_ s: BankLoansSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("What the bank offers").mbText(.cardTitle)
            if let reason = s.offers.pausedReason {
                Text(reason).mbText(.caption, color: MB.loss).fixedSize(horizontal: false, vertical: true)
            } else {
                MBRowStack {
                    MBRow(title: "Unsecured loan", subtitle: "Against your income",
                          trailing: { Text("up to " + s.currency.compact(s.offers.unsecuredLimit)).mbText(.rowFigure, color: MB.ink) })
                        .accessibilityIdentifier("bank-offer-unsecured")
                    MBRow(title: "Secured loan", subtitle: "Against a building, machine or vehicle you own",
                          trailing: { Text("up to " + s.currency.compact(s.offers.securedLimit)).mbText(.rowFigure, color: MB.ink) })
                        .accessibilityIdentifier("bank-offer-secured")
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("bank-offers")
    }

    private func loanCard(_ c: LoanCardSummary, flat: Bool) -> some View {
        Button { open(c.id) } label: {
            ZStack(alignment: .topTrailing) {
                HStack(spacing: MB.Space.l) {
                    MBRingGauge(value: c.repaid, label: "Repaid", tone: c.missed > 0 ? .loss : .brass, size: .s64)
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text(c.name).mbText(.name)
                        Text(c.securityText).mbText(.micro, color: MB.brass)
                        Text(c.line).mbText(.caption).lineLimit(2)
                        if !c.interestLine.isEmpty { Text(c.interestLine).mbText(.caption).lineLimit(2) }
                    }
                    Spacer(minLength: MB.Space.s)
                    VStack(alignment: .trailing, spacing: MB.Space.xxs) {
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
        let percent: String = Figures.percent(c.repaid, decimals: 0)
        let missed: String = c.missed > 0 ? ", \(c.missed) missed instalment\(c.missed == 1 ? "" : "s")" : ""
        return "\(c.name), \(c.securityText.lowercased()), \(percent) repaid, \(c.currency.compact(c.balance)) left to pay" + missed
    }
}
