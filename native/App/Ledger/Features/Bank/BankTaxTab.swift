import SwiftUI
import GameCore
import Countries
import Finance
import Simulation

struct BankTaxSummary: ScreenSummary {
    let currency: Currency
    let rateText: String
    let profit: Double
    let salary: Double
    let lossCarriedOver: Double
    let lossUsed: Double
    let lines: [TaxLine]
    let account: TaxAccount
    let accountBalance: Double
    let town: TownShopTaxRead

    static func make(_ e: GameEngine) -> BankTaxSummary {
        let page: PlayerTaxPage = e.playerTaxPage
        let cur: Currency = e.homeCurrency
        return BankTaxSummary(
            currency: cur, rateText: Figures.percent(page.profitTaxRate, decimals: 1), profit: page.profitThisYear,
            salary: page.salaryThisYear, lossCarriedOver: page.lossCarriedOver, lossUsed: page.lossUsedThisYear,
            lines: TaxExplainer.lines(page.breakdown, country: e.homeCountry, money: { (v: Double) -> String in cur.compact(v) }),
            account: e.taxAccount, accountBalance: e.state.cash, town: e.townShopTax)
    }
}

enum TaxPaySheet: String, Identifiable {
    case part
    var id: String { rawValue }
}

struct BankTaxTab: View {
    @Environment(GameStore.self) var store
    var active: Bool
    @State private var paying: TaxPaySheet?

    var body: some View {
        let s: BankTaxSummary? = store.summary("bank.tax", { (e: GameEngine) -> BankTaxSummary in BankTaxSummary.make(e) })
        BankPage(active: active) {
            if let s { owed(s) }
        } sheet: {
            if let s { sheet(s) }
        }
        .navigationDestination(item: $paying) { (_: TaxPaySheet) in
            BankTaxPayPage(choices: { (s: BankTaxSummary) -> [BankPartChoice] in choices(s) }, onPay: pay)
                .mbPhoneStyle(PhoneApp.bank.look)
        }
        .onChange(of: paying != nil) { _, open in BankDisplay.shared.offSheet = open }
    }

