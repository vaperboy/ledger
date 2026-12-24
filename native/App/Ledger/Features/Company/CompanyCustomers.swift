import SwiftUI
import GameCore
import Businesses
import Countries
import Simulation

struct CustomersSummary: ScreenSummary {
    struct Account: Equatable, Identifiable {
        var account: KeyAccounts.Account
        var profile: KeyAccounts.Profile
        var id: Int { account.id }
    }

    struct Mix: Equatable {
        var kind: CustomerMix.Kind
        var consumerShare: Double
        var consumers: [Double]
        var businesses: [Double]
    }

    var performance: PerformanceSummary
    var review: ReviewSummary
    var reputationWord: String
    var mix: Mix?
    var accountsAllowed: Bool
    var accountLimit: Int
    var accounts: [Account]
    var lost: LostCustomers

    static func make(_ e: GameEngine, company co: Company) -> CustomersSummary {
        let companyID: Int = co.id
        let info = e.keyAccountInfo(co)
        return CustomersSummary(
            performance: PerformanceSummary.make(e.operationsFigures(companyID: companyID)),
            review: e.reviewSummary(co, limit: 1),
            reputationWord: StandingWords.reputation(co.reputation).lowercased(),
            mix: e.customerMix(co).map { (m: (kind: CustomerMix.Kind, consumerShare: Double, weeks: [CustomerMix.Week])) -> Mix in
                Mix(kind: m.kind, consumerShare: m.consumerShare, consumers: m.weeks.suffix(12).map { $0.consumers }, businesses: m.weeks.suffix(12).map { $0.businesses })
            },
            accountsAllowed: info.allowed,
            accountLimit: info.limit,
            accounts: info.accounts.map { Account(account: $0, profile: e.keyAccountProfile($0)) },
            lost: e.lostCustomers(companyID: companyID))
    }
}

struct CompanyCustomers: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var company: Company

    var body: some View {
        let summary: CustomersSummary? = store.summary("customers.\(company.id)") { CustomersSummary.make($0, company: company) }
        VStack(alignment: .leading, spacing: MB.Space.gutter) {
            if let s = summary {
                CustomerRatingCard(review: s.review, reputationWord: s.reputationWord)
                if let mix = s.mix { WhoBuysCard(mix: mix) }
                WhyTheyLeftSection(lost: s.lost)
                CompanyComplaints(engine: engine, company: company)
                CompanyPerformance(figures: s.performance)
                if let mix = s.mix { CustomerSalesCard(mix: mix, currency: engine.currency(for: company)) }
                if s.accountsAllowed || !s.accounts.isEmpty { KeyAccountsSection(engine: engine, company: company, summary: s) }
            }
            CompanyContracts(engine: engine, company: company)
        }
    }
}

private struct CustomerRatingCard: View {
    var review: ReviewSummary
    var reputationWord: String

    var body: some View {
        let total: Double = Double(max(1, review.count))
        let h: [Int] = review.histogram
        let happy: Double = Double(h.count > 4 ? h[3] + h[4] : 0) / total
        let neutral: Double = Double(h.count > 2 ? h[2] : 0) / total
        let unhappy: Double = Double(h.count > 1 ? h[0] + h[1] : 0) / total
        VStack(alignment: .leading, spacing: MB.Space.m) {
            Text("Rating").mbText(.overline, color: MB.inkSoft)
            HStack(alignment: .firstTextBaseline, spacing: MB.Space.m) {
                Text(review.enough ? NumberStyle.home.number(review.rating, decimals: 1) : "\u{2013}").mbText(.bigFigure, color: MB.inkBright)
                StarRow(rating: review.enough ? review.rating : 0)
            }
            Text(review.count == 0 ? "Reviews arrive once customers come" : "\(review.count.countText("review")) \u{00B7} reputation \(reputationWord)")
                .mbText(.caption, color: MB.inkSoft)
            if review.count > 0 {
                RatioBar(parts: [(happy, MB.gain), (neutral, MB.inkFaint), (unhappy, MB.loss)], track: false, height: 8)
                    .padding(.top, MB.Space.s)
                HStack {
                    splitLabel("Happy", happy, MB.gain)
                    Spacer()
                    splitLabel("Neutral", neutral, MB.inkSoft)
                    Spacer()
                    splitLabel("Unhappy", unhappy, unhappy > 0.25 ? MB.loss : MB.inkSoft)
                }
                VStack(spacing: 0) {
                    ForEach(Array((0..<h.count).reversed()), id: \.self) { i in
                        HStack(spacing: MB.Space.m) {
                            Text("\(i + 1)").mbText(.caption, color: MB.inkSoft).frame(width: 14, alignment: .trailing)
                            RatioBar(parts: [(Double(h[i]) / total, i >= 3 ? MB.gain : (i == 2 ? MB.brass : MB.loss))], track: true, height: 6)
                            Text("\(h[i])").mbText(.caption, color: MB.inkSoft).frame(width: 32, alignment: .trailing)
                        }
                        .frame(minHeight: MB.Space.row / 2)
                    }
                }
                .padding(.top, MB.Space.s)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func splitLabel(_ title: String, _ share: Double, _ tint: Color) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(Figures.percent(share, decimals: 0)).mbText(.rowFigure, color: tint)
            Text(title).mbText(.caption, color: MB.inkSoft)
        }
    }
}

private struct StarRow: View {
    var rating: Double

