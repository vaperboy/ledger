import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

struct CompanyFinanceBook: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var company: Company
    @State private var pending: PendingAction?

    var body: some View {
        let cur = engine.currency(for: company)
        if let b = engine.financeBook(companyID: company.id) {
            VStack(alignment: .leading, spacing: MB.Space.gutter) {
                if b.underRegulator { regulator(b) }
                switch b.kind {
                case .insurer: insurer(b, cur)
                case .bank: bank(b, cur)
                case .fund: fund(b, cur)
                }
            }
            .mbConfirm($pending)
        } else {
            Text("This company has no book of business to show yet.").mbText(.body, color: MB.inkSoft)
                .frame(maxWidth: .infinity, alignment: .leading)
                .mbCard()
        }
    }

    private func regulator(_ b: FinanceBook) -> some View {
        HStack(alignment: .top, spacing: MB.Space.m) {
            Capsule().fill(MB.caution).frame(width: 3)
            MBIconView(.gavel, size: MB.Icon.l, color: MB.caution)
            Text(b.kind == .insurer ? "The regulator restricts the company: solvency is too low, so new business is cut in half. Put capital into the company under Finances."
                                    : "The regulator warns about the capital ratio. Put equity into the company under Finances, or lend less.")
                .mbText(.body, color: MB.ink).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }

    private func tiles(_ items: [FigureTile]) -> some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: MB.Space.gutter), GridItem(.flexible(), spacing: MB.Space.gutter)], spacing: MB.Space.gutter) {
            ForEach(items) { (t: FigureTile) in t }
        }
    }

    private func insurer(_ b: FinanceBook, _ cur: Currency) -> some View {
        let products = engine.insuranceProducts(companyID: company.id)
        let sellers = engine.salespeople(companyID: company.id)
        return VStack(alignment: .leading, spacing: MB.Space.gutter) {
            tiles([
                FigureTile(label: "Policies", text: String(Int(saturating: b.policies.rounded()))),
                FigureTile(label: "Premiums a week", money: b.weeklyPremium, currency: cur, sub: cur.short(b.weeklyPremium * 52) + " a year"),
                FigureTile(label: "Claims vs premiums", text: NumberStyle.home.percent(b.lossRatio, decimals: 0), tint: b.lossRatio > 0.9 ? MB.loss : MB.inkBright, sub: "loss ratio"),
                FigureTile(label: "Solvency", text: b.solvency < 0.8 ? "Critical" : b.solvency < 1 ? "Too low" : b.solvency < 1.3 ? "Adequate" : "Comfortable", tint: b.solvency < 1 ? MB.loss : MB.inkBright, sub: "capital against claims"),
                FigureTile(label: "Storm claims", money: b.claimsPaidByStorms, currency: cur, sub: "so far"),
            ])
            VStack(alignment: .leading, spacing: 0) {
                Text("Products").mbText(.cardTitle, color: MB.ink)
                ForEach(products) { (p: ProductRow) in
                    MBRow(title: p.name,
                          subtitle: p.status + (p.isOffered ? " \u{00B7} verified sellers \(Int(saturating: p.verifiedSellers.rounded()))" : " \u{00B7} approval " + cur.short(p.approvalFee))) {
                        MBSwitch(isOn: Binding(get: { p.isOffered }, set: { _ in confirmToggle(p, cur) }), label: "Offered")
                    }
                }
                MBInfoLine("Each product needs approval, and each seller must be verified.", title: "How an insurer works",
                     full: "Each product needs the regulator's approval, and each salesperson must be verified before selling it. Big storms can hit many policies at once. Premiums minus claims is your profit. Your other companies can buy insurance here.")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
            VStack(alignment: .leading, spacing: 0) {
                Text("Salespeople").mbText(.cardTitle, color: MB.ink)
                if sellers.isEmpty {
                    Text("No salespeople yet. Hire agents under Team; each is verified per product before they sell it.").mbText(.body, color: MB.inkSoft)
                }
                ForEach(sellers, id: \.id) { s in
                    MBRow(title: s.name) {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: MB.Space.xs) {
                                ForEach(products.filter { $0.isOffered }) { p in
                                    MBChip(title: p.name + (s.verified[p.id] != nil ? " (verified or in progress)" : "")) { verify(s.id, p) }
                                }
                            }
                        }
                        .disabled(products.allSatisfy { !$0.isOffered })
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
        }
    }

    private func bank(_ b: FinanceBook, _ cur: Currency) -> some View {
        let under: Bool = b.capitalRatio < b.requiredRatio
        return VStack(alignment: .leading, spacing: MB.Space.gutter) {
            tiles([
                FigureTile(label: "Deposits", money: b.deposits, currency: cur, sub: "owed to savers"),
                FigureTile(label: "Loans to customers", money: b.loans, currency: cur),
                FigureTile(label: "Loans to your group", money: b.groupLoans, currency: cur),
                FigureTile(label: "Equity", money: b.equity, currency: cur),
                FigureTile(label: "Central bank", money: b.centralBankLoan, currency: cur, sub: "liquidity loan"),
            ])
            VStack(alignment: .leading, spacing: MB.Space.m) {
                HStack(spacing: MB.Space.l) {
                    MBRingGauge(value: b.requiredRatio > 0 ? b.capitalRatio / b.requiredRatio : 0, label: "Capital ratio", tone: under ? .caution : .gain, size: .s64,
                                centre: NumberStyle.home.percent(b.capitalRatio, decimals: 1))
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text("Capital ratio").mbText(.cardTitle, color: MB.ink)
                        Text("minimum " + NumberStyle.home.percent(b.requiredRatio, decimals: 0)).mbText(.caption, color: under ? MB.caution : MB.inkSoft)
                    }
                    Spacer(minLength: 0)
                }
                MBInfoLine("The bank earns the gap between loan rates and saver rates.", title: "How the bank earns",
                         full: "Bad loans reduce capital. Rumours can start a run on deposits: a solvent bank short of cash borrows from the central bank and repays as deposits return. Choose the loan book and funding under Manage. Your other companies borrow cheaper here.")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
        }
    }

    private func fund(_ b: FinanceBook, _ cur: Currency) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.gutter) {
            tiles([
                FigureTile(label: "Assets managed", money: b.assetsUnderManagement, currency: cur, sub: "investors' money"),
                FigureTile(label: "Fee income", money: b.assetsUnderManagement * b.managementFee / 52, currency: cur, sub: "a week, " + NumberStyle.home.percent(b.managementFee, decimals: 1) + " a year"),
                FigureTile(label: "Unit value", text: NumberStyle.home.number(b.unitValue, decimals: 3), tint: MB.change(b.unitValue - 1)),
                FigureTile(label: "High-water mark", text: NumberStyle.home.number(b.highWaterMark, decimals: 3), sub: b.unitValue > b.highWaterMark * 1.04 ? "fee due at year end" : "fee above +4%"),
                FigureTile(label: "Performance fee", text: NumberStyle.home.percent(b.performanceFee, decimals: 0), sub: "of gains above the mark"),
            ])
            MBInfoLine("A weekly fee, plus a year-end fee when the fund beats its high-water mark.", title: "Fund income",
                     full: "You earn a fee on the assets every week and a performance fee at year end when the fund has beaten its high-water mark by 4%. Money flows in when returns are good and out when they are poor. The strategy and fee class under Manage decide your risk and how many investors you attract.")
        }
    }

    private func confirmToggle(_ p: ProductRow, _ cur: Currency) {
        if p.isOffered {
            pending = PendingAction(title: "Stop selling \(p.name)?", message: "Existing policies run on, but no new ones are written. Selling again needs the regulator's approval and its fee again.", button: "Stop selling", destructive: true) { toggle(p) }
        } else {
            pending = PendingAction(title: "Offer \(p.name)?", message: "Costs the approval fee of \(cur.display(p.approvalFee)) from your account. Sales start once the regulator approves and your salespeople are verified for it.", button: "Apply for \(cur.short(p.approvalFee))", amount: p.approvalFee, currency: cur) { toggle(p) }
        }
    }

    private func toggle(_ p: ProductRow) {
        switch store.act({ $0.setInsuranceProduct(companyID: company.id, product: p.id, offered: !p.isOffered) }) {
        case .ok?: store.show(p.isOffered ? "\(p.name): no longer sold." : "\(p.name): applied for approval.", tone: "good")
        case .notEnoughCash?: MBHaptics.play(.refuse); store.show("Not enough cash for the approval fee.", tone: "warn")
        default: MBHaptics.play(.refuse); store.show("That product cannot be changed now.", tone: "warn")
        }
    }

    private func verify(_ personID: Int, _ p: ProductRow) {
        switch store.act({ $0.verifySalesperson(companyID: company.id, personID: personID, product: p.id) }) {
        case .ok?: store.show("Verification for \(p.name) started: a few weeks.", tone: "good")
        case .notEnoughCash?: MBHaptics.play(.refuse); store.show("Not enough cash for the verification.", tone: "warn")
        default: MBHaptics.play(.refuse); store.show("That salesperson cannot be verified for this product.", tone: "warn")
        }
    }
}

private struct FigureTile: View, Identifiable {
    var label: String
    var text: String? = nil
    var money: Double? = nil
    var currency: Currency? = nil
    var tint: Color = MB.inkBright
    var sub: String? = nil
    var id: String { label }

    init(label: String, text: String, tint: Color = MB.inkBright, sub: String? = nil) {
        self.label = label
        self.text = text
        self.tint = tint
        self.sub = sub
    }

    init(label: String, money: Double, currency: Currency, sub: String? = nil) {
        self.label = label
        self.money = money
        self.currency = currency
        self.sub = sub
    }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text(label).mbText(.overline, color: MB.inkSoft)
            if let money, let currency {
                MBMoney(amount: money, currency: currency, role: .rowFigure)
            } else if let text {
                Text(text).mbText(.rowFigure, color: tint)
            }
            if let sub { Text(sub).mbText(.caption, color: MB.inkSoft) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .accessibilityElement(children: .combine)
    }
}
