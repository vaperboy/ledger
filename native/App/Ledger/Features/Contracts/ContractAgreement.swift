import SwiftUI
import GameCore
import Countries
import Finance
import Simulation

struct ContractPayExtra: Equatable, Sendable {
    var lower: Double
    var upper: Double
    var step: Double
    var daily: Double
    var remaining: Double
    var daysLeft: Int

    var range: ClosedRange<Double> { lower...max(upper, lower) }
    var start: Double { clamped(daily * 10) }

    func clamped(_ value: Double) -> Double { min(max(value.rounded(.up), lower), max(upper, lower)) }

    func daysAfter(_ amount: Double) -> Int {
        guard daily > 0 else { return daysLeft }
        return Int((max(0, remaining - amount) / daily).rounded(.up))
    }

    func finishes(_ amount: Double) -> String {
        let after: Int = daysAfter(amount)
        if after == 0 { return "Pays the contract off today." }
        return "Finishes in \(after) days instead of \(daysLeft)."
    }

    static func extra(daily: Double, remaining: Double, daysLeft: Int) -> ContractPayExtra {
        ContractPayExtra(lower: min(daily, remaining), upper: remaining, step: max(daily, 1), daily: daily, remaining: remaining, daysLeft: daysLeft)
    }

    static func part(owed: Double, daily: Double, remaining: Double, daysLeft: Int) -> ContractPayExtra {
        ContractPayExtra(lower: min(1, owed), upper: owed, step: 1, daily: daily, remaining: remaining, daysLeft: daysLeft)
    }

    static func daily(minimum: Double, remaining: Double, current: Double, daysLeft: Int) -> ContractPayExtra {
        ContractPayExtra(lower: minimum, upper: max(minimum, remaining), step: 1, daily: current, remaining: remaining, daysLeft: daysLeft)
    }
}

struct ContractAgreementSummary: ScreenSummary {
    var found = false
    var title = ""
    var subtitle = ""
    var isMortgage = false
    var isLate = false
    var isSettled = false
    var headCaption = ""
    var headAmount = ""
    var headNote = ""
    var headTone = "good"
    var share = 0.0
    var tiles: [ContractRowLine] = []
    var lateRows: [ContractRowLine] = []
    var frozen: [String] = []
    var keeps = ""
    var afterRows: [ContractRowLine] = []
    var facts: [ContractRowLine] = []
    var signature = ""
    var owed = 0.0
    var cash = 0.0
    var payoff = 0.0
    var daily = 0.0
    var minimum = 0.0
    var remaining = 0.0
    var daysLeft = 0

    var extra: ContractPayExtra { .extra(daily: daily, remaining: remaining, daysLeft: daysLeft) }
    var part: ContractPayExtra { .part(owed: owed, daily: daily, remaining: remaining, daysLeft: daysLeft) }
    var change: ContractPayExtra { .daily(minimum: minimum, remaining: remaining, current: daily, daysLeft: daysLeft) }
    var canCatchUp: Bool { owed > 0 && cash >= owed }
    var canPayInFull: Bool { !isSettled && cash >= payoff }
    func canPay(_ amount: Double) -> Bool { amount > 0 && cash >= amount }

    static func kindTitle(_ subject: ContractSubject, mortgage: Bool) -> String {
        if mortgage { return "Mortgage" }
        switch subject {
        case .plot: return "Land contract"
        case .construction: return "Building contract"
        case .premises: return "Premises contract"
        case .franchiseSite: return "Franchise contract"
        case .expansion: return "Expansion contract"
        }
    }

    static func noun(_ subject: ContractSubject) -> String {
        switch subject {
        case .plot: return "plot"
        case .construction: return "site"
        case .premises: return "premises"
        case .franchiseSite, .expansion: return "business"
        }
    }

    private static func place(_ e: GameEngine, _ record: PaymentContract?) -> String? {
        for ref in record?.assets ?? [] {
            if ref.kind == .plot, let land = e.buildPlot(ref.id) { return "\(land.district) district, \(land.cityName)" }
            if ref.kind == .building, let held = e.buildBuilding(ref.id) { return "\(held.district) district, \(held.cityName)" }
        }
        return nil
    }

