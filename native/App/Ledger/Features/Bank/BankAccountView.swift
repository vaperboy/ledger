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
            MBSegmented(selection: $tab, items: BankTab.allCases, title: { (t: BankTab) -> String in t.rawValue },
                        style: .tabs, label: "Bank", identifier: { (t: BankTab) -> String in "bank-tab-\(t.rawValue)" })
                .padding(.horizontal, MB.Space.page)
                .padding(.bottom, MB.Space.s)
        }, trailing: { EmptyView() })
        .navigationDestination(isPresented: $givingOpen) {
            GivingView()
                .environment(\.mbTrail, parentTrail + ["Bank"])
                .environment(\.mbPhoneHome, phoneHome)
                .mbPhoneStyle(PhoneApp.bank.mbAccent)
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
            MBScroll {
                tabContent(t, s)
            }
        }
    }

    @ViewBuilder private func tabContent(_ page: BankTab, _ s: BankHomeSummary) -> some View {
        switch page {
        case .account:
            account(s)
        case .loans:
            BankLoansTab(applying: $applying)
        case .tax:
            BankTaxTab()
        case .statements:
            VStack(spacing: MB.Space.l) {
                BankStatementsTab()
                givingRow
            }
        }
    }

    private func account(_ s: BankHomeSummary) -> some View {
        VStack(spacing: MB.Space.l) {
            if let debt = s.debt { BankDebtNotice(summary: debt) }
            balance(s)
            MBGlowChart(points: s.chart, range: .month, labels: s.chartLabels, valueLabels: [],
                        emptyText: "Your chart starts tomorrow", title: "Balance chart", pointTexts: s.chartPointTexts, selection: $picked)
                .accessibilityIdentifier("bank-chart")
            MBShortcutRow(items: shortcuts)
            MBFigureGrid(items: week(s))
                .mbCard()
            MBFigureGrid(items: holdings(s))
                .mbCard()
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("bank-figures")
            if s.taxBill > 0 { taxBill(s) } else if let title = s.nextBillTitle { nextBill(title, s) }
            BankRecentList(seeAll: { tab = .statements })
        }
    }

    private func balance(_ s: BankHomeSummary) -> some View {
        let shown: Double = BankDisplay.shared.heldBalance ?? s.balance
        let day: Int? = picked.flatMap { (i: Int) -> Int? in s.chart.indices.contains(i) && s.chartDates.indices.contains(i) ? i : nil }
        return HStack(alignment: .top, spacing: MB.Space.s) {
            MBHeadline(label: day.map { s.chartDates[$0] } ?? (shown < 0 ? "Overdrawn" : "Balance"),
                       change: s.balanceChange.map { (d: Double) -> MBHeadlineChange in
                           .moved(d, { (v: Double) -> String in s.currency.compact(v) }, after: "this month", still: "No change this month")
                       }) {
                ZStack(alignment: .leading) {
                    MBMoney(amount: shown, currency: s.currency, role: .dashFigure, countsUp: true)
                        .mbSuccessPulse(shown)
                        .opacity(day == nil ? 1 : 0)
                    if let day { MBMoney(amount: s.chart[day], currency: s.currency, role: .dashFigure) }
                }
            }
            .accessibilityIdentifier("bank-balance")
            if s.overdraftUsed > 0 { MBStatusPill(text: "Overdraft", state: .bad) }
        }
    }

    private var shortcuts: [MBShortcut] {
        [MBShortcut(id: "bank-borrow", title: "Borrow", icon: .plus, action: { applying = LoanApplyRequest(prefill: nil) }),
         MBShortcut(id: "bank-pay-early", title: "Pay early", icon: .hourglass, action: { tab = .loans }),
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
            MBRow(title: "Tax bill to pay", subtitle: s.taxBillText, chevron: true, leading: { MBIconWell(icon: .document, color: s.taxBillLate ? MB.loss : MB.brass) },
                  trailing: { MBMoney(amount: s.taxBill, currency: s.currency, role: .rowFigure, kind: .cost) })
        }
        .buttonStyle(MBPressStyle())
        .mbCard()
        .accessibilityIdentifier("bank-tax-row")
    }

    private func nextBill(_ title: String, _ s: BankHomeSummary) -> some View {
        MBRow(title: title, subtitle: s.nextBillDate, leading: { MBIconWell(icon: .calendar) },
              trailing: { MBMoney(amount: s.nextBillAmount, currency: s.currency, role: .rowFigure, kind: .cost, countsUp: true) })
            .mbCard()
            .accessibilityIdentifier("bank-next-bill")
    }

    private var givingRow: some View {
        Button { givingOpen = true } label: {
            MBRow(title: "Giving back", subtitle: "Gifts to causes you choose", chevron: true, leading: { MBIconWell(icon: .gift) })
        }
        .buttonStyle(MBPressStyle())
        .mbCard()
        .accessibilityIdentifier("bank-giving")
    }

    private func clearLoanDot() {
        guard tab == .loans else { return }
        for mid in store.loanMessageIDs() { store.markItemSeen(.bank, mid) }
    }
}
