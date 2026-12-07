import SwiftUI
import GameCore
import Countries
import Finance
import Simulation

struct BankAccountScreen: View {
    @State private var account: BankAccountID
    @Environment(GameStore.self) var store
    @Environment(MBEventCenter.self) private var events
    @Binding var tab: BankTab
    @State private var givingOpen = false
    @State private var applying: LoanApplyRequest?

    init(account: BankAccountID, tab: Binding<BankTab>) {
        _account = State(initialValue: account)
        _tab = tab
    }

    var body: some View {
        let s: BankHomeSummary? = store.summary("bank.home." + account.id, { (e: GameEngine) -> BankHomeSummary in BankHomeSummary.make(e, account: account) })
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
        .mbScreen(title: s?.title ?? "Bank", accent: PhoneApp.bank.mbAccent, showsBack: true, pinned: {
            MBSegmented(selection: $tab, items: BankTab.allCases, title: { (t: BankTab) -> String in t.rawValue },
                        style: .tabs, label: "Bank", identifier: { (t: BankTab) -> String in "bank-tab-\(t.rawValue)" })
                .padding(.horizontal, MB.Space.page)
                .padding(.bottom, MB.Space.s)
        }, trailing: { EmptyView() })
        .navigationDestination(isPresented: $givingOpen) { GivingView() }
        .navigationDestination(item: $applying) { (r: LoanApplyRequest) in CompanyRouteDestination(route: .loanTalk(r.prefill)) }
        .onAppear { clearLoanDot() }
        .onChange(of: tab) { _, _ in clearLoanDot() }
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
            hero(s)
        case .loans:
            BankLoansTab(account: account, applying: $applying)
        case .statements:
            VStack(spacing: MB.Space.gutter) {
                BankStatementsTab(account: $account)
                if s.isPersonal { givingRow }
            }
        }
    }

    private func hero(_ s: BankHomeSummary) -> some View {
        VStack(spacing: MB.Space.gutter) {
            statement(s)
            MBGlowChart(points: s.chart, range: .month, labels: s.chartLabels, valueLabels: s.chartValueLabels,
                        emptyText: s.isPersonal ? "Your chart starts tomorrow" : "Your chart starts next month", negativeFill: !s.isPersonal)
                .padding(MB.Space.l)
                .frame(maxWidth: .infinity)
                .mbCard()
        }
    }

    private func statement(_ s: BankHomeSummary) -> some View {
        let shown: Double = (s.isPersonal ? BankDisplay.shared.heldBalance : nil) ?? s.balance
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            HStack(alignment: .firstTextBaseline) {
                MBHeadline(label: shown < 0 ? "Overdrawn" : "Balance",
                           change: s.balanceChange.map { (d: Double) -> MBHeadlineChange in
                               .moved(d, { (v: Double) -> String in s.currency.short(v) }, after: "this month", still: "No change this month")
                           }) {
                    MBMoney(amount: shown, currency: s.currency, role: .displayFigure)
                }
                .accessibilityIdentifier("bank-balance")
                if s.isPersonal, s.overdraftUsed > 0 { MBStatusPill(text: "Overdraft", state: .bad) }
            }
            MBFigureList(rows: rows(s), more: more(s), identifier: "bank-figures")
            if let title = s.nextBillTitle {
                MBRow(title: title, subtitle: s.nextBillDate, trailing: { MBMoney(amount: s.nextBillAmount, currency: s.currency, role: .rowFigure, kind: .cost) })
                    .mbCard()
                    .accessibilityIdentifier("bank-next-bill")
            }
            if s.isPersonal { investRow }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func rows(_ s: BankHomeSummary) -> [MBFigureItem] {
        var out: [MBFigureItem] = [MBFigureItem(label: "In this \(s.period)", value: s.currency.short(s.moneyIn, signed: true), tint: MB.gain),
                                   MBFigureItem(label: "Out this \(s.period)", value: s.currency.short(-s.moneyOut), tint: s.moneyOut > 0 ? MB.loss : MB.ink)]
        if s.isPersonal {
            out.append(MBFigureItem(label: "Overdraft room", value: s.currency.short(max(0, s.overdraftLimit - s.overdraftUsed))))
        } else {
            out.append(MBFigureItem(label: s.heroLabel, value: s.currency.short(s.heroAmount, signed: true), tint: MB.change(s.heroAmount)))
        }
        return out
    }

    private func more(_ s: BankHomeSummary) -> [MBFigureItem] {
        guard s.isPersonal else { return [] }
        var out: [MBFigureItem] = [MBFigureItem(label: "Due in 30 days", value: s.currency.short(s.dueWithin30Days),
                                                note: s.covered ? "Covered" : "Short", tint: s.covered ? MB.ink : MB.loss),
                                   MBFigureItem(label: "Investments", value: s.currency.short(s.investments))]
        if let fund = s.fundBalance { out.append(MBFigureItem(label: "Fund manager", value: s.currency.short(fund))) }
        return out
    }

    private var investRow: some View {
        Button { store.openMarket(tab: .invest) } label: {
            MBRow(title: "Invest", subtitle: "Shares, funds and the fund manager", chevron: true)
        }
        .buttonStyle(MBRowButtonStyle())
        .frame(maxWidth: .infinity)
        .mbCard()
        .accessibilityIdentifier("bank-investments")
    }

    private var givingRow: some View {
        Button { givingOpen = true } label: {
            MBRow(title: "Giving back", chevron: true, leading: {
                MBIconView(.gift, size: 18, color: MB.brass)
                    .frame(width: 36, height: 36)
                    .mbWell()
                    .clipShape(Circle())
            }, trailing: { EmptyView() })
        }
        .buttonStyle(MBPressStyle())
        .mbCard()
        .accessibilityIdentifier("bank-giving")
    }

    private func clearLoanDot() {
        guard tab == .loans, account == .personal else { return }
        for mid in store.loanMessageIDs() { store.markItemSeen(.bank, mid) }
    }
}