    static func make(_ e: GameEngine, contractID: Int) -> ContractAgreementSummary {
        var s = ContractAgreementSummary()
        guard let status = e.contractStatus(contractID) else { return s }
        let cur: Currency = e.homeCurrency
        let record: PaymentContract? = status.financing == .sellerContract ? e.state.paymentContract(contractID) : nil
        let owed: Double = status.overdue + status.lateFees
        s.found = true
        s.isMortgage = status.financing == .bankMortgage
        s.title = kindTitle(status.subject, mortgage: s.isMortgage)
        s.subtitle = place(e, record) ?? status.title
        s.isLate = status.state == .late
        s.isSettled = status.state == .settled
        s.share = status.percentPaid / 100
        s.owed = owed
        s.cash = e.state.cash
        s.payoff = status.payoff
        s.daily = status.dailyPayment
        s.minimum = status.minimumDaily
        s.remaining = status.remaining
        s.daysLeft = status.daysLeft
        s.signature = e.state.contractSignature(contractID) ?? ""
        if s.isLate {
            let days: Int = max(1, e.state.contractDay - (record?.missedSince ?? e.state.contractDay))
            s.headCaption = "Late by \(days) \(days == 1 ? "day" : "days")"
            s.headAmount = cur.amount(owed)
            s.headNote = "to catch up"
            s.headTone = "bad"
            s.lateRows = [ContractRowLine("Missed payments", cur.amount(status.overdue)), ContractRowLine("Late fee", cur.amount(status.lateFees), warns: true)]
            let noun: String = noun(status.subject)
            s.frozen = ["You cannot build on or upgrade this \(noun).", "You cannot sell it or rent it out.", "You cannot sign another contract.", "Your credit score is dropping."]
            s.keeps = "The \(noun) stays yours."
            s.afterRows = [ContractRowLine("Left to pay after this", cur.amount(max(0, status.remaining - status.overdue))), ContractRowLine("Your cash", cur.amount(e.state.cash))]
        } else {
            s.headCaption = "Left to pay"
            s.headAmount = cur.amount(status.remaining)
            s.headNote = s.isSettled ? "Paid off" : owed > 0 ? "\(cur.amount(owed)) overdue" : "On time"
            s.headTone = owed > 0 ? "warn" : "good"
            let each: ContractRowLine = s.isMortgage
                ? ContractRowLine("Each month", cur.amount(e.state.loans.first { $0.id == contractID }?.monthlyPayment ?? 0))
                : ContractRowLine("Each day", cur.amount(status.dailyPayment))
            s.tiles = [ContractRowLine("Days left", "\(status.daysLeft)"), ContractRowLine("Paid", cur.amount(status.paid)), each]
        }
        s.facts = [
            ContractRowLine("Signed", "Day \(status.startDay + 1)"),
            ContractRowLine("Contract price", cur.amount(status.contractPrice)),
            ContractRowLine("Deposit", cur.amount(status.deposit)),
            ContractRowLine("Seller", status.sellerName),
        ]
        return s
    }
}

private enum ContractPaymentSheet: String, Identifiable {
    case daily, part, loan
    var id: String { rawValue }
    var title: String {
        switch self {
        case .daily: return "Change daily amount"
        case .part: return "Pay part of it"
        case .loan: return "Loan"
        }
    }
}

struct ContractAgreementScreen: View {
    @Environment(\.mbPalette) private var palette
    let contractID: Int

    @Environment(GameStore.self) private var store
    @State private var extra: Double = 0
    @State private var sheet: ContractPaymentSheet?
    @State private var pending: PendingAction?

