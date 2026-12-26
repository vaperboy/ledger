import SwiftUI
import GameCore
import Countries
import Finance
import Businesses
import Simulation

enum LoanSheetStep { case overview, instalment, payPart, payOff, paid }

enum LoanOpenPart { case details, plan }

struct LoanDetailSummary: ScreenSummary {
    let name: String
    let kind: String
    let balance: Double
    let principal: Double
    let repaid: Double
    let rateText: String
    let yearlyRate: Double
    let termMonths: Int
    let monthsLeft: Int
    let instalment: Double
    let toLoan: Double
    let toInterest: Double
    let thisMonthSettled: Bool
    let nextInstalmentText: String
    let lender: String
    let borrowerName: String
    let arrangementFee: Double
    let boughtName: String?
    let usedAt: String?
    let securedKind: AssetKind?
    let currency: Currency
    let accountBalance: Double
    let thisMonth: String

    var title: String { LoanWords.title(name: name, bought: boughtName) }

    var sentence: String? { LoanWords.sentence(kind: kind, name: name, bought: boughtName, usedAt: usedAt, secured: securedKind) }

    var isShortForInstalment: Bool { accountBalance < instalment.rounded() }

    var paidBackAfterInstalment: Double { principal > 0 ? max(0, min(1, 1 - (balance - toLoan) / principal)) : 0 }

    func monthly(afterPaying amount: Double) -> Double? {
        let left: Double = balance - amount
        guard kind != "start", amount > 0, left >= 1, monthsLeft > 0 else { return nil }
        return max(Loans.annuity(principal: left, yearlyRate: yearlyRate, months: Double(monthsLeft)), left * yearlyRate / 12 * 1.02)
    }

    private struct Box: ScreenSummary {
        let value: LoanDetailSummary?
    }

    @MainActor static func make(_ store: GameStore, _ loanID: Int) -> LoanDetailSummary? {
        store.summary("bank.loan.\(loanID)", { (e: GameEngine) -> Box in Box(value: build(e, loanID)) })?.value
    }

    static func build(_ e: GameEngine, _ loanID: Int) -> LoanDetailSummary? {
        guard let rec = e.loanRecords().first(where: { $0.id == loanID }) else { return nil }
        return LoanDetailSummary(
            name: rec.name, kind: rec.kind, balance: rec.balance, principal: rec.principal,
            repaid: rec.principal > 0 ? max(0, min(1, 1 - rec.balance / rec.principal)) : 0,
            rateText: Figures.percent(rec.yearlyRate, decimals: 1) + " a year",
            yearlyRate: rec.yearlyRate, termMonths: rec.termMonths, monthsLeft: rec.monthsLeft,
            instalment: rec.instalment, toLoan: rec.toLoan, toInterest: rec.toInterest, thisMonthSettled: rec.thisMonthSettled,
            nextInstalmentText: rec.nextInstalmentText, lender: rec.lender, borrowerName: rec.borrowerName, arrangementFee: rec.arrangementFee,
            boughtName: rec.boughtName, usedAt: rec.usedAt, securedKind: rec.security?.kind, currency: e.homeCurrency, accountBalance: e.state.cash,
            thisMonth: GameCalendar.monthNames[GameCalendar.date(week: e.state.week, dayOffset: e.state.day).month])
    }
}

enum LoanWords {
    static func title(name: String, bought: String?) -> String {
        if let bought, !bought.isEmpty { return bought + " loan" }
        return name.hasPrefix("Tax loan") ? "Tax loan" : name
    }

