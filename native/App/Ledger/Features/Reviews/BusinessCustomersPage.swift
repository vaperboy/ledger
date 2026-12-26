import SwiftUI
import GameCore
import Businesses
import Countries
import Simulation

struct CompanyBusinessPage: View {
    @Environment(GameStore.self) var store
    @Environment(\.dismiss) private var dismiss
    var companyID: Int
    @State private var openAccount: Int?
    @State private var pending: PendingAction?

    var body: some View {
        if let e = store.engine, let co = e.state.company(companyID) {
            let s: CustomersSummary = store.summary("customers.\(co.id)") { CustomersSummary.make($0, company: co) }
                ?? CustomersSummary.make(e, company: co)
            MBScroll {
                VStack(alignment: .leading, spacing: MB.Space.l) {
                    Text(s.businessHeadline).mbText(.pageTitle).fixedSize(horizontal: false, vertical: true)
                    if s.accountsAllowed || !s.accounts.isEmpty { accounts(e, co, s) }
                    else if s.businessCount == 0 && s.requests.isEmpty {
                        MBEmptyState(drawing: .emptyCustomers, title: "No business customers yet.").accessibilityIdentifier("empty-customers")
                    }
                    ForEach(s.requests) { (r: BusinessRequest) in request(r, e.currency(for: co)) }
                    CompanyContracts(engine: e, company: co)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .mbScreen(title: "Business customers", subtitle: co.name)
            .mbConfirm($pending)
        } else {
            MBEmptyState(drawing: .emptyCompanyGone, title: "This company no longer exists.", actionTitle: "Back", action: { dismiss() })
                .mbScreen(title: "Business customers")
        }
    }

    @ViewBuilder private func accounts(_ e: GameEngine, _ co: Company, _ s: CustomersSummary) -> some View {
        if s.accounts.isEmpty {
            MBEmptyState(drawing: .emptyCustomers, title: "No business accounts yet. Companies that want to buy from you send a request.")
                .accessibilityIdentifier("empty-customers")
        } else {
            VStack(spacing: 0) {
                ForEach(s.accounts) { (a: CustomersSummary.Account) in
                    MBHairline()
                    accountRow(a, e.currency(for: co))
                    if openAccount == a.id {
                        CustomerAccountCard(engine: e, company: co, entry: a).transition(.opacity)
                    }
                }
            }
        }
    }

    private func accountRow(_ a: CustomersSummary.Account, _ cur: Currency) -> some View {
        let open: Bool = openAccount == a.id
        let what: String = a.profile.tradeName + " \u{00B7} " + KeyAccounts.relationshipWord(a.account.relationship).lowercased()
            + (a.account.discount > 0 ? " \u{00B7} \(Figures.percentPoints(Double(a.account.discount), decimals: 0)) off" : "")
        return Button {
            MBHaptics.play(.select)
            withAnimation(MBMotion.enter) { openAccount = open ? nil : a.id }
        } label: {
            HStack(spacing: MB.Space.m) {
                LogoTile(logoID: "", tradeID: a.account.tradeID, hue: "", mark: "", size: 44)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(a.account.name).mbText(.name, color: MB.ink)
                    Text(what).mbText(.caption, color: a.account.lateRun > 0 ? MB.caution : MB.inkSoft)
                }
                Spacer(minLength: MB.Space.s)
                if let monthly = a.monthly {
                    VStack(alignment: .trailing, spacing: MB.Space.xxs) {
                        Text("+" + cur.compact(monthly)).mbText(.rowFigure, color: MB.gain)
                        Text("a month").mbText(.caption, color: MB.inkSoft)
                    }
                }
            }
            .padding(.vertical, MB.Space.m)
            .frame(minHeight: MB.Space.row)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityAddTraits(open ? .isSelected : [])
        .accessibilityIdentifier("key-account-\(a.id)")
    }

    private func request(_ r: BusinessRequest, _ cur: Currency) -> some View {
        let wants: String = r.weeklyUnits.map { (u: Double) -> String in
            r.customer + " wants " + NumberStyle.home.number(u, decimals: u == u.rounded() ? 0 : 1) + " " + r.name.lowercased() + " a week"
        } ?? r.name
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                Text(wants).mbText(.cardTitle).fixedSize(horizontal: false, vertical: true)
                HStack(alignment: .top, spacing: MB.Space.m) {
                    term(Figures.percentPoints(r.discountPercent, decimals: 0), "discount asked")
                    if let monthly = r.monthly { term("+" + cur.compact(monthly), "a month") }
                    if let weeks = r.weeks { term(weeks.weeksText, "contract") }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
            HStack(spacing: MB.Space.m) {
                if let talk = r.talkOption {
                    Button("Talk price") { answer(r, talk) }
                        .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                        .accessibilityIdentifier("business-request-talk")
                }
                Button(r.signLabel) { askSign(r) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                    .accessibilityIdentifier("business-request-sign")
            }
            if let decline = r.declineLabel, let option = r.declineOption {
                Button(decline) { answer(r, option) }
                    .buttonStyle(MBQuietButtonStyle())
                    .accessibilityIdentifier("business-request-decline")
            }
        }
    }

    private func term(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(value).mbText(.cardFigure).monospacedDigit()
            Text(label).mbText(.caption, color: MB.inkSoft)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func askSign(_ r: BusinessRequest) {
        pending = PendingAction(title: "Sign with \(r.customer)?", message: "Their orders start under this agreement.", button: r.signLabel, alwaysAsk: true,
                                tone: .info, icon: "signature", run: { answer(r, 0) })
    }

    private func answer(_ r: BusinessRequest, _ option: Int) {
        if store.answer(messageID: r.id, option: option) {
            MBHaptics.play(option == 0 ? .outcomeGood : .tick)
        } else {
            store.show("That offer is no longer open.", tone: "warn")
        }
    }
}

private struct CustomerAccountCard: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var company: Company
    var entry: CustomersSummary.Account
    @State private var pending: PendingAction?

    var body: some View {
        let account = entry.account
        let profile = entry.profile
        let cur = engine.currency(for: company)
        let runs: String = "Runs a \(profile.tradeName.lowercased())" + (profile.inputName.map { profile.canBuy ? ". You can buy \($0.lowercased()) from them." : ". Get to know them to buy \($0.lowercased()) from them." } ?? "")
        VStack(alignment: .leading, spacing: MB.Space.m) {
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text("\(KeyAccounts.relationshipWord(account.relationship)) \u{00B7} since week \(GameCalendar.weekNumber(account.sinceWeek)) \u{00B7} paid you \(cur.compact(account.totalPaid))")
                    .mbText(.caption, color: MB.inkSoft)
                if account.owed > 0 || account.lateRun > 0 {
                    Text((account.owed > 0 ? "Still owes you \(cur.compact(account.owed)) on invoices" : "Nothing owed now")
                         + (account.lateRun > 0 ? " \u{00B7} paid late \(account.lateRun) time\(account.lateRun == 1 ? "" : "s") in a row" : ""))
                        .mbText(.caption, color: account.lateRun > 0 ? MB.caution : MB.inkSoft)
                }
                Text(runs).mbText(.caption, color: MB.inkSoft)
            }
            Text("Discount for this buyer").mbText(.overline, color: MB.inkSoft)
            MBSegmented(
                selection: Binding(get: { account.discount }, set: { setDiscount($0) }),
                items: KeyAccounts.discounts,
                title: { "\(Figures.percentPoints(Double($0), decimals: 0))" },
                style: .range,
                label: "Discount for \(account.name)")
            HStack {
                Button("Dinner \u{00B7} " + cur.compact(cur.scaledPrice(6000))) { dinner() }
                    .buttonStyle(MBSecondaryButtonStyle(size: .small))
                Spacer()
                Button("End contract") { askEnd(cur) }
                    .buttonStyle(MBQuietButtonStyle(role: .cancel))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, MB.Space.m)
        .mbConfirm($pending)
    }

    private func setDiscount(_ d: Int) {
        let account = entry.account
        store.act { $0.setAccountDiscount(companyID: company.id, accountID: account.id, percent: d) }
        store.saved("\(account.name): \(d == 0 ? "full price" : "\(Figures.percentPoints(Double(d), decimals: 0)) off")")
    }

    private func dinner() {
        let account = entry.account
        switch store.act({ $0.meetAccount(companyID: company.id, accountID: account.id) }) {
        case .wait?: store.show("You met recently. Give it a few weeks.", tone: "warn")
        case .cash?: store.show("Not enough cash for the dinner.", tone: "warn")
        default:
            MBHaptics.play(.outcomeGood)
            store.show("Dinner with \(account.name). The relationship is warmer.", tone: "good")
        }
    }

    private func askEnd(_ cur: Currency) {
        let account = entry.account
        pending = PendingAction(
            title: "End the contract with \(account.name)?",
            message: "Their regular orders stop at once and you would have to win them over again to get them back." + (account.owed > 0 ? " They still owe you \(cur.compact(account.owed)) on invoices." : ""),
            button: "End", destructive: true, tone: .warning, icon: "xmark.circle") {
            if store.act({ $0.dropAccount(companyID: company.id, accountID: account.id) }) == true {
                MBHaptics.play(.refuse)
                store.show("Contract with \(account.name) ended.", tone: "n")
            } else {
                store.show("That contract is already gone.", tone: "warn")
            }
        }
    }
}