    var body: some View {
        let id: Int = contractID
        let s: ContractAgreementSummary = store.summary("contract.\(id)") { (e: GameEngine) -> ContractAgreementSummary in
            ContractAgreementSummary.make(e, contractID: id)
        } ?? ContractAgreementSummary()
        MBScroll(lazy: false) {
            if s.found {
                content(s)
            } else {
                MBEmptyState.nothingYet(title: "This contract is paid off and closed.")
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { if s.found && s.isLate { lateFooter(s) } }
        .mbScreen(title: s.found ? s.title : "Contract", subtitle: s.subtitle)
        .mbConfirm($pending)
        .mbSheet(item: $sheet, title: { (c: ContractPaymentSheet) -> String in c.title }, detent: .full) { (c: ContractPaymentSheet) in
            switch c {
            case .daily: ContractAmountSheet(contractID: id, limits: s.change, mode: .daily)
            case .part: ContractAmountSheet(contractID: id, limits: s.part, mode: .part)
            case .loan: LoanDetailSheet(loanID: id)
            }
        }
    }

    @ViewBuilder private func content(_ s: ContractAgreementSummary) -> some View {
        head(s)
        if s.isLate {
            ContractCard {
                Text("Frozen until you catch up").mbText(.cardTitle)
                ForEach(s.frozen, id: \.self) { (line: String) in
                    Text(line).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                }
                Text(s.keeps).mbText(.bodyStrong)
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("contract-frozen")
            ContractCard {
                ForEach(s.afterRows) { (l: ContractRowLine) in ContractLine(line: l) }
            }
        } else {
            if s.isMortgage {
                Button("Pay or pay off") { sheet = .loan }
                    .buttonStyle(MBSecondaryButtonStyle(size: .large))
                    .accessibilityIdentifier("contract-loan")
            } else if !s.isSettled {
                payCard(s)
            }
            ContractCard {
                Text("Contract").mbText(.cardTitle)
                ForEach(s.facts) { (l: ContractRowLine) in ContractLine(line: l) }
                if !s.signature.isEmpty {
                    MBSignatureBox(ink: SignatureInk(encoded: s.signature), height: MB.Space.xxl * 2)
                        .padding(MB.Space.xs)
                        .background(RoundedRectangle(cornerRadius: MB.Radius.control, style: .continuous).fill(MB.paper))
                        .mbPaperInk()
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("Your signature")
                        .accessibilityIdentifier("contract-signature")
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("contract-facts")
        }
    }

    private func head(_ s: ContractAgreementSummary) -> some View {
        ContractCard {
            HStack(spacing: MB.Space.m) {
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(s.headCaption).mbText(s.isLate ? .bodyStrong : .caption, color: s.isLate ? MB.loss : MB.inkSoft)
                    Text(s.headAmount).mbText(.displayFigure, color: MB.inkBright).lineLimit(1).minimumScaleFactor(0.6)
                    Text(s.headNote).mbText(.bodyStrong, color: s.isLate ? MB.inkSoft : MB.tone(s.headTone))
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("contract-status")
                Spacer(minLength: MB.Space.s)
                MBRingGauge(value: s.share, label: "Paid", tone: s.isLate ? .loss : .brass, size: .s96,
                            centre: Figures.percent(s.share, decimals: 0))
            }
            MBHairline()
            if s.isLate {
                ForEach(s.lateRows) { (l: ContractRowLine) in ContractLine(line: l) }
            } else {
                ContractTiles(figures: s.tiles)
            }
        }
    }

    private func payCard(_ s: ContractAgreementSummary) -> some View {
        let limits: ContractPayExtra = s.extra
        let amount: Double = extra > 0 ? limits.clamped(extra) : limits.start
        let cur: Currency? = store.engine?.homeCurrency
        let text: String = cur?.amount(amount) ?? ""
        return ContractCard {
            Text("Pay extra").mbText(.cardTitle)
            Text(text).mbText(.displayFigure, color: MB.inkBright).frame(maxWidth: .infinity)
            MBSlider(value: Binding(get: { amount }, set: { extra = $0 }), range: limits.range, step: limits.step, label: "Pay extra")
                .accessibilityIdentifier("contract-extra-slider")
            HStack {
                Text(cur?.amount(limits.lower) ?? "").mbText(.caption, color: MB.inkSoft)
                Spacer()
                Text(cur?.amount(limits.upper) ?? "").mbText(.caption, color: MB.inkSoft)
            }
            Text(limits.finishes(amount)).mbText(.body, color: MB.inkSoft).frame(maxWidth: .infinity)
                .accessibilityIdentifier("contract-finishes")
            if !s.canPay(amount) {
                Text(ContractRefusal.notEnoughCash.message).mbText(.caption, color: MB.caution).frame(maxWidth: .infinity)
            }
            Button("Pay \(text)") { pay(amount) }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .disabled(!s.canPay(amount))
                .accessibilityIdentifier("contract-pay-extra")
            HStack(spacing: MB.Space.s) {
                Button("Change daily") { sheet = .daily }
                    .accessibilityLabel("Change daily amount")
                    .buttonStyle(MBSecondaryButtonStyle(size: .large))
                    .accessibilityIdentifier("contract-change-daily")
                Button("Pay in full") { askInFull(s) }
                    .buttonStyle(MBSecondaryButtonStyle(size: .large))
                    .disabled(!s.canPayInFull)
                    .accessibilityIdentifier("contract-pay-full")
            }
        }
    }

    private func lateFooter(_ s: ContractAgreementSummary) -> some View {
        let text: String = store.engine?.homeCurrency.amount(s.owed) ?? ""
        return VStack(spacing: MB.Space.s) {
            if !s.canCatchUp {
                Text(ContractRefusal.notEnoughCash.message).mbText(.caption, color: MB.caution)
            }
            Button("Pay \(text) and unfreeze") { pay(s.owed) }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .disabled(!s.canCatchUp)
                .accessibilityIdentifier("contract-unfreeze")
            Button("Pay part of it") { sheet = .part }
                .buttonStyle(MBSecondaryButtonStyle(size: .large))
                .accessibilityIdentifier("contract-pay-part")
        }
        .padding(.horizontal, MB.Space.page)
        .padding(.vertical, MB.Space.s)
        .frame(maxWidth: .infinity)
        .background { (palette.isPhone ? MB.phoneGroundSecond : MB.groundDeep).ignoresSafeArea(edges: .bottom) }
    }

    private func pay(_ amount: Double) {
        let id: Int = contractID
        let result: Result<Double, ContractRefusal>? = store.act { (e: inout GameEngine) -> Result<Double, ContractRefusal> in e.payContract(id, amount: amount) }
        report(result)
        extra = 0
    }

    private func askInFull(_ s: ContractAgreementSummary) {
        let id: Int = contractID
        guard let cur = store.engine?.homeCurrency else { return }
        pending = PendingAction(title: "Pay in full", message: "Pay \(cur.amount(s.payoff)) now and the contract is finished.",
                                button: "Pay \(cur.amount(s.payoff))", alwaysAsk: true, amount: s.payoff, currency: cur) {
            report(store.act { (e: inout GameEngine) -> Result<Double, ContractRefusal> in e.payContractInFull(id) })
        }
    }

    private func report(_ result: Result<Double, ContractRefusal>?) {
        switch result {
        case .success(let paid)?:
            MBHaptics.play(.moneyOut(.m))
            store.show("Paid \(store.engine?.homeCurrency.amount(paid) ?? "").", tone: "good")
        case .failure(let why)?:
            MBHaptics.play(.refuse)
            store.show(why.message, tone: "warn")
        case nil:
            break
        }
    }
}

private struct ContractAmountSheet: View {
    enum Mode { case daily, part }

    let contractID: Int
    let limits: ContractPayExtra
    let mode: Mode

    @Environment(GameStore.self) private var store
    @Environment(\.popupClose) private var popupClose
    @State private var value: Double = 0

    var body: some View {
        let amount: Double = value > 0 ? limits.clamped(value) : limits.clamped(mode == .daily ? limits.daily : limits.upper)
        let cur: Currency? = store.engine?.homeCurrency
        let text: String = cur?.amount(amount) ?? ""
        let cash: Double = store.engine?.state.cash ?? 0
        VStack(spacing: MB.Space.m) {
            Text(text).mbText(.displayFigure, color: MB.inkBright)
            MBSlider(value: Binding(get: { amount }, set: { value = $0 }), range: limits.range, step: limits.step,
                     label: mode == .daily ? "Daily amount" : "Amount to pay")
            HStack {
                Text(cur?.amount(limits.lower) ?? "").mbText(.caption, color: MB.inkSoft)
                Spacer()
                Text(cur?.amount(limits.upper) ?? "").mbText(.caption, color: MB.inkSoft)
            }
            if mode == .daily, amount > 0 {
                Text("Finishes in \(Int((limits.remaining / amount).rounded(.up))) days.").mbText(.body, color: MB.inkSoft)
            } else if cash < amount {
                Text(ContractRefusal.notEnoughCash.message).mbText(.caption, color: MB.caution)
            }
            Button(mode == .daily ? "Set \(text) a day" : "Pay \(text)") { apply(amount) }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .disabled(mode == .part && cash < amount)
                .accessibilityIdentifier("contract-amount-apply")
        }
        .padding(MB.Space.l)
    }

    private func apply(_ amount: Double) {
        let id: Int = contractID
        let chosen: Mode = mode
        let why: ContractRefusal? = store.act { (e: inout GameEngine) -> ContractRefusal? in
            if chosen == .daily { return e.setContractDailyPayment(id, amount: amount) }
            if case .failure(let refusal) = e.payContract(id, amount: amount) { return refusal }
            return nil
        } ?? nil
        if let why {
            MBHaptics.play(.refuse)
            store.show(why.message, tone: "warn")
        } else {
            MBHaptics.play(.sealThud)
            store.show(chosen == .daily ? "The daily amount is changed." : "Paid.", tone: "good")
            popupClose?()
        }
    }
}
