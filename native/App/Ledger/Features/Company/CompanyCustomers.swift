import SwiftUI
import GameCore
import Businesses
import Countries
import Simulation

struct CustomersSummary: ScreenSummary {
    struct Account: Equatable, Identifiable {
        var account: KeyAccounts.Account
        var profile: KeyAccounts.Profile
        var monthly: Double?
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
    var salesADay: Int
    var openComplaints: Int
    var contractCount: Int
    var requests: [BusinessRequest]
    var causes: [LostCause] = []

    static func make(_ e: GameEngine, company co: Company) -> CustomersSummary {
        let companyID: Int = co.id
        let info = e.keyAccountInfo(co)
        return CustomersSummary(
            performance: PerformanceSummary.make(e.operationsFigures(companyID: companyID)),
            review: e.reviewSummary(co, limit: max(12, co.value("rv41").array.count)),
            reputationWord: StandingWords.reputation(co.reputation).lowercased(),
            mix: e.customerMix(co).map { (m: (kind: CustomerMix.Kind, consumerShare: Double, weeks: [CustomerMix.Week])) -> Mix in
                Mix(kind: m.kind, consumerShare: m.consumerShare, consumers: m.weeks.suffix(12).map { $0.consumers }, businesses: m.weeks.suffix(12).map { $0.businesses })
            },
            accountsAllowed: info.allowed,
            accountLimit: info.limit,
            accounts: info.accounts.map { Account(account: $0, profile: e.keyAccountProfile($0), monthly: e.accountMonthly(companyID: companyID, accountID: $0.id)) },
            lost: e.lostCustomers(companyID: companyID),
            salesADay: salesADay(units: e.salesItems(companyID: companyID).map(\.recentUnits), lastWeek: co.lastWeekUnits),
            openComplaints: e.complaintItems(companyID: companyID).count,
            contractCount: e.volumeContracts(companyID: companyID).count,
            requests: e.businessRequests(companyID: companyID),
            causes: e.lostCauses(companyID: companyID))
    }

    struct Leaving: Equatable {
        var today: Bool
        var causes: [LostCause]
        var total: Int { causes.reduce(0) { $0 + $1.count } }
    }

    struct WhoBuysSegment: Equatable, Identifiable {
        var id: String
        var share: Double
    }

    static func salesADay(units: [Double], lastWeek: Double) -> Int {
        let week: Double = units.isEmpty ? lastWeek : units.reduce(0, +)
        return Int(saturating: (week / 7).rounded())
    }

    static func whoBuysRing(kind: CustomerMix.Kind, consumerShare: Double, salesADay: Int) -> [WhoBuysSegment] {
        if salesADay <= 0 || kind == .consumers { return [] }
        return whoBuysSegments(consumerShare: consumerShare)
    }

    static func whoBuysLines(kind: CustomerMix.Kind, consumerShare: Double, salesADay: Int) -> [String] {
        if salesADay <= 0 { return ["Who usually buys here", "No sales yet"] }
        if kind == .consumers { return ["\(Figures.counted(salesADay, "sale", "sales")) a day, all to people who walk in"] }
        let shares: [WhoBuysSegment] = whoBuysSegments(consumerShare: consumerShare).filter { kind != .businesses || $0.id == "Businesses" }
        return shares.map { $0.id + " " + Figures.percent($0.share, decimals: 0) }
    }

    static func whoBuysSegments(consumerShare: Double) -> [WhoBuysSegment] {
        [WhoBuysSegment(id: "People", share: consumerShare), WhoBuysSegment(id: "Businesses", share: 1 - consumerShare)]
    }

    var leaving: Leaving {
        let week: [LostCause] = causes.filter { $0.count > 0 }.sorted { $0.count > $1.count }
        let now: [LostCause] = [LostCause(kind: .queue, count: lost.queueToday), LostCause(kind: .soldOut, count: lost.soldOutToday)].filter { $0.count > 0 }
        if week.isEmpty { return Leaving(today: !now.isEmpty, causes: now.sorted { $0.count > $1.count }) }
        return Leaving(today: false, causes: week)
    }

