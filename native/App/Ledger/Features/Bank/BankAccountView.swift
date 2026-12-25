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
    @Environment(\.mbTabActive) private var tabActive
    @Binding var tab: BankTab
    @Binding var linked: BankTab?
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
        .mbScreen(title: store.engine?.homeCountry.bankName ?? "Bank", accent: PhoneApp.bank.mbAccent, showsBack: true, pinned: {
            if BankApp.showsAccountChip(tab, linked: linked) { backToAccount }
        }, trailing: {
            if tab == .account, let s, s.isOpen {
                Text("Credit " + s.creditWord.lowercased()).mbText(.caption, color: MB.inkSoft).lineLimit(1).minimumScaleFactor(0.7)
            }
        })
        .mbBack(stepsToAccount ? { tab = .account } : nil)
        .swipeBackEnabled(canStep: { tabActive && stepsToAccount }, step: { tab = .account })
        .navigationDestination(item: $repaying) { (item: LoanSheetItem) in
            MBTaskPage(title: "Loan") { LoanDetailSheet(loanID: item.id) }
                .environment(\.popupClose, { repaying = nil })
                .mbPhoneStyle(PhoneApp.bank.look)
        }
        .onChange(of: repaying != nil) { _, open in BankDisplay.shared.offSheet = open }
        .navigationDestination(isPresented: $givingOpen) {
            GivingView()
                .environment(\.mbTrail, parentTrail + ["Bank"])
                .environment(\.mbPhoneHome, phoneHome)
                .mbPhoneStyle(PhoneApp.bank.look)
        }
        .onChange(of: givingOpen) { _, open in BankDisplay.shared.offSheet = open }
        .onChange(of: applying) { _, request in
            guard let request else { return }
            applying = nil
            store.push(.loanTalk(request.prefill), here: true)
        }
        .onAppear { clearLoanDot() }
        .onChange(of: tab) { _, now in
            if now == .account { linked = nil }
            picked = nil
            clearLoanDot()
        }
        .onChange(of: events.stage == nil) { _, clear in
            if clear, BankDisplay.shared.heldBalance != nil { BankDisplay.shared.heldBalance = nil }
        }
        .onDisappear { BankDisplay.shared.heldBalance = nil }
    }

    private var stepsToAccount: Bool { BankApp.backGoesToAccount(tab, linked: linked) }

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
        BankPage(active: active, flush: true) {
            balance(s).coachAnchor(.bankAccount, enabled: active)
            VStack(spacing: 0) {
                BankCurve(points: s.chart, texts: s.chartPointTexts, selection: $picked)
                BankShortcuts(items: shortcuts)
                    .padding(.horizontal, MB.Space.page)
                    .padding(.top, MB.Space.xs)
                    .padding(.bottom, MB.Space.l + MBAppLook.bankSheet.radii.card)
                    .background(MBAppLook.bank.surface)
            }
            .padding(.horizontal, -MB.Space.page)
        } sheet: {
            if let debt = s.debt { BankDebtNotice(summary: debt) }
            if s.taxBill > 0 { taxBill(s) }
            BankRecentList(seeAll: { tab = .statements })
            if s.taxBill <= 0, let title = s.nextBillTitle {
                BankSection("Coming up") { nextBill(title, s) }
            }
            BankSection("Last 7 days") {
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
            Text(changeText(s.moneyIn - s.moneyOut, s.currency)).mbText(.body, color: MB.change(abs(s.moneyIn - s.moneyOut) < 0.5 ? 0 : s.moneyIn - s.moneyOut))
            if s.overdraftUsed > 0 { MBStatusPill(text: "Overdraft", state: .bad) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("bank-balance")
    }

    private func changeText(_ change: Double, _ currency: Currency) -> String {
        if abs(change) < 0.5 { return "No change in the last 7 days" }
        return currency.change(change, compact: abs(change) >= 1_000_000) + " in the last 7 days"
    }

    private var shortcuts: [MBShortcut] {
        [MBShortcut(id: "bank-tab-Tax", title: "Pay tax", icon: .document, action: { tab = .tax }),
         MBShortcut(id: "bank-tab-Loans", title: "Loans", icon: .coinIn, action: { tab = .loans }),
         MBShortcut(id: "bank-tab-Statements", title: "Statements", icon: .stats, action: { tab = .statements }),
         MBShortcut(id: "bank-pay-early", title: "Repay", icon: .arrowRight, action: repay)]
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
        [MBFigureItem(label: "Money in", value: s.currency.change(s.moneyIn, compact: s.moneyIn >= 1_000_000), tint: MB.gain),
         MBFigureItem(label: "Money out", value: money(-s.moneyOut, s.currency)),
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
            MBMoney(amount: -s.nextBillAmount, currency: s.currency, role: .rowFigure, kind: .change, tint: MB.ink, countsUp: true)
        }
        .accessibilityIdentifier("bank-next-bill")
    }

    private func clearLoanDot() {
        guard tab == .loans else { return }
        for mid in store.loanMessageIDs() { store.markItemSeen(.bank, mid) }
    }
}
