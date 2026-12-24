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
            BankTabs(selection: $tab)
        }, trailing: { EmptyView() })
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

    private func content(_ s: BankHomeSummary) -> some View {
        MBPager(items: BankTab.allCases, selection: $tab) { (t: BankTab) in
            tabContent(t, s)
        }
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
            balance(s).coachAnchor(.bankAccount, enabled: active)
        } sheet: {
            if let debt = s.debt { BankDebtNotice(summary: debt) }
            if s.taxBill > 0 { taxBill(s) } else if let title = s.nextBillTitle { nextBill(title, s) }
            MBShortcutRow(items: shortcuts)
            BankRecentList(seeAll: { tab = .statements })
            BankSection("This week") {
                MBFigureGrid(items: week(s))
            }
            BankSection("What you hold") {
                MBFigureGrid(items: holdings(s))
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("bank-figures")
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
        [MBShortcut(id: "bank-borrow", title: "Borrow", icon: .plus, action: { applying = LoanApplyRequest(prefill: nil) }),
         MBShortcut(id: "bank-pay-early", title: "Repay", icon: .hourglass, action: { tab = .loans }),
         MBShortcut(id: "bank-open-statements", title: "Statements", icon: .stats, action: { tab = .statements }),
         MBShortcut(id: "bank-investments", title: "Invest", icon: .chartUp, action: { store.openMarket(tab: .invest) })]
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