    var headline: String {
        let why: Leaving = leaving
        let liked: Bool = review.enough && review.rating >= 3.8
        if let top = why.causes.first {
            switch top.kind {
            case .queue: return liked ? "They like you, not the queue" : "The queue is turning people away"
            case .staff: return "Too few staff to serve everyone"
            case .soldOut: return liked ? "They like you, but things sell out" : "Selling out is turning people away"
            case .price: return liked ? "They like you, not the price" : "The price is turning people away"
            case .reviews: return "Your name is keeping people away"
            case .hours: return "People come when you are closed"
            }
        }
        if !review.enough { return "No reviews yet" }
        if review.rating < 3 { return "Customers are not happy" }
        return "Nobody was turned away"
    }

    var businessCount: Int { accounts.count + contractCount }

    var businessHeadline: String {
        switch businessCount {
        case 0: return "No business customers yet"
        case 1: return "One business buys from you"
        default: return "\(businessCount) businesses buy from you"
        }
    }
}

struct CompanyCustomers: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var company: Company
    var jump: (CompanySection) -> Void
    @State private var showReviews = false
    @State private var showBusiness = false

    var body: some View {
        let summary: CustomersSummary? = store.summary("customers.\(company.id)") { CustomersSummary.make($0, company: company) }
        VStack(alignment: .leading, spacing: MB.Space.gutter) {
            if let s = summary {
                Text(s.headline).mbText(.pageTitle)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("customers-headline")
                if let mix = s.mix { WhoBuysCard(mix: mix, salesADay: s.salesADay) }
                WhyTheyLeftSection(leaving: s.leaving, lost: s.lost)
                CustomersNearby(company: company)
                MBRowStack {
                    reviewsRow(s)
                    businessRow(s)
                }
                CustomersRegulars(company: company, jump: jump)
                CompanyPerformance(figures: s.performance)
                if let mix = s.mix { CustomerSalesCard(mix: mix, currency: engine.currency(for: company)) }
            }
        }
        .navigationDestination(isPresented: $showReviews) {
            CompanyReviewsPage(companyID: company.id)
                .modifier(CompanyColours(companyID: company.id))
        }
        .navigationDestination(isPresented: $showBusiness) {
            CompanyBusinessPage(companyID: company.id)
                .modifier(CompanyColours(companyID: company.id))
        }
    }