    var body: some View {
        HStack(spacing: MB.Space.xxs) {
            ForEach(0..<5, id: \.self) { i in
                Star(fill: min(1, max(0, rating - Double(i))), index: i)
            }
        }
        .accessibilityHidden(true)
    }
}

private struct Star: View {
    var fill: Double
    var index: Int
    @State private var lit = false
    @Environment(\.mbMotion) private var motion

    var body: some View {
        ZStack(alignment: .leading) {
            MBIconView(.star, size: MB.Icon.m, color: MB.hair)
            MBIconView(.star, size: MB.Icon.m, color: MB.brassHi)
                .mask(alignment: .leading) { Rectangle().frame(width: MB.Icon.m * fill) }
                .opacity(lit ? 1 : 0)
        }
        .frame(width: MB.Icon.m, height: MB.Icon.m)
        .onAppear {
            let delay: Double = motion.reduceMotion ? 0 : Double(index) * MBMotion.stagger
            withAnimation(MBMotion.enter.delay(delay)) { lit = true }
        }
    }
}

private struct RatioBar: View {
    var parts: [(Double, Color)]
    var track: Bool
    var height: CGFloat
    @State private var width: CGFloat = 0
    @State private var settled = false
    @Environment(\.mbMotion) private var motion

    var body: some View {
        let live: [(Double, Color)] = parts.filter { $0.0 > 0 }
        let total: Double = live.reduce(0) { $0 + $1.0 }
        let room: CGFloat = max(0, width - MB.Space.xxs * CGFloat(max(0, live.count - 1)) - 2 * CGFloat(live.count))
        Capsule()
            .fill(track ? MB.hair : Color.clear)
            .frame(minWidth: 0, maxWidth: .infinity)
            .frame(height: height)
            .overlay(alignment: .leading) {
                HStack(spacing: MB.Space.xxs) {
                    ForEach(Array(live.enumerated()), id: \.offset) { _, part in
                        Capsule().fill(part.1).frame(width: settled ? 2 + room * CGFloat(part.0 / max(1, total)) : 0)
                    }
                }
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .mbGaugeSettle(settled ? 1.0 : 0.0)
        .onAppear { settled = true }
    }
}

private struct WhoBuysCard: View {
    var mix: CustomersSummary.Mix

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Who buys").mbText(.overline, color: MB.inkSoft)
            HStack(alignment: .firstTextBaseline, spacing: MB.Space.l) {
                if mix.kind != .businesses { group("Consumers", mix.consumerShare) }
                if mix.kind != .consumers { group("Businesses", 1 - mix.consumerShare) }
                Spacer(minLength: 0)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func group(_ title: String, _ share: Double) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(Figures.percent(share, decimals: 0)).mbText(.rowFigure, color: MB.ink)
            Text(title).mbText(.caption, color: MB.inkSoft)
        }
    }
}

private struct WhyTheyLeftSection: View {
    var lost: LostCustomers

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Why some left").mbText(.overline, color: MB.inkSoft).padding(.bottom, MB.Space.s)
            if lost.queueLastWeek + lost.soldOutLastWeek + lost.queueToday + lost.soldOutToday == 0 {
                Text("Nobody was turned away.").mbText(.body, color: MB.inkSoft)
            } else {
                row("Queue too long", today: lost.queueToday, week: lost.queueLastWeek, days: 0)
                row("Sold out", today: lost.soldOutToday, week: lost.soldOutLastWeek, days: lost.soldOutDays)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityIdentifier("customers-lost")
    }

