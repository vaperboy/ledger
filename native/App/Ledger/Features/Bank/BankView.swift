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
    let contracts: [ContractRowSummary]

    static func make(_ e: GameEngine) -> BankLoansSummary {
        let s = e.state
        let open: [Loan] = s.loans.filter { $0.balance > 0 }
        let bought: [Int: String] = Dictionary(e.loanRecords().compactMap { (r: LoanRecord) -> (Int, String)? in r.boughtName.map { (r.id, $0) } }, uniquingKeysWith: { (a: String, _: String) -> String in a })
        let cards: [LoanCardSummary] = open.map { (l: Loan) -> LoanCardSummary in
            let cur: Currency = e.homeCurrency
            let p: LoanPayoff? = e.loanPayoff(loanID: l.id)
            let rate: String = Figures.percent(p?.yearlyRate ?? Banking.rate(of: l, state: s), decimals: 2)
            let months: String = e.loanMonthsLeft(loanID: l.id).map { " · \($0.countText("month")) to go" } ?? ""
            let interest: String = (p?.interestLeft ?? 0) > 0 ? "About \(cur.compact(p?.interestLeft ?? 0)) interest still to come" : ""
            let repaid: Double = l.originalAmount > 0 ? max(0, min(1, 1 - l.balance / l.originalAmount)) : 0
            return LoanCardSummary(id: l.id, name: LoanWords.title(name: l.name, bought: bought[l.id]), balance: l.balance, repaid: repaid,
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
                                contracts: ContractListSummary.running(e).rows)
    }
}

struct LoanSheetItem: Identifiable, Hashable {
    let id: Int
}

struct LoanApplyRequest: Hashable {
    var prefill: Double?
}

struct BankLoansTab: View {
    @Environment(GameStore.self) var store

    var active: Bool
    @State private var openLoan: LoanSheetItem?
    @Binding var applying: LoanApplyRequest?

    var body: some View {
        let s: BankLoansSummary? = store.summary("bank.loans", { (e: GameEngine) -> BankLoansSummary in BankLoansSummary.make(e) })
        BankPage(active: active) {
            if let s { owed(s) }
        } sheet: {
            if let s { sheet(s) }
        }
        .navigationDestination(item: $openLoan) { (item: LoanSheetItem) in
            LoanDetailSheet(loanID: item.id)
                .environment(\.popupClose, { openLoan = nil })
                .mbPhoneStyle(PhoneApp.bank.look)
        }
        .onChange(of: openLoan != nil) { _, open in BankDisplay.shared.offSheet = open }
        .onAppear { openWithAmount() }
        .onChange(of: store.pendingLoanApply) { _, _ in openWithAmount() }
    }

    @ViewBuilder private func sheet(_ s: BankLoansSummary) -> some View {
        if let debt = s.debt { BankDebtNotice(summary: debt) }
        if s.loans.isEmpty && s.contracts.isEmpty {
            MBEmptyState(drawing: .emptyLoans, title: "You owe nothing. Every loan you take shows here with what is left to pay.")
                .frame(maxWidth: .infinity)
                .accessibilityIdentifier("empty-loans")
        } else {
            running(s)
        }
        offers(s)
        SignedDeedList()
        Button("Apply for a loan") { MBHaptics.play(.tick); applying = LoanApplyRequest(prefill: nil) }
            .buttonStyle(MBPrimaryButtonStyle(size: .large))
            .accessibilityIdentifier("bank-apply-loan")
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

    @ViewBuilder private func owed(_ s: BankLoansSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text("You owe").mbText(.body, color: MB.inkSoft)
            if s.owed > 0 {
                BankBigFigure(amount: s.owed, currency: s.currency)
            } else {
                Text("Nothing").mbText(.dashFigure)
            }
        }
        .accessibilityElement(children: .combine)
        if s.missed > 0 { MBStatusPill(text: "\(s.missed) missed", state: .bad) }
        Text("Credit: \(s.creditWord.lowercased()). \(s.bankRateText)." + (s.owed > 0 ? " \(s.currency.compact(s.monthly)) a month." : ""))
            .mbText(.caption, color: MB.inkSoft)
            .fixedSize(horizontal: false, vertical: true)
        if s.missed > 0 {
            Text("Pay it before the next week: a missed payment adds a penalty and hurts your credit.")
                .mbText(.caption, color: MB.loss)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func running(_ s: BankLoansSummary) -> some View {
        BankSection(title: "Running", trailing: {
            Text("\(s.loans.count + s.contracts.count)").mbText(.caption, color: MB.inkSoft)
        }) {
            MBRowStack(inset: 0) {
                ForEach(s.loans) { (c: LoanCardSummary) in loanRow(c) }
                ForEach(s.contracts) { (r: ContractRowSummary) in contractRow(r) }
            }
        }
    }

    private func loanRow(_ c: LoanCardSummary) -> some View {
        Button { MBHaptics.play(.tick); open(c.id) } label: {
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                MBMeterRow(title: c.name, value: c.currency.compact(c.balance) + " left", detail: c.securityText + " · " + c.line,
                           note: Figures.percent(c.repaid, decimals: 0) + " paid", fraction: c.repaid, tint: c.missed > 0 ? MB.loss : MB.brass)
                if !c.interestLine.isEmpty { Text(c.interestLine).mbText(.caption, color: MB.inkSoft) }
                if c.missed > 0 { MBStatusPill(text: "\(c.missed) missed", state: .bad) }
            }
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken(c))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("bank-loan-\(c.id)")
    }

    private func contractRow(_ r: ContractRowSummary) -> some View {
        Button { MBHaptics.play(.tick); store.push(.contract(r.id)) } label: {
            MBMeterRow(title: r.title, value: r.left + " left", detail: r.line, note: Figures.percent(r.share, decimals: 0) + " paid",
                       fraction: r.share, tint: r.isLate ? MB.loss : MB.brass)
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier("contract-row-\(r.id)")
    }

    private func offers(_ s: BankLoansSummary) -> some View {
        BankSection("What the bank offers") {
            if let reason = s.offers.pausedReason {
                Text(reason).mbText(.caption, color: MB.loss).fixedSize(horizontal: false, vertical: true)
            } else {
                MBRowStack {
                    MBRow(title: "Unsecured loan", subtitle: "Against your income", leading: { MBIconWell(icon: .coin) },
                          trailing: { Text("up to " + s.currency.compact(s.offers.unsecuredLimit)).mbText(.rowFigure, color: MB.ink) })
                        .accessibilityIdentifier("bank-offer-unsecured")
                    MBRow(title: "Secured loan", subtitle: "Against a building, machine or vehicle you own", leading: { MBIconWell(icon: .lock) },
                          trailing: { Text("up to " + s.currency.compact(s.offers.securedLimit)).mbText(.rowFigure, color: MB.ink) })
                        .accessibilityIdentifier("bank-offer-secured")
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("bank-offers")
    }

    private func spoken(_ c: LoanCardSummary) -> String {
        let percent: String = Figures.percent(c.repaid, decimals: 0)
        let missed: String = c.missed > 0 ? ", \(c.missed) missed payment\(c.missed == 1 ? "" : "s")" : ""
        return "\(c.name), \(c.securityText.lowercased()), \(percent) repaid, \(c.currency.compact(c.balance)) left to pay" + missed
    }
}