    @ViewBuilder private func sheet(_ s: BankTaxSummary) -> some View {
        if let late = s.account.blockedReason { lateNotice(late, s) }
        billCard(s)
        payButtons(s)
        paidCard(s)
        figuresCard(s)
        if !s.lines.isEmpty { linesCard(s) }
        if !s.town.rows.isEmpty || s.town.thisYear > 0 { townCard(s) }
        Text("One income tax covers all your profit and your salary, at your home country's rate. A loss is carried over and lowers the tax on later profit.")
            .mbText(.caption, color: MB.inkSoft)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func choices(_ s: BankTaxSummary) -> [BankPartChoice] {
        let a: TaxAccount = s.account
        var out: [BankPartChoice] = [BankPartChoice(title: "Half", amount: (a.owed / 2).rounded())]
        if a.bill > 0 && a.accrued > 0 { out.append(BankPartChoice(title: "The bill", amount: a.bill)) }
        out.append(BankPartChoice(title: "All", amount: a.owed))
        return out
    }

    private func pay(_ amount: Double) {
        let result: TaxPaymentResult? = store.act({ (g: inout GameEngine) -> TaxPaymentResult in g.payTax(amount) })
        switch result {
        case .paid(let sum)?:
            paying = nil
            let left: Double = store.engine?.taxAccount.bill ?? 0
            let cur: Currency? = store.engine?.homeCurrency
            store.show("\(cur?.compact(sum) ?? "") of tax paid." + (left > 0 ? " \(cur?.compact(left) ?? "") of the bill is left." : ""), tone: "good")
        case .refused(let why)?:
            store.show(why, tone: "warn")
        case nil:
            break
        }
    }

    private func pill(_ a: TaxAccount) -> (text: String, state: MBStatusPill.State)? {
        switch a.state {
        case .due: return (a.dueText, .ok)
        case .soon: return (a.daysLeft == 0 ? "Due today" : (a.daysLeft ?? 0).countText("day") + " left", .tight)
        case .late, .finalNotice: return (a.dueText, .bad)
        case .none, .building, .collected: return nil
        }
    }

    private func owed(_ s: BankTaxSummary) -> some View {
        let a: TaxAccount = s.account
        let hasBill: Bool = a.bill > 0
        return VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text(hasBill ? "Tax bill to pay" : "Tax so far").mbText(.body, color: MB.inkSoft)
            BankBigFigure(amount: hasBill ? a.bill : a.accrued, currency: s.currency)
            if let pill = pill(a) { MBStatusPill(text: pill.text, state: pill.state) }
            Text(caption(a)).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("bank-tax-due")
        .coachAnchor(.bankTax, enabled: active)
    }

    private func caption(_ a: TaxAccount) -> String {
        if a.state == .collected { return "The tax office took your last bill itself." }
        if a.bill > 0 { return a.isLate ? "The penalty and daily interest are included." : "Nothing is taken by itself. You pay it here." }
        return a.accrued > 0 ? "Becomes a bill on \(a.nextBillText), with 30 days to pay." : "Nothing to pay. The next bill comes on \(a.nextBillText)."
    }

    private func lateNotice(_ text: String, _ s: BankTaxSummary) -> some View {
        BankWarningCard(title: "Your tax is late", pill: s.account.dueText, text: text, identifier: "bank-tax-late")
    }

    @ViewBuilder private func billCard(_ s: BankTaxSummary) -> some View {
        let a: TaxAccount = s.account
        if a.bill > 0 {
            BankSection("On the bill") {
                MBRowStack {
                    line("Tax", a.billed, s)
                    if a.penalty > 0 { line("Late penalty", a.penalty, s) }
                    if a.interest > 0 { line("Interest", a.interest, s) }
                    if a.accrued > 0 { line("For the next bill", a.accrued, s, note: "Comes on " + a.nextBillText) }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("bank-tax-bill")
        }
    }

    private func line(_ title: String, _ amount: Double, _ s: BankTaxSummary, note: String? = nil) -> some View {
        MBRow(title: title, subtitle: note) { MBMoney(amount: amount, currency: s.currency, role: .rowFigure, kind: .cost) }
    }

    @ViewBuilder private func payButtons(_ s: BankTaxSummary) -> some View {
        let a: TaxAccount = s.account
        if a.bill > 0 {
            VStack(spacing: MB.Space.s) {
                MBConfirmButton(title: "Pay " + s.currency.compact(a.bill), doneTitle: "Paid", tone: .gold, identifier: "bank-tax-pay", action: { pay(a.bill) })
                    .disabled(s.accountBalance < a.bill)
                if s.accountBalance < a.bill { Text("Your account holds \(s.currency.compact(max(0, s.accountBalance))). You can pay part of it now.").mbText(.caption, color: MB.loss) }
                partButton("Pay part")
            }
        } else if a.accrued > 0 {
            partButton("Pay early")
        }
    }

    private func partButton(_ title: String) -> some View {
        Button(title) { paying = .part }
            .buttonStyle(MBSecondaryButtonStyle(size: .regular))
            .accessibilityIdentifier("bank-tax-pay-part")
    }

    private func paidCard(_ s: BankTaxSummary) -> some View {
        let total: Double = s.account.paidThisYear + s.account.owed
        return BankSection(title: "Paid this year", trailing: {
            Text("\(s.currency.compact(s.account.paidThisYear)) of \(s.currency.compact(total))").mbText(.caption, color: MB.inkSoft)
        }) {
            MBProgressBar(fraction: total > 0 ? max(0, min(1, s.account.paidThisYear / total)) : 0)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("bank-tax-paid")
    }

    private func figuresCard(_ s: BankTaxSummary) -> some View {
        let cur: Currency = s.currency
        return MBFigureGrid(items: [
            MBFigureItem(label: "Profit this year", value: cur.change(s.profit, compact: true), tint: MB.change(s.profit)),
            MBFigureItem(label: "Salary this year", value: cur.compact(s.salary)),
            MBFigureItem(label: "Tax on profit", value: s.rateText),
            MBFigureItem(label: "Losses carried over", value: cur.compact(s.lossCarriedOver), note: s.lossUsed > 0 ? cur.compact(s.lossUsed) + " used this year" : ""),
        ])
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("bank-tax-figures")
    }

    private func townCard(_ s: BankTaxSummary) -> some View {
        BankSection(title: "Town tax on small shops", trailing: {
            Text("\(s.currency.compact(s.town.thisYear)) this year").mbText(.caption, color: MB.inkSoft)
        }) {
            MBRowStack {
                ForEach(s.town.rows) { (r: TownShopTaxRead.Row) in
                    MBRow(title: r.shop, subtitle: "\(r.town), of its profit") { Text(Figures.percent(Double(r.permille) / 1000, decimals: 1)).mbText(.rowFigure) }
                }
            }
            Text("Added to your tax bill. Nothing is taken until you pay it here.").mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("bank-tax-town")
    }

    private func linesCard(_ s: BankTaxSummary) -> some View {
        BankSection("What makes it up") {
            MBRowStack {
                ForEach(s.lines) { (l: TaxLine) in
                    MBRow(title: l.title, subtitle: l.rule, leading: { MBIconWell(icon: .document) },
                          trailing: { MBMoney(amount: l.amount, currency: s.currency, role: .rowFigure, kind: .cost) })
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("bank-tax-lines")
    }
}

private struct BankTaxPayPage: View {
    @Environment(GameStore.self) var store
    var choices: (BankTaxSummary) -> [BankPartChoice]
    var onPay: (Double) -> Void

    var body: some View {
        MBTaskPage(title: "Pay tax") {
            if let s = store.summary("bank.tax", { (e: GameEngine) -> BankTaxSummary in BankTaxSummary.make(e) }) {
                BankPartPay(choices: choices(s), total: s.account.owed, accountBalance: s.accountBalance, currency: s.currency, verb: "Pay",
                            fieldIdentifier: "bank-tax-amount", onPay: onPay)
            }
        }
    }
}
