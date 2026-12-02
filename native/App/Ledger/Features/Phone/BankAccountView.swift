import SwiftUI
import GameCore
import Countries
import Finance
import Simulation

struct BankAccountScreen: View {
    @Environment(GameStore.self) var store
    @Environment(MBEventCenter.self) private var events
    @Binding var tab: BankTab
    @State private var givingOpen = false

    var body: some View {
        Group {
            if let s = store.summary("bank.home", BankHomeSummary.make) {
                if s.isOpen {
                    content(s)
                } else {
                    MBEmptyState.nothingYet(title: "This account is closed.", action: nil)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
        .navigationDestination(isPresented: $givingOpen) { GivingView() }
        .onAppear { clearLoanDot() }
        .onChange(of: tab) { _, _ in clearLoanDot() }
        .onChange(of: events.stage == nil) { _, clear in
            if clear, BankDisplay.shared.heldBalance != nil { BankDisplay.shared.heldBalance = nil }
        }
        .onDisappear { BankDisplay.shared.heldBalance = nil }
    }

    private func content(_ s: BankHomeSummary) -> some View {
        MBScroll {
            hero(s)
            MBCardGrid(items: gridItems(s)) { (item: MBGridItem) in
                accountCard(item.id, s)
            }
            MBSegmented(selection: $tab, items: BankTab.allCases, title: { (t: BankTab) -> String in t.rawValue },
                        style: .tabs, label: "Bank", identifier: { (t: BankTab) -> String in "bank-tab-\(t.rawValue)" })
            tabContent
                .id(tab)
                .transition(.asymmetric(insertion: .opacity.combined(with: .offset(x: tab == .statements ? 12 : -12)),
                                        removal: .opacity))
        }
        .animation(MBMotion.enter, value: tab)
    }

    private func hero(_ s: BankHomeSummary) -> some View {
        VStack(spacing: MB.Space.gutter) {
            MBBankCard(
                summary: MBBankCardSummary(
                    label: s.balance < 0 ? "Overdrawn" : "Your account",
                    amount: BankDisplay.shared.heldBalance ?? s.balance, currency: s.currency, changeMonth: s.monthChange,
                    numberLine: "••••  ••••  ••••  " + s.lastFour, holder: s.holder, holderCaption: "HOLDER",
                    expCaption: "EXP", expText: "--/--", spoken: "Balance " + BankFmt(store: store, company: nil).full(s.balance)),
                style: .bank, size: .bank)
                .frame(width: 340, height: 214)
                .frame(maxWidth: .infinity)
                .accessibilityIdentifier("bank-balance")
            if s.overdraftUsed > 0 {
                MBStatusPill(text: "Overdraft", state: .bad)
            }
            MBGlowChart(points: s.chart, range: .month, labels: s.chartLabels, valueLabels: s.chartLabels.map { _ in "" })
                .padding(MB.Space.l)
                .frame(maxWidth: .infinity)
                .mbCard()
        }
    }

    private func gridItems(_ s: BankHomeSummary) -> [MBGridItem] {
        var items = [
            MBGridItem(id: "acc.available", span: .half, kind: .half, priority: 0),
            MBGridItem(id: "acc.due", span: .half, kind: .half, priority: 1),
            MBGridItem(id: "acc.invest", span: .half, kind: .half, priority: 2)
        ]
        if s.fundBalance != nil { items.append(MBGridItem(id: "acc.fund", span: .half, kind: .half, priority: 3)) }
        return items
    }

    @ViewBuilder private func accountCard(_ id: String, _ s: BankHomeSummary) -> some View {
        switch id {
        case "acc.available":
            VStack(alignment: .leading, spacing: MB.Space.snug) {
                Text("Available").mbText(.caption)
                MBMoney(amount: s.available, currency: s.currency, role: .cardFigure, kind: .amount)
                if s.overdraftLimit > 0 {
                    Text("Overdraft limit " + BankFmt(store: store, company: nil).short(s.overdraftLimit)).mbText(.caption)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(MB.Space.l)
            .mbCard()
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

    @ViewBuilder private var tabContent: some View {
        switch tab {
        case .loans:
            BankLoansTab()
        case .statements:
            VStack(spacing: MB.Space.gutter) {
                BankStatementsTab()
                givingRow
            }
        }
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
        guard tab == .loans else { return }
        for mid in store.loanMessageIDs() { store.markItemSeen(.bank, mid) }
    }
}