    static func sentence(kind: String, name: String, bought: String?, usedAt: String?, secured: AssetKind?) -> String? {
        if let bought, !bought.isEmpty {
            return "The bank lent you this to buy the \(bought.lowercased())" + (usedAt.map { " at \($0)." } ?? ".")
        }
        if name.hasPrefix("Tax loan") { return "The bank lent you this to pay your tax." }
        switch kind {
        case "start": return "The bank lent you this to start your first business."
        case "lomb": return "If you cannot pay, the bank can sell pieces from your collection."
        case "secured":
            let thing: String
            switch secured {
            case .building?: thing = "your building"
            case .plot?: thing = "your land"
            case .vehicle?: thing = "your vehicle"
            case .equipment?: thing = "your machine"
            default: thing = "what secures it"
            }
            return "If you cannot pay, the bank can sell \(thing)."
        default: return nil
        }
    }

    static func number(_ row: Int, term: Int, monthsLeft: Int) -> String {
        "\(max(0, term - monthsLeft) + row) of \(term)"
    }
}

struct LoanRing: View {
    var value: Double
    var next: Double = 0
    var bought: String?

    private var picture: ArtSource? {
        if let bought, !bought.isEmpty, let own = ArtAsset.source(ArtAsset.equipment(bought.lowercased())) { return own }
        return ArtAsset.source("trade.bank")
    }

    var body: some View {
        ZStack {
            ArtImage(source: picture, size: CGSize(width: 108, height: 108), shape: .round) {
                MBIconWell(icon: .bank)
            }
            .clipShape(Circle())
            Circle().stroke(MB.hair, lineWidth: 8).frame(width: 128, height: 128)
            Circle().trim(from: 0, to: max(0, min(1, next)))
                .stroke(MB.gain, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .frame(width: 128, height: 128)
            Circle().trim(from: 0, to: max(0, min(1, value)))
                .stroke(MB.brassHi, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .frame(width: 128, height: 128)
        }
        .frame(width: 136, height: 136)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Figures.percent(value, decimals: 0) + " paid back")
    }
}

struct LoanDetailSheet: View {
    @Environment(GameStore.self) var store
    @Environment(\.dismiss) private var systemDismiss
    @Environment(\.popupClose) private var popupClose
    var loanID: Int

    @State private var step: LoanSheetStep = .overview
    @State private var opened: LoanOpenPart?
    @State private var shown: LoanDetailSummary?
    @State private var rows: [LoanScheduleRow] = []
    @State private var chosen: Double = 0
    @State private var typed = ""
    @State private var picked = ""
    @State private var monthsEarly = 0
    @State private var sealed = false

    private func close() { if let popupClose { popupClose() } else { systemDismiss() } }

    private func go(_ next: LoanSheetStep) {
        chosen = 0
        typed = ""
        picked = ""
        withAnimation(MBMotion.enter) { step = next }
    }

    private var stepsBack: Bool { step != .overview && step != .paid }

    var body: some View {
        let live: LoanDetailSummary? = LoanDetailSummary.make(store, loanID)
        Group {
            if let s = live ?? shown {
                if step == .paid {
                    paidPage(s)
                } else if live != nil {
                    page(s)
                } else {
                    gone
                }
            } else {
                gone
            }
        }
        .mbScreen(title: heading(live ?? shown), subtitle: subheading(live ?? shown), accent: PhoneApp.bank.mbAccent, showsBack: true)
        .mbBack(stepsBack ? { go(.overview) } : nil)
        .swipeBackEnabled(canStep: { stepsBack }, step: { go(.overview) })
        .onAppear {
            shown = live
            rows = store.engine?.loanSchedule(loanID: loanID) ?? []
        }
        .onChange(of: live) { _, new in
            if let new {
                shown = new
                rows = store.engine?.loanSchedule(loanID: loanID) ?? []
            }
        }
    }

