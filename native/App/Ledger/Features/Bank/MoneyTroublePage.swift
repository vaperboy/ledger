import SwiftUI
import GameCore
import Countries
import OnlineLogic
import Finance
import Property
import Simulation

struct MoneyTroubleSummary: ScreenSummary {
    var currency: Currency
    var trouble: MoneyTrouble?
    var dueDate: String

    static func make(_ e: GameEngine) -> MoneyTroubleSummary {
        let trouble: MoneyTrouble? = e.moneyTrouble() ?? e.nextPaymentTrouble()
        return MoneyTroubleSummary(currency: e.homeCurrency, trouble: trouble,
                                   dueDate: trouble?.deadlineWeek.map { GameCalendar.dateString(week: $0) } ?? "")
    }
}

struct MoneyTroublePage: View {
    @Environment(GameStore.self) private var store
    @State private var pending: PendingAction?

    var body: some View {
        let summary: MoneyTroubleSummary? = store.summary("money.trouble") { MoneyTroubleSummary.make($0) }
        MBScroll {
            VStack(alignment: .leading, spacing: MB.Space.l) {
                if let s = summary, let t = s.trouble {
                    head(t, s)
                    ways(t, s.currency)
                    bankSells(t, s.currency)
                    Button("Your loans") { MBHaptics.play(.tick); store.push(.bankLoans, here: true) }
                        .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                        .accessibilityIdentifier("trouble-bank")
                } else {
                    MBEmptyState.nothingYet(title: "You are not short of money.", action: nil)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, MB.Space.page)
            .padding(.bottom, MB.Space.l)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("money-trouble")
        }
        .mbScreen(title: "Money", showsBack: true)
        .mbPhoneStyle(PhoneApp.bank.look)
        .mbConfirm($pending)
        .onAppear { if store.engine?.moneyTroubleUnseen == true { _ = store.act { $0.markMoneyTroubleSeen() } } }
    }

    private func head(_ t: MoneyTrouble, _ s: MoneyTroubleSummary) -> some View {
        let title: String
        let line: String
        if t.sellingDown {
            title = "The bank is selling"
            line = "Unused things go first, running businesses last."
        } else if let left = t.weeksLeft {
            title = "You are \(s.currency.compact(t.shortage)) short"
            line = "Nothing is sold before \(s.dueDate). \(Figures.counted(left, "week", "weeks")) left."
        } else if !t.lastWeek {
            title = "You are \(s.currency.compact(t.shortage)) short"
            line = "For the next loan payment."
        } else {
            title = "One week left"
            line = t.shortage >= 1 ? "You are \(s.currency.compact(t.shortage)) short." : "Your money is nearly gone."
        }
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            Text(title).mbText(.cardTitle, color: MB.ink)
            Text(line).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            if let left = t.weeksLeft {
                let week: Int = max(1, min(t.graceWeeks, t.graceWeeks - left + 1))
                HStack(spacing: MB.Space.xs) {
                    ForEach(1...t.graceWeeks, id: \.self) { (i: Int) in
                        Capsule().fill(i <= week ? MB.loss : MB.hair).frame(height: 4)
                    }
                }
                .accessibilityHidden(true)
                Text("Week \(week) of \(t.graceWeeks)").mbText(.caption, color: MB.inkSoft)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func ways(_ t: MoneyTrouble, _ cur: Currency) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            BankHeading(text: "Ways out")
            ForEach(t.ways) { (w: MoneyWay) in
                MBHairline()
                Button { open(w.target) } label: {
                    MBRow(title: title(w), subtitle: detail(w), chevron: true, leading: { EmptyView() }, trailing: {
                        Text(figure(w, cur)).mbText(.rowFigure, color: MB.gain)
                    })
                    .frame(minHeight: BankMetrics.rowHeight)
                }
                .buttonStyle(MBRowButtonStyle())
                .accessibilityIdentifier("trouble-way-\(w.id)")
            }
            ForEach(t.loans) { (l: MoneyLoanEase) in
                MBHairline()
                Button { askEase(l, cur) } label: {
                    MBRow(title: "Smaller payments: \(l.name.lowercased())",
                          subtitle: "\(Figures.counted(l.offer.monthsAfter - l.offer.monthsNow, "month", "months")) longer, \(cur.compact(l.offer.extraInterest)) more interest",
                          leading: { EmptyView() }, trailing: {
                        Text(cur.compact(l.offer.monthlySaving) + " less a month").mbText(.rowFigure, color: MB.gain)
                    })
                    .frame(minHeight: BankMetrics.rowHeight)
                }
                .buttonStyle(MBRowButtonStyle())
                .accessibilityIdentifier("trouble-ease-\(l.id)")
            }
            if t.ways.isEmpty && t.loans.isEmpty {
                MBHairline()
                Text("Nothing is idle. Pay in money or close what loses it.").mbText(.body, color: MB.inkSoft)
                    .padding(.vertical, MB.Space.m)
            }
        }
    }

    @ViewBuilder private func bankSells(_ t: MoneyTrouble, _ cur: Currency) -> some View {
        if !t.sellFirst.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                BankHeading(text: "The bank sells first")
                ForEach(t.sellFirst) { (sale: MoneySale) in
                    MBHairline()
                    MBRow(title: sale.name.prefix(1).uppercased() + sale.name.dropFirst(), subtitle: "Worth \(cur.compact(sale.value))", leading: { EmptyView() }, trailing: {
                        Text("for " + cur.compact(sale.raises)).mbText(.rowFigure, color: MB.loss)
                    })
                    .frame(minHeight: BankMetrics.rowHeight)
                }
            }
        }
    }

    private func title(_ w: MoneyWay) -> String {
        let place: String = w.building.map { "\($0.title.lowercased()) in \(w.name)" } ?? w.name
        switch w.kind {
        case .letBuilding: return "Let the empty \(place)"
        case .sellBuilding: return "Sell the \(place)"
        case .stopMarketing: return "Stop marketing at \(w.name)"
        case .sellInvestments: return "Sell your investments"
        case .sellMachine, .sellVehicle, .sellStock: return "Sell: \(w.name.lowercased())"
        }
    }

    private func detail(_ w: MoneyWay) -> String? {
        switch w.kind {
        case .letBuilding: return "Fair rent"
        case .sellBuilding, .sellMachine, .sellVehicle, .sellStock: return "Value"
        case .stopMarketing: return "Spent every week"
        case .sellInvestments: return nil
        }
    }

    private func figure(_ w: MoneyWay, _ cur: Currency) -> String {
        switch w.kind {
        case .letBuilding: return "+" + cur.compact(w.amount) + " a month"
        case .stopMarketing: return "+" + cur.compact(w.amount) + " a week"
        default: return "+" + cur.compact(w.amount)
        }
    }

    private func open(_ target: MoneyWay.Target) {
        MBHaptics.play(.tick)
        switch target {
        case .building(let id): store.push(.building(id))
        case .company(let id): store.openCompany(id)
        case .marketing(let id): store.openCompany(id, section: .marketing)
        case .marketplace: store.openApp(.marketplace)
        case .investments: store.openMarket(tab: .invest)
        }
    }

    private func askEase(_ l: MoneyLoanEase, _ cur: Currency) {
        let id: Int = l.id
        pending = PendingAction(
            title: "Smaller payments?",
            message: "\(cur.compact(l.offer.monthlyAfter)) a month instead of \(cur.compact(l.offer.monthlyNow)). You pay for \(Figures.counted(l.offer.monthsAfter, "month", "months")) and \(cur.compact(l.offer.extraInterest)) more in interest. Once per loan.",
            button: "Agree", alwaysAsk: true) {
            let result = store.act { $0.easeLoanPayments(loanID: id) }
            if case .success? = result {
                MBHaptics.play(.outcomeGood)
                store.show("Your payments are smaller now.", tone: "good")
            } else {
                MBHaptics.play(.refuse)
                store.show("The bank cannot change this loan.", tone: "warn")
            }
        }
    }
}

struct BankLoansPage: View {
    @Environment(GameStore.self) private var store
    @State private var applying: LoanApplyRequest?

    var body: some View {
        BankLoansTab(active: true, applying: $applying)
            .mbScreen(title: "Loans", accent: PhoneApp.bank.mbAccent)
            .mbPhoneStyle(PhoneApp.bank.look)
            .onChange(of: applying) { _, request in
                guard let request else { return }
                applying = nil
                store.push(.loanTalk(request.prefill), here: true)
            }
    }
}

struct MoneyTroubleLanding: ViewModifier {
    @Environment(GameStore.self) private var store

    private var due: Bool {
        guard !store.isAdvancing, LaunchState.shared.surface(store) == .game else { return false }
        return store.engine?.moneyTroubleUnseen ?? false
    }

    func body(content: Content) -> some View {
        content.task(id: due) {
            guard due else { return }
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled, due else { return }
            store.push(.moneyTrouble, here: true)
        }
    }
}