    private func reviewsRow(_ s: CustomersSummary) -> some View {
        let waiting: String = s.openComplaints == 0 ? "Reputation " + s.reputationWord : "\(s.openComplaints) need\(s.openComplaints == 1 ? "s" : "") an answer"
        return Button { MBHaptics.play(.tick); showReviews = true } label: {
            MBRow(title: s.review.count.countText("review"), subtitle: waiting, chevron: true,
                  leading: { MBIconView(.star, size: MB.Icon.m, color: MB.brass) },
                  trailing: {
                      HStack(spacing: MB.Space.s) {
                          if ReviewMarks.hasNew(s.review.lines, week: engine.state.week, seen: store.reviewsSeen(company.id)) { MBNewDot() }
                          if s.review.enough {
                              Text(NumberStyle.home.number(s.review.rating, decimals: 1) + " of 5").mbText(.rowFigure, color: MB.ink)
                          }
                      }
                  })
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityIdentifier("customers-reviews")
    }

    private func businessRow(_ s: CustomersSummary) -> some View {
        let asking: String = s.requests.isEmpty ? "" : " \u{00B7} \(s.requests.count) asking"
        let detail: String = (s.accountsAllowed ? "\(s.accounts.count) of \(s.accountLimit) key accounts" : s.businessCount.countText("agreement")) + asking
        return Button { MBHaptics.play(.tick); showBusiness = true } label: {
            MBRow(title: "Business customers", subtitle: detail, chevron: true,
                  leading: { MBIconView(.handshake, size: MB.Icon.m, color: MB.brass) },
                  trailing: { EmptyView() })
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityIdentifier("customers-business")
    }
}

struct CompanyReviewsPage: View {
    @Environment(GameStore.self) var store
    @Environment(\.dismiss) private var dismiss
    @State private var seenBefore: Int?
    var companyID: Int

    var body: some View {
        if let e = store.engine, let co = e.state.company(companyID) {
            let s: CustomersSummary = store.summary("customers.\(co.id)") { CustomersSummary.make($0, company: co) }
                ?? CustomersSummary.make(e, company: co)
            MBScroll {
                VStack(alignment: .leading, spacing: MB.Space.l) {
                    score(s, reviewed: ReviewMarks.reviewed(family: e.tradeInfo(companyID: co.id)?.family))
                    CompanyComplaints(engine: e, company: co, titled: false)
                    ForEach(s.review.lines) { (line: ReviewLine) in review(line, isNew: ReviewMarks.isNew(line, week: e.state.week, seen: seenBefore)) }
                    CustomerRatingCard(review: s.review)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .mbScreen(title: "Reviews", subtitle: co.name)
            .onAppear {
                if seenBefore == nil { seenBefore = store.reviewsSeen(companyID) }
                store.markReviewsSeen(companyID)
            }
        } else {
            MBEmptyState(drawing: .emptyCompanyGone, title: "This company no longer exists.", actionTitle: "Back", action: { dismiss() })
                .mbScreen(title: "Reviews")
        }
    }

    private func score(_ s: CustomersSummary, reviewed: Bool) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(s.review.enough ? NumberStyle.home.number(s.review.rating, decimals: 1) : "\u{2013}").mbText(.bigFigure, color: MB.inkBright)
            Text(!reviewed ? ReviewMarks.noReviews : s.review.count == 0 ? "Reviews arrive once customers come" : "of 5, from \(s.review.count.countText("review")) \u{00B7} reputation \(s.reputationWord)")
                .mbText(.caption, color: MB.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    private func review(_ line: ReviewLine, isNew: Bool) -> some View {
        let when: String = line.weeksAgo == 0 ? "this week" : line.weeksAgo.weeksText + " ago"
        let who: String = line.flag.isEmpty ? line.who : line.flag + " " + line.who
        return VStack(alignment: .leading, spacing: MB.Space.xs) {
            ReviewBubble(who: line.who, text: line.text)
            HStack(spacing: MB.Space.s) {
                Text("\(who) \u{00B7} \(line.stars) of 5 \u{00B7} \(when)").mbText(.caption, color: MB.inkSoft)
                if isNew { MBNewDot() }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

private struct CustomerRatingCard: View {
    var review: ReviewSummary

    var body: some View {
        let total: Double = Double(max(1, review.count))
        let h: [Int] = review.histogram
        let happy: Double = Double(h.count > 4 ? h[3] + h[4] : 0) / total
        let neutral: Double = Double(h.count > 2 ? h[2] : 0) / total
        let unhappy: Double = Double(h.count > 1 ? h[0] + h[1] : 0) / total
        VStack(alignment: .leading, spacing: MB.Space.m) {
            if review.count > 0 {
                StarRow(rating: review.enough ? review.rating : 0)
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
    var salesADay: Int
    @Environment(\.mbAccent) private var accent

    private static let ring: CGFloat = 120
    private static let thickness: CGFloat = 20

    var body: some View {
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            .accessibilityLabel(spoken)
            .accessibilityIdentifier("customers-who")
    }

    @ViewBuilder private var content: some View {
        if mix.kind == .consumers && salesADay > 0 {
            legend
        } else {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: MB.Space.l) {
                    donut
                    legend
                    Spacer(minLength: 0)
                }
                VStack(alignment: .leading, spacing: MB.Space.m) {
                    donut
                    legend
                }
            }
        }
    }

    private var people: Double { min(1, max(0, mix.consumerShare)) }

    private var segments: [CustomersSummary.WhoBuysSegment] {
        CustomersSummary.whoBuysRing(kind: mix.kind, consumerShare: people, salesADay: salesADay)
    }

    private var lines: [String] {
        CustomersSummary.whoBuysLines(kind: mix.kind, consumerShare: people, salesADay: salesADay)
    }

    private var spoken: String {
        let words: String = "Who buys: " + lines.joined(separator: ", ") + "."
        return mix.kind == .consumers || salesADay <= 0 ? words : words + " " + Figures.counted(salesADay, "sale", "sales") + " a day."
    }

    private func tint(_ id: String) -> Color { id == "People" ? accent.color : MB.caution }

    private var donut: some View {
        ZStack {
            if segments.isEmpty {
                Circle().stroke(MB.inkFaint.opacity(0.35), lineWidth: Self.thickness)
            }
            ForEach(Array(segments.enumerated()), id: \.element.id) { (i: Int, p: CustomersSummary.WhoBuysSegment) in
                let start: Double = segments.prefix(i).reduce(0) { $0 + $1.share }
                Circle().trim(from: start, to: start + p.share).stroke(tint(p.id), lineWidth: Self.thickness).rotationEffect(.degrees(-90))
            }
            if !segments.isEmpty {
                VStack(spacing: 0) {
                    Text("\(salesADay)").mbText(.cardFigure).monospacedDigit()
                    Text("sales a day").mbText(.micro, color: MB.inkSoft)
                }
            }
        }
        .padding(Self.thickness / 2)
        .frame(width: Self.ring, height: Self.ring)
    }

    private var legend: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            if segments.isEmpty {
                ForEach(lines, id: \.self) { (line: String) in
                    Text(line).mbText(.body, color: MB.ink).fixedSize(horizontal: false, vertical: true)
                }
            } else {
                ForEach(segments.filter { mix.kind != .businesses || $0.id == "Businesses" }) { (p: CustomersSummary.WhoBuysSegment) in
                    key(p.id, p.share, tint(p.id))
                }
            }
        }
    }

    private func key(_ title: String, _ share: Double, _ tint: Color) -> some View {
        HStack(spacing: MB.Space.s) {
            RoundedRectangle(cornerRadius: MB.Radius.tick, style: .continuous).fill(tint).frame(width: 12, height: 12)
            Text(title + " " + Figures.percent(share, decimals: 0)).mbText(.body, color: MB.ink)
        }
    }
}

private struct WhyTheyLeftSection: View {
    var leaving: CustomersSummary.Leaving
    var lost: LostCustomers

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            HStack(alignment: .firstTextBaseline) {
                Text(leaving.total == 0 ? "Why some left" : "Why some left " + (leaving.today ? "today" : "in the last 7 days")).mbText(.name)
                Spacer(minLength: MB.Space.s)
                if leaving.total > 0 {
                    Text(Figures.counted(leaving.total, "person", "people")).mbText(.caption, color: MB.inkSoft)
                }
            }
            if leaving.total == 0 {
                Text("Nobody was turned away.").mbText(.body, color: MB.inkSoft)
            } else {
                ForEach(leaving.causes) { (c: LostCause) in bar(c.kind.title, c.count, note: note(c.kind)) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityIdentifier("customers-lost")
    }

    private func note(_ kind: LostCause.Kind) -> String? {
        if leaving.today {
            if kind == .queue { return lost.queueLastWeek > 0 ? "\(lost.queueLastWeek) in the last 7 days" : nil }
            return lost.soldOutLastWeek > 0 ? "\(lost.soldOutLastWeek) in the last 7 days" : nil
        }
        if kind == .queue || kind == .staff { return lost.queueToday > 0 ? "\(lost.queueToday) today" : nil }
        guard kind == .soldOut else { return nil }
        if lost.soldOutToday > 0 { return "\(lost.soldOutToday) today" }
        return lost.soldOutDays > 0 ? "on " + Figures.counted(lost.soldOutDays, "day", "days") : nil
    }

    @ViewBuilder private func bar(_ title: String, _ count: Int, note: String?) -> some View {
        if count > 0 {
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                HStack(alignment: .firstTextBaseline) {
                    Text(title).mbText(.body, color: MB.ink)
                    if let note { Text(note).mbText(.caption, color: MB.inkSoft) }
                    Spacer(minLength: MB.Space.s)
                    Text("\(count)").mbText(.rowFigure, color: MB.ink)
                }
                RatioBar(parts: [(Double(count) / Double(max(1, leaving.total)), MB.loss)], track: true, height: 8)
            }
            .accessibilityElement(children: .combine)
        }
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
                Text(weeks.last.map { currency.compact($0) + " in the last 7 days" } ?? "No sales yet").mbText(.caption, color: MB.inkSoft)
            }
            if weeks.count >= 2 { MBSparkline(points: weeks, spoken: title + " sales by week").frame(height: 40) }
        }
        .accessibilityElement(children: .combine)
    }
}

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
        HStack {
            Text("Key accounts").mbText(.overline, color: MB.inkSoft)
            Spacer()
            Text("\(s.accounts.count) of \(s.accountLimit)").mbText(.caption, color: MB.inkSoft)
        }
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
