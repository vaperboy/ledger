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
            if s.isPersonal {
                MBCardGrid(items: gridItems(s)) { (item: MBGridItem) in
                    accountCard(item.id, s)
                }
            }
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
        VStack(alignment: .leading, spacing: MB.Space.m) {
            HStack(alignment: .firstTextBaseline) {
                Text(s.heroLabel).mbText(.caption, color: MB.inkSoft)
                Spacer(minLength: MB.Space.s)
                if s.isPersonal, s.overdraftUsed > 0 { MBStatusPill(text: "Overdraft", state: .bad) }
            }
            MBMoney(amount: (s.isPersonal ? BankDisplay.shared.heldBalance : nil) ?? s.heroAmount, currency: s.currency, role: .heroFigure,
                    kind: s.heroIsResult ? .change : .amount)
                .accessibilityIdentifier("bank-balance")
            HStack(alignment: .top, spacing: MB.Space.m) {
                if s.isPersonal {
                    statementFigure("Overdraft room") {
                        MBMoney(amount: max(0, s.overdraftLimit - s.overdraftUsed), currency: s.currency, role: .rowFigure, kind: .amount)
                    }
                }
                statementFigure("In this \(s.period)") {
                    MBMoney(amount: s.moneyIn, currency: s.currency, role: .rowFigure, kind: .change)
                }
                statementFigure("Out this \(s.period)") {
                    MBMoney(amount: s.moneyOut, currency: s.currency, role: .rowFigure, kind: .cost)
                }
            }
            if let title = s.nextBillTitle {
                MBRow(title: title, subtitle: s.nextBillDate, trailing: { MBMoney(amount: s.nextBillAmount, currency: s.currency, role: .rowFigure, kind: .cost) })
                    .accessibilityIdentifier("bank-next-bill")
            }
        }
        .padding(MB.Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }

    private func statementFigure<V: View>(_ label: String, @ViewBuilder _ value: () -> V) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(label).mbText(.caption, color: MB.inkSoft)
            value().lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func gridItems(_ s: BankHomeSummary) -> [MBGridItem] {
        var items = [
            MBGridItem(id: "acc.due", span: .half, kind: .half, priority: 0),
            MBGridItem(id: "acc.invest", span: .half, kind: .half, priority: 1)
        ]
        if s.fundBalance != nil { items.append(MBGridItem(id: "acc.fund", span: .half, kind: .half, priority: 2)) }
        return items
    }

    @ViewBuilder private func accountCard(_ id: String, _ s: BankHomeSummary) -> some View {
        switch id {
        case "acc.due":
            VStack(alignment: .leading, spacing: MB.Space.snug) {
                Text("Due in 30 days").mbText(.caption)
                MBMoney(amount: s.dueWithin30Days, currency: s.currency, role: .cardFigure, kind: .cost)
                MBStatusPill(text: s.covered ? "Covered" : "Short", state: s.covered ? .ok : .bad)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(MB.Space.l)
            .mbCard()
        case "acc.invest":
            marketCard(title: "Investments", amount: s.investments, currency: s.currency, identifier: "bank-investments")
        default:
            marketCard(title: "Fund manager", amount: s.fundBalance ?? 0, currency: s.currency, identifier: "bank-fund")
        }
    }

    private func marketCard(title: String, amount: Double, currency: Currency, identifier: String) -> some View {
        Button { store.openMarket(tab: .invest) } label: {
            VStack(alignment: .leading, spacing: MB.Space.snug) {
                HStack {
                    Text(title).mbText(.caption)
                    Spacer(minLength: 0)
                    MBIconView(.chevron, size: 14, color: MB.inkFaint)
                }
                MBMoney(amount: amount, currency: currency, role: .cardFigure, kind: .amount)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(MB.Space.l)
            .mbCard()
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier(identifier)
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
