import SwiftUI
import GameCore
import Countries
import Finance
import Simulation

struct BankAccountScreen: View {
    @Environment(GameStore.self) var store
    @Environment(MBEventCenter.self) private var events
    @Environment(\.mbPhoneHome) private var phoneHome
    @Environment(\.mbTrail) private var parentTrail
    @Binding var tab: BankTab
    @State private var givingOpen = false
    @State private var applying: LoanApplyRequest?
    @State private var picked: Int?
    @State private var repaying: LoanSheetItem?

    var body: some View {
        let s: BankHomeSummary? = store.summary("bank.home", { (e: GameEngine) -> BankHomeSummary in BankHomeSummary.make(e) })
        Group {
            if let s {
                if s.isOpen {
                    content(s)
                } else {
                    MBEmptyState.nothingYet(title: "This account is closed.", action: nil)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
        .accessibilityIdentifier("bank-app")
        .mbScreen(title: "Bank", accent: PhoneApp.bank.mbAccent, showsBack: true, pinned: {
            if tab != .account { backToAccount }
        }, trailing: { EmptyView() })
        .mbSheet(item: $repaying, title: { _ in "Loan" }, detent: .full) { (item: LoanSheetItem) in LoanDetailSheet(loanID: item.id) }
        .navigationDestination(isPresented: $givingOpen) {
            GivingView()
                .environment(\.mbTrail, parentTrail + ["Bank"])
                .environment(\.mbPhoneHome, phoneHome)
                .mbPhoneStyle(PhoneApp.bank.look)
        }
        .onChange(of: applying) { _, request in
            guard let request else { return }
            applying = nil
            store.push(.loanTalk(request.prefill), here: true)
        }
        .onAppear { clearLoanDot() }
        .onChange(of: tab) { _, _ in
            picked = nil
            clearLoanDot()
        }
        .onChange(of: events.stage == nil) { _, clear in
            if clear, BankDisplay.shared.heldBalance != nil { BankDisplay.shared.heldBalance = nil }
        }
        .onDisappear { BankDisplay.shared.heldBalance = nil }
    }

    private var backToAccount: some View {
        HStack {
            MBChip(title: "Account", icon: .bank) {
                MBSound.play(.select)
                tab = .account
            }
            .accessibilityIdentifier("bank-tab-Account")
            Spacer(minLength: 0)
        }
        .padding(.horizontal, MB.Space.page)
        .frame(maxWidth: BankMetrics.readable)
    }

    private func content(_ s: BankHomeSummary) -> some View {
        tabContent(tab, s)
    }

    @ViewBuilder private func tabContent(_ page: BankTab, _ s: BankHomeSummary) -> some View {
        let active: Bool = page == tab
        switch page {
        case .account:
            account(s, active: active)
        case .loans:
            BankLoansTab(active: active, applying: $applying)
        case .tax:
            BankTaxTab(active: active)
        case .statements:
            BankStatementsTab(active: active, openGiving: { givingOpen = true })
        }
    }

    private func account(_ s: BankHomeSummary, active: Bool) -> some View {
        BankPage(active: active) {
            balance(s)
            MBShortcutRow(items: shortcuts)
        } sheet: {
            if let debt = s.debt { BankDebtNotice(summary: debt) }
            if s.taxBill > 0 { taxBill(s) }
            BankRecentList(seeAll: { tab = .statements })
            if s.taxBill <= 0, let title = s.nextBillTitle { nextBill(title, s) }
            BankSection("This week") {
                MBFigureGrid(items: week(s))
            }
            BankSection("What you hold") {
                MBFigureGrid(items: holdings(s))
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("bank-figures")
                Button { store.openMarket(tab: .invest) } label: {
                    MBRow(title: "Invest", chevron: true, leading: { MBIconWell(icon: .chartUp) })
                }
                .buttonStyle(MBRowButtonStyle())
                .accessibilityIdentifier("bank-investments")
            }
        }
    }

    @ViewBuilder private func balance(_ s: BankHomeSummary) -> some View {
        let shown: Double = BankDisplay.shared.heldBalance ?? s.balance
        let day: Int? = picked.flatMap { (i: Int) -> Int? in s.chart.indices.contains(i) && s.chartDates.indices.contains(i) ? i : nil }
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text(day.map { s.chartDates[$0] } ?? (shown < 0 ? "Overdrawn" : "Your balance")).mbText(.body, color: MB.inkSoft)
            ZStack(alignment: .leading) {
                BankBigFigure(amount: shown, currency: s.currency)
                    .mbSuccessPulse(shown)
                    .opacity(day == nil ? 1 : 0)
                if let day { BankBigFigure(amount: s.chart[day], currency: s.currency) }
            }
            if let change = s.balanceChange {
                Text(changeText(change, s.currency)).mbText(.body, color: MB.change(abs(change) < 0.5 ? 0 : change))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("bank-balance")
        ViewThatFits(in: .horizontal) {
            HStack(spacing: MB.Space.s) { standing(s) }
            VStack(alignment: .leading, spacing: MB.Space.s) { standing(s) }
        }
        MBGlowChart(points: s.chart, range: .month, labels: s.chartLabels, valueLabels: [],
                    emptyText: "Your chart starts tomorrow", title: "Balance chart", pointTexts: s.chartPointTexts, selection: $picked)
            .accessibilityIdentifier("bank-chart")
    }

    @ViewBuilder private func standing(_ s: BankHomeSummary) -> some View {
        Text("Credit " + s.creditWord.lowercased()).mbText(.caption, color: MB.inkSoft)
        if s.overdraftUsed > 0 { MBStatusPill(text: "Overdraft", state: .bad) }
    }

    private func changeText(_ change: Double, _ currency: Currency) -> String {
        if abs(change) < 0.5 { return "No change this month" }
        return (change > 0 ? "+" : "\u{2212}") + currency.compact(abs(change)) + " this month"
    }

    private var shortcuts: [MBShortcut] {
        [MBShortcut(id: "bank-tab-Tax", title: "Pay tax", icon: .document, action: { tab = .tax }),
         MBShortcut(id: "bank-tab-Loans", title: "Loans", icon: .coin, action: { tab = .loans }),
         MBShortcut(id: "bank-tab-Statements", title: "Statements", icon: .stats, action: { tab = .statements }),
         MBShortcut(id: "bank-pay-early", title: "Repay", icon: .hourglass, action: repay)]
    }

    private func repay() {
        let open: [Int] = (store.engine?.state.loans ?? []).filter { $0.balance > 0 }.map(\.id)
        if open.count == 1, store.engine?.contractStatus(open[0]) == nil {
            repaying = LoanSheetItem(id: open[0])
        } else {
            tab = .loans
        }
    }

    private func money(_ value: Double, _ currency: Currency) -> String {
        abs(value) < 1_000_000 ? currency.amount(value) : currency.compact(value)
    }

    private func week(_ s: BankHomeSummary) -> [MBFigureItem] {
        [MBFigureItem(label: "In this week", value: s.currency.change(s.moneyIn, compact: s.moneyIn >= 1_000_000), tint: MB.gain),
         MBFigureItem(label: "Out this week", value: money(-s.moneyOut, s.currency)),
         MBFigureItem(label: "Due in 30 days", value: money(s.dueWithin30Days, s.currency),
                      note: s.covered ? "Covered" : "Short", tint: s.covered ? MB.ink : MB.loss)]
    }

    private func holdings(_ s: BankHomeSummary) -> [MBFigureItem] {
        var out: [MBFigureItem] = [MBFigureItem(label: "Overdraft room", value: money(max(0, s.overdraftLimit - s.overdraftUsed), s.currency)),
                                   MBFigureItem(label: "Investments", value: money(s.investments, s.currency))]
        if let fund = s.fundBalance { out.append(MBFigureItem(label: "Fund manager", value: money(fund, s.currency))) }
        return out
    }

    private func taxBill(_ s: BankHomeSummary) -> some View {
        Button { tab = .tax } label: {
            HStack(spacing: MB.Space.m) {
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text("Tax bill " + s.currency.amount(s.taxBill)).mbText(.name)
                    Text(s.taxBillText).mbText(.caption, color: s.taxBillLate ? MB.loss : MB.inkSoft)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Text("Pay")
                    .mbText(.buttonL, color: MB.brassInk)
                    .padding(.horizontal, MB.Space.stageSide)
                    .frame(minHeight: MB.Space.touch)
                    .background(Capsule().fill(MBInk(MB.brass)))
            }
            .contentShape(Rectangle())
            .mbCard(lift: .flat)
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("bank-tax-row")
        .mbPhoneStyle(.bankNotice)
    }

    private func nextBill(_ title: String, _ s: BankHomeSummary) -> some View {
        MBRow(title: title, subtitle: s.nextBillDate) {
            MBMoney(amount: s.nextBillAmount, currency: s.currency, role: .rowFigure, kind: .cost, countsUp: true)
        }
        .accessibilityIdentifier("bank-next-bill")
    }

    private func clearLoanDot() {
        guard tab == .loans else { return }
        for mid in store.loanMessageIDs() { store.markItemSeen(.bank, mid) }
    }
}