    @ViewBuilder private func row(_ title: String, today: Int, week: Int, days: Int) -> some View {
        if today + week > 0 {
            MBHairline()
            MBRow(title: title, subtitle: detail(today: today, days: days), leading: { EmptyView() }, trailing: {
                VStack(alignment: .trailing, spacing: 0) {
                    Text("\(week > 0 ? week : today)").mbText(.rowFigure, color: MB.ink)
                    Text(week > 0 ? "last week" : "today").mbText(.caption, color: MB.inkSoft)
                }
            })
        }
    }

    private func detail(today: Int, days: Int) -> String? {
        var parts: [String] = []
        if today > 0 { parts.append("\(today) today") }
        if days > 0 { parts.append("on " + Figures.counted(days, "day", "days")) }
        return parts.isEmpty ? nil : parts.joined(separator: " \u{00B7} ")
    }
}

private struct CustomerSalesCard: View {
    var mix: CustomersSummary.Mix
    var currency: Currency

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            Text("Sales by customer").mbText(.cardTitle, color: MB.ink)
            if mix.kind != .businesses { lane("Consumers", "Simulated shoppers", mix.consumers) }
            if mix.kind != .consumers { lane("Businesses", "Real companies", mix.businesses) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .accessibilityIdentifier("customer-sales")
    }

    private func lane(_ title: String, _ caption: String, _ weeks: [Double]) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(title).mbText(.rowFigure, color: MB.ink)
                    Text(caption).mbText(.caption, color: MB.inkSoft)
                }
                Spacer()
                Text(weeks.last.map { currency.compact($0) + " last week" } ?? "No sales yet").mbText(.caption, color: MB.inkSoft)
            }
            if weeks.count >= 2 { MBSparkline(points: weeks, spoken: title + " sales by week").frame(height: 40) }
        }
        .accessibilityElement(children: .combine)
    }
}

private struct KeyAccountsSection: View {
    var engine: GameEngine
    var company: Company
    var summary: CustomersSummary

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.gutter) {
            HStack {
                Text("Key accounts").mbText(.cardTitle, color: MB.ink)
                Spacer()
                Text("\(summary.accounts.count) of \(summary.accountLimit)").mbText(.caption, color: MB.inkSoft)
            }
            if summary.accounts.isEmpty {
                MBEmptyState(drawing: .emptyCustomers, title: "No business accounts yet. Companies that want to buy from you send a request.")
                    .mbCard()
                    .accessibilityIdentifier("empty-customers")
            }
            ForEach(summary.accounts) { (a: CustomersSummary.Account) in
                CustomerAccountCard(engine: engine, company: company, entry: a)
            }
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
            HStack(alignment: .top, spacing: MB.Space.m) {
                MBPortrait(face: nil, name: account.name, mood: account.relationship, size: .m, label: account.name)
                    .mbGaugeSettle(account.relationship)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(account.name).mbText(.name, color: MB.ink)
                    Text("\(KeyAccounts.relationshipWord(account.relationship)) \u{00B7} since week \(account.sinceWeek) \u{00B7} paid you \(cur.compact(account.totalPaid))")
                        .mbText(.caption, color: MB.inkSoft)
                    if account.owed > 0 || account.lateRun > 0 {
                        Text((account.owed > 0 ? "Still owes you \(cur.compact(account.owed)) on invoices" : "Nothing owed now")
                             + (account.lateRun > 0 ? " \u{00B7} paid late \(account.lateRun) time\(account.lateRun == 1 ? "" : "s") in a row" : ""))
                            .mbText(.caption, color: account.lateRun > 0 ? MB.caution : MB.inkSoft)
                    }
                    Text(runs).mbText(.caption, color: MB.inkSoft)
                }
                Spacer(minLength: 0)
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
        .mbCard()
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