    private var gone: some View {
        MBEmptyState.nothingYet(title: "This loan is paid off.", action: nil)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func heading(_ s: LoanDetailSummary?) -> String {
        switch step {
        case .overview, .paid: return s?.title ?? "Loan"
        case .instalment: return "Pay this month"
        case .payPart: return "Pay back part"
        case .payOff: return "Pay off early"
        }
    }

    private func subheading(_ s: LoanDetailSummary?) -> String {
        guard let s else { return "" }
        switch step {
        case .overview: return opened == nil ? "" : s.currency.amount(s.balance) + " left"
        case .paid: return ""
        case .instalment, .payPart, .payOff: return s.title
        }
    }

    @ViewBuilder private func page(_ s: LoanDetailSummary) -> some View {
        BankPage(active: true) {
            hero(s)
        } sheet: {
            switch step {
            case .overview, .paid: overview(s)
            case .instalment: instalmentStep(s)
            case .payPart: payPartStep(s)
            case .payOff: payOffStep(s)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { footer(s) }
        .preference(key: MBBarBackingKey.self, value: MBAppLook.bankSheet.ground)
    }

    @ViewBuilder private func hero(_ s: LoanDetailSummary) -> some View {
        VStack(spacing: MB.Space.s) {
            switch step {
            case .overview, .paid:
                if opened == nil {
                    Text("You still owe").mbText(.caption, color: MB.inkSoft)
                    BankBigFigure(amount: s.balance, currency: s.currency)
                    Text(s.principal > s.balance + 0.5 ? "of the \(s.currency.amount(s.principal)) you borrowed" : "all the money you borrowed")
                        .mbText(.caption, color: MB.inkSoft)
                        .multilineTextAlignment(.center)
                    LoanRing(value: s.repaid, bought: s.boughtName)
                    MBStatusPill(text: Figures.percent(s.repaid, decimals: 0) + " paid back", state: .live)
                }
            case .instalment:
                let short: Bool = s.isShortForInstalment
                LoanRing(value: s.repaid, next: short ? 0 : s.paidBackAfterInstalment, bought: s.boughtName)
                MBStatusPill(text: Figures.percent(short ? s.repaid : s.paidBackAfterInstalment, decimals: 0) + (short ? " paid back" : " after this"), state: .live)
            case .payPart:
                let after: Double = s.principal > 0 ? max(0, min(1, 1 - (s.balance - min(chosen, s.balance)) / s.principal)) : 0
                let able: Bool = chosen > 0 && s.accountBalance >= pays(s)
                LoanRing(value: s.repaid, next: able ? after : 0, bought: s.boughtName)
                MBStatusPill(text: Figures.percent(able ? after : s.repaid, decimals: 0) + (able ? " after this" : " paid back"), state: .live)
            case .payOff:
                let able: Bool = s.accountBalance >= total(s)
                LoanRing(value: s.repaid, next: able ? 1 : 0, bought: s.boughtName)
                MBStatusPill(text: able ? "100% after this" : Figures.percent(s.repaid, decimals: 0) + " paid back", state: .live)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func fact(_ title: String, _ value: String, color: Color = MB.ink) -> some View {
        MBRow(title: title) { Text(value).mbText(.rowFigure, color: color) }
            .frame(minHeight: BankMetrics.rowHeight)
    }

    private func overview(_ s: LoanDetailSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            MBFigureGrid(items: [
                MBFigureItem(label: "each month", value: s.currency.amount(s.instalment)),
                MBFigureItem(label: "next payment", value: s.nextInstalmentText),
                MBFigureItem(label: "left to go", value: s.monthsLeft.countText("month"))
            ])
            if let sentence = s.sentence {
                Text(sentence).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
            VStack(spacing: 0) {
                disclosure("Details", "Interest " + s.rateText + ", fee, who lent it", part: .details, identifier: "loan-details")
                if opened == .details { details(s) }
                MBHairline()
                disclosure("Payment plan", rows.last.map { (r: LoanScheduleRow) -> String in "\(s.monthsLeft.countText("payment")), the last on \(r.dateText)" } ?? s.monthsLeft.countText("payment"), part: .plan, identifier: "loan-schedule")
                if opened == .plan { plan(s) }
            }
        }
    }

    private func disclosure(_ title: String, _ value: String, part: LoanOpenPart, identifier: String) -> some View {
        Button {
            withAnimation(MBMotion.enter) { opened = opened == part ? nil : part }
        } label: {
            MBRow(title: title, subtitle: opened == part ? nil : value) {
                HStack(spacing: MB.Space.s) {
                    MBIconView(.chevron, size: MB.Icon.s, color: MB.inkSoft)
                        .rotationEffect(.degrees(opened == part ? 90 : 0))
                }
            }
            .frame(minHeight: BankMetrics.rowHeight)
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityIdentifier(identifier)
    }

    private func details(_ s: LoanDetailSummary) -> some View {
        VStack(spacing: 0) {
            fact("Interest", s.rateText)
            fact("Time to pay it back", "\(s.termMonths.countText("month")), \(s.monthsLeft) left")
            MBRow(title: "Each month", subtitle: s.thisMonthSettled ? nil : "\(s.thisMonth) is not paid yet") {
                Text(s.currency.amount(s.instalment)).mbText(.rowFigure, color: MB.ink)
            }
            .frame(minHeight: BankMetrics.rowHeight)
            fact("Next payment", s.nextInstalmentText)
            fact("Money lent by", s.lender)
            fact("Borrowed by", s.borrowerName)
            fact("Money went to", "Your account")
            if s.arrangementFee > 0.5 { fact("Bank's start-up fee, already paid", s.currency.amount(s.arrangementFee)) }
        }
    }

    private func plan(_ s: LoanDetailSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            if let last = rows.last {
                Text("\(rows.count.countText("payment")), the last on \(last.dateText)").mbText(.caption, color: MB.inkSoft)
                Text("Interest is part of every payment. If the bank's interest changes, the amounts change too.")
                    .mbText(.caption, color: MB.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
                planLine("Date", "You pay", "Left after", color: MB.inkSoft, role: .caption)
                LazyVStack(spacing: MB.Space.s) {
                    ForEach(rows) { (r: LoanScheduleRow) in
                        planLine(r.dateText, s.currency.amount(r.payment), s.currency.amount(r.balance), color: MB.ink, role: .body)
                    }
                }
            } else {
                MBEmptyState.nothingYet(title: "Nothing is left to schedule.", action: nil)
            }
        }
    }

    private func planLine(_ date: String, _ pay: String, _ left: String, color: Color, role: MBTextRole) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
            Text(date).mbText(role, color: color).frame(maxWidth: .infinity, alignment: .leading)
            Text(pay).mbText(role, color: color).lineLimit(1).minimumScaleFactor(0.6).frame(maxWidth: .infinity, alignment: .trailing)
            Text(left).mbText(role, color: color).lineLimit(1).minimumScaleFactor(0.6).frame(maxWidth: .infinity, alignment: .trailing)
        }
        .accessibilityElement(children: .combine)
    }

    private func footer(_ s: LoanDetailSummary) -> some View {
        VStack(spacing: MB.Space.s) {
            switch step {
            case .overview, .paid: overviewButtons(s)
            case .instalment: instalmentButtons(s)
            case .payPart: partButtons(s)
            case .payOff: payOffButtons(s)
            }
        }
        .padding(.horizontal, MB.Space.page)
        .padding(.vertical, MB.Space.s)
        .frame(maxWidth: BankMetrics.readable)
        .frame(maxWidth: .infinity)
        .background(MBAppLook.bankSheet.ground)
        .mbPhoneStyle(.bankSheet)
    }

    @ViewBuilder private func overviewButtons(_ s: LoanDetailSummary) -> some View {
        if s.thisMonthSettled {
            Text("\u{2713} This month is paid. Next is \(s.nextInstalmentText).").mbText(.body, color: MB.gain)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            Button("Pay this month, " + s.currency.amount(s.instalment)) { go(.instalment) }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .accessibilityIdentifier("loan-pay-instalment")
        }
        HStack(spacing: MB.Space.s) {
            Button("Pay back part") { go(.payPart) }
                .buttonStyle(MBSecondaryButtonStyle(size: .large))
                .accessibilityIdentifier("loan-pay-part")
            Button("Pay off early") { go(.payOff) }
                .buttonStyle(MBSecondaryButtonStyle(size: .large))
                .accessibilityIdentifier("loan-payoff")
        }
    }

    private func instalmentStep(_ s: LoanDetailSummary) -> some View {
        let short: Bool = s.isShortForInstalment
        return VStack(alignment: .leading, spacing: MB.Space.l) {
            Text(short ? "You are \(s.currency.amount(s.instalment - s.accountBalance)) short" : "Pay \(s.thisMonth)'s \(s.currency.amount(s.instalment)) today?")
                .mbText(.cardTitle, color: MB.ink)
                .fixedSize(horizontal: false, vertical: true)
            VStack(spacing: 0) {
                fact("Goes to the loan", s.currency.amount(s.toLoan))
                fact("Interest to the bank", s.currency.amount(s.toInterest))
                fact("Left to pay after this", s.currency.amount(max(0, s.balance - s.toLoan)))
                fact("In your account", s.currency.amount(s.accountBalance), color: short ? MB.loss : MB.ink)
            }
            if short {
                Text("The bank takes the payment on \(s.nextInstalmentText). If the money is not there, your credit score drops: the bank trusts you less, and new loans cost more.")
                    .mbText(.body, color: MB.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    @ViewBuilder private func instalmentButtons(_ s: LoanDetailSummary) -> some View {
        if s.isShortForInstalment {
            Button("Ways to get money") { store.push(.moneyTrouble, here: true) }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .accessibilityIdentifier("loan-ways")
            note("You can pay here as soon as you have \(s.currency.amount(s.instalment)) in your account.")
        } else {
            MBConfirmButton(title: "Pay " + s.currency.amount(s.instalment), doneTitle: "Paid", tone: .gold,
                            identifier: "loan-pay-now", action: payInstalment).direct()
            note("It is not taken again on \(s.nextInstalmentText). The rest of the plan stays the same.")
        }
    }

    private func note(_ text: String) -> some View {
        Text(text).mbText(.caption, color: MB.inkSoft)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func payInstalment() {
        if BankPay.instalment(store, loanID: loanID) { go(.overview) }
    }

    private func total(_ s: LoanDetailSummary) -> Double {
        store.engine?.loanPayoffQuote(loanID: loanID)?.total ?? s.balance
    }

    private func pays(_ s: LoanDetailSummary) -> Double {
        chosen >= s.balance - 0.5 ? total(s) : chosen
    }

    private func payPartStep(_ s: LoanDetailSummary) -> some View {
        let pay: Double = pays(s)
        let short: Bool = chosen > 0 && s.accountBalance < pay
        let after: Double = max(0, s.balance - chosen)
        return VStack(alignment: .leading, spacing: MB.Space.l) {
            Text(short ? "You are \(s.currency.amount(pay - s.accountBalance)) short" : partTitle)
                .mbText(.cardTitle, color: MB.ink)
                .fixedSize(horizontal: false, vertical: true)
            WrapRow(spacing: MB.Space.s) {
                choice("month", "One month " + s.currency.amount(min(s.balance, s.instalment)), min(s.balance, s.instalment))
                choice("half", "Half " + s.currency.amount((s.balance / 2).rounded()), (s.balance / 2).rounded())
                choice("all", "All + interest " + s.currency.amount(total(s)), s.balance)
            }
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                Text(chosen > 0 ? "You pay now" : "Or type an amount").mbText(.caption, color: MB.inkSoft)
                MBField(text: $typed, prefix: s.currency.country.currencySymbol, message: nil, isAmount: true)
                    .accessibilityIdentifier("loan-part-amount")
                    .onChange(of: typed) { _, new in
                        if new != s.currency.fieldText(pays(s)) {
                            chosen = s.currency.typed(new, upTo: s.balance) ?? 0
                            picked = ""
                        }
                    }
            }
            if let next = s.monthly(afterPaying: chosen) {
                Text("After this you pay about \(s.currency.amount(next)) a month, not \(s.currency.amount(s.instalment)).")
                    .mbText(.body, color: MB.gain)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("loan-part-monthly")
            }
            VStack(spacing: 0) {
                fact("Left after", s.currency.amount(after))
                fact("In your account", s.currency.amount(s.accountBalance), color: short ? MB.loss : MB.ink)
            }
        }
    }

    private var partTitle: String {
        switch picked {
        case "month": return "You pay one month"
        case "half": return "You pay half of what is left"
        case "all": return "You pay it all, with interest"
        default: return "How much do you want to pay?"
        }
    }

    private func choice(_ id: String, _ title: String, _ amount: Double) -> some View {
        MBChip(title: title, isSelected: picked == id) {
            guard let s = shown else { return }
            chosen = amount
            typed = s.currency.fieldText(pays(s))
            picked = id
        }
        .accessibilityIdentifier("loan-part-" + id)
    }

    @ViewBuilder private func partButtons(_ s: LoanDetailSummary) -> some View {
        let pay: Double = pays(s)
        if chosen > 0 && s.accountBalance < pay {
            let can: Double = max(0, min(s.accountBalance.rounded(.down), s.balance - 1))
            Button("Choose " + s.currency.amount(can) + " instead") {
                chosen = can
                typed = s.currency.fieldText(can)
                picked = ""
            }
            .buttonStyle(MBPrimaryButtonStyle(size: .large))
            .disabled(can < 1)
            .accessibilityIdentifier("loan-part-instead")
            note("That is all the money in your account. You can also type a smaller amount.")
        } else if chosen > 0 {
            MBConfirmButton(title: "Pay back " + s.currency.amount(pay), doneTitle: "Paid", tone: .gold,
                            identifier: "loan-part-amount-pay", action: { repayPart(s) }).direct()
            note("You pay less interest when the loan is smaller.")
        } else {
            Button("Choose an amount") {}
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .disabled(true)
            note("You pay less interest when the loan is smaller.")
        }
    }

    private func repayPart(_ s: LoanDetailSummary) {
        let amount: Double = chosen
        let paid: Double = pays(s)
        let id: Int = loanID
        let full: Bool = amount >= s.balance - 0.5
        let left: Int = s.monthsLeft
        if store.act({ (g: inout GameEngine) -> Bool in g.repayLoan(id: id, amount: amount) }) == true {
            if full {
                finishPaidOff(left)
            } else {
                store.show("\(s.currency.amount(paid)) paid back.", tone: "good")
                go(.overview)
            }
        } else {
            store.show("Not enough money to pay that back.", tone: "warn")
        }
    }

    private func saving(_ s: LoanDetailSummary) -> Double {
        let accrued: Double = max(0, total(s) - s.balance)
        return max(0, rows.reduce(0) { $0 + $1.interest } - accrued)
    }

    private func payOffStep(_ s: LoanDetailSummary) -> some View {
        let all: Double = total(s)
        let short: Bool = s.accountBalance < all
        return VStack(alignment: .leading, spacing: MB.Space.l) {
            Text(short ? "You are \(s.currency.amount(all - s.accountBalance)) short" : "Pay it all and the loan is gone")
                .mbText(.cardTitle, color: MB.ink)
                .fixedSize(horizontal: false, vertical: true)
            VStack(spacing: 0) {
                fact("Left of the loan", s.currency.amount(s.balance))
                fact("Interest since the last month end", s.currency.amount(max(0, all - s.balance)))
                Rectangle().fill(MB.hairStrong).frame(height: 2)
                MBRow(title: "You pay today") { Text(s.currency.amount(all)).mbText(.pageTitle, color: MB.ink) }
                    .frame(minHeight: BankMetrics.rowHeight)
                fact("In your account", s.currency.amount(s.accountBalance), color: short ? MB.loss : MB.ink)
            }
            if !short && saving(s) >= 1 {
                Text("You save about \(s.currency.compact(saving(s))) in interest.").mbText(.body, color: MB.gain)
            }
        }
    }

    @ViewBuilder private func payOffButtons(_ s: LoanDetailSummary) -> some View {
        let all: Double = total(s)
        if s.accountBalance < all {
            Button("Pay back part") { go(.payPart) }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .accessibilityIdentifier("loan-payoff-part")
            note("You can pay it all off here as soon as you have \(s.currency.amount(all)) in your account.")
        } else {
            MBConfirmButton(title: "Pay off " + s.currency.amount(all), doneTitle: "Paid off", tone: .gold,
                            identifier: "loan-payoff-now", action: payOff).direct()
            note("There is no fee for paying early. The loan ends today.")
        }
    }

    private func payOff() {
        guard let s = shown else { return }
        let id: Int = loanID
        let left: Int = s.monthsLeft
        if store.act({ (g: inout GameEngine) -> Bool in g.payOffLoan(loanID: id) }) == true {
            finishPaidOff(left)
        } else {
            store.show("Not enough money to pay it off now.", tone: "warn")
        }
    }

    private func finishPaidOff(_ left: Int) {
        monthsEarly = left
        go(.paid)
        withAnimation(MBMotion.reward) { sealed = true }
    }

    private func paidPage(_ s: LoanDetailSummary) -> some View {
        BankPage(active: true) {
            ZStack(alignment: .bottomTrailing) {
                LoanRing(value: 1, bought: s.boughtName)
                    .scaleEffect(1.2)
                    .padding(MB.Space.l)
                MBSeal(text: "Paid").mbSealLand(sealed)
            }
            .frame(maxWidth: .infinity)
        } sheet: {
            VStack(spacing: MB.Space.m) {
                Text("This loan is paid off").mbText(.cardTitle, color: MB.ink)
                Text(s.boughtName.map { "The \($0.lowercased()) is all yours now." } ?? "You gave the bank back all \(s.currency.amount(s.principal)).")
                    .mbText(.body, color: MB.inkSoft)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                MBFigureGrid(items: [
                    MBFigureItem(label: "left to pay", value: s.currency.amount(0)),
                    MBFigureItem(label: "the last payment", value: GameCalendar.dateString(week: store.engine?.state.week ?? 0)),
                    MBFigureItem(label: "early", value: monthsEarly.countText("month"))
                ])
            }
            .frame(maxWidth: .infinity)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button("Done") { close() }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .accessibilityIdentifier("loan-done")
                .padding(.horizontal, MB.Space.page)
                .padding(.vertical, MB.Space.s)
                .background(MBAppLook.bankSheet.ground)
                .mbPhoneStyle(.bankSheet)
        }
    }
}

@MainActor
enum BankPay {
    @discardableResult
    static func instalment(_ store: GameStore, loanID: Int) -> Bool {
        guard let e = store.engine, let l = e.state.loans.first(where: { $0.id == loanID }) else {
            store.show("That loan is already paid off.", tone: "n")
            return false
        }
        let cur: Currency = e.homeCurrency
        let result: Banking.EarlyInstalment? = store.act({ (g: inout GameEngine) -> Banking.EarlyInstalment in g.payLoanInstalmentNow(loanID: loanID) })
        switch result {
        case .paid(let amount)?:
            store.show("\(cur.compact(amount)) paid on \(l.name). It is not taken again at month end.", tone: "good")
            return true
        case .alreadySettled?:
            store.show("This month's payment on \(l.name) is already made.", tone: "n")
        case .notEnoughMoney?:
            store.show("Not enough money to make that payment now.", tone: "warn")
        case .noLoan?:
            store.show("That loan is already paid off.", tone: "n")
        case nil:
            break
        }
        return false
    }
}
