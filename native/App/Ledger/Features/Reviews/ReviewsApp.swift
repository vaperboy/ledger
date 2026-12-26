import SwiftUI
import GameCore
import Businesses
import Countries
import Simulation

struct ReviewsCompanyRow: Equatable, Identifiable {
    var id: Int
    var name: String
    var logoID: String
    var tradeID: String
    var hue: String
    var place: String
    var rating: String
    var open: Bool
    var waiting: Int
    var fresh: Bool
}

struct ReviewsAppSummary: ScreenSummary {
    var companies: [ReviewsCompanyRow]

    static func make(_ e: GameEngine, seen: (Int) -> Int?) -> ReviewsAppSummary {
        ReviewsAppSummary(companies: e.state.companies.filter { $0.status.isLive }.map { (co: Company) -> ReviewsCompanyRow in
            let reviewed: Bool = ReviewMarks.reviewed(family: e.tradeInfo(companyID: co.id)?.family)
            let review: ReviewSummary = e.reviewSummary(co)
            let rating: String = !reviewed ? "No customer reviews"
                : review.enough ? review.word + " \u{00B7} " + NumberStyle.home.number(review.rating, decimals: 1) + " out of 5" : "No rating yet"
            return ReviewsCompanyRow(id: co.id, name: co.name, logoID: e.companyLogoID(companyID: co.id), tradeID: co.type,
                                     hue: e.companyStyle(companyID: co.id).theme, place: e.tradeName(co) + " \u{00B7} " + e.cityName(co),
                                     rating: rating, open: co.status == .open, waiting: e.complaintItems(companyID: co.id).count,
                                     fresh: ReviewMarks.hasNew(review.lines, week: e.state.week, seen: seen(co.id)))
        })
    }

    static func pick(_ wanted: Int?, in rows: [ReviewsCompanyRow]) -> Int? {
        if let wanted, rows.contains(where: { $0.id == wanted }) { return wanted }
        return (rows.first { $0.waiting > 0 } ?? rows.first)?.id
    }
}

struct ReviewsApp: View {
    @Environment(GameStore.self) private var store
    @State private var wanted: Int?
    @State private var seenBefore: [Int: Int] = [:]
    @State private var showRegulars = false
    @State private var showBusiness = false
    @State private var showBuyers = false

    private static let memoryKey = "reviews.company"

    var body: some View {
        let summary: ReviewsAppSummary? = store.summary("reviewsApp") { (e: GameEngine) -> ReviewsAppSummary in
            ReviewsAppSummary.make(e, seen: { store.reviewsSeen($0) })
        }
        let rows: [ReviewsCompanyRow] = summary?.companies ?? []
        let selected: Int? = ReviewsAppSummary.pick(wanted, in: rows)
        MBScroll {
            VStack(alignment: .leading, spacing: MB.Space.gutter) {
                if rows.isEmpty {
                    MBEmptyState(drawing: .emptyCustomers, title: "No businesses yet. Customers write once you have opened one.")
                        .accessibilityIdentifier("reviews-empty")
                } else {
                    picker(rows, selected: selected)
                    if let selected, let e = store.engine, let co = e.state.company(selected) {
                        company(e, co).id(selected)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("reviews-app")
        }
        .mbScreen(title: "Reviews")
        .coachAnchor(.customersPage)
        .navigationDestination(isPresented: $showRegulars) {
            if let selected { RegularsPage(companyID: selected).mbPhoneStyle(PhoneApp.reviews.look) }
        }
        .navigationDestination(isPresented: $showBusiness) {
            if let selected { CompanyBusinessPage(companyID: selected).mbPhoneStyle(PhoneApp.reviews.look) }
        }
        .navigationDestination(isPresented: $showBuyers) {
            if let selected { WhoBuysPage(companyID: selected).mbPhoneStyle(PhoneApp.reviews.look) }
        }
        .onAppear {
            wanted = wanted ?? store.dayMemory[Self.memoryKey].flatMap { Int($0) }
            take()
            visit(ReviewsAppSummary.pick(wanted, in: rows))
        }
        .onChange(of: store.appRequest) { _, _ in take() }
        .onChange(of: selected) { _, now in visit(now) }
    }

    private func take() {
        guard let companyID = store.takeReviewsRequest() else { return }
        wanted = companyID
    }

    private func visit(_ companyID: Int?) {
        guard let companyID else { return }
        store.dayMemory[Self.memoryKey] = String(companyID)
        if seenBefore[companyID] == nil, let seen = store.reviewsSeen(companyID) { seenBefore[companyID] = seen }
        store.markReviewsSeen(companyID)
    }

    private func picker(_ rows: [ReviewsCompanyRow], selected: Int?) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Your businesses").mbText(.name).accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) {
                ForEach(rows) { (row: ReviewsCompanyRow) in
                    choice(row, picked: row.id == selected)
                    MBHairline()
                }
            }
        }
    }

    private func choice(_ row: ReviewsCompanyRow, picked: Bool) -> some View {
        Button {
            MBHaptics.play(.select)
            wanted = row.id
        } label: {
            HStack(spacing: MB.Space.m) {
                Capsule().fill(picked ? MB.ink : Color.clear).frame(width: 4)
                LogoTile(logoID: row.logoID, tradeID: row.tradeID, hue: row.hue, mark: "", size: 44)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    HStack(spacing: MB.Space.xs) {
                        Text(row.name).mbText(.name, color: MB.ink).fixedSize(horizontal: false, vertical: true)
                        if row.open { Circle().fill(MB.gain).frame(width: 8, height: 8).accessibilityHidden(true) }
                        if row.fresh { MBNewDot() }
                    }
                    Text(row.place).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                    Text(row.rating).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: MB.Space.s)
                if row.waiting > 0 { MBBadge(count: row.waiting) }
                if picked { MBIconView(.check, size: MB.Icon.m, color: MB.ink) }
            }
            .padding(.vertical, MB.Space.m)
            .frame(minHeight: MB.Space.row)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityAddTraits(picked ? .isSelected : [])
        .accessibilityIdentifier("reviews-company-\(row.id)")
    }

    @ViewBuilder private func company(_ e: GameEngine, _ co: Company) -> some View {
        let summary: CustomersSummary = store.summary("customers.\(co.id)") { CustomersSummary.make($0, company: co) }
            ?? CustomersSummary.make(e, company: co)
        let reviewed: Bool = ReviewMarks.reviewed(family: e.tradeInfo(companyID: co.id)?.family)
        score(summary, reviewed: reviewed)
        if reviewed {
            CustomerRatingCard(review: summary.review)
            WhyTheyLeftSection(leaving: summary.leaving, lost: summary.lost)
        }
        if co.status == .open { CompanyComplaints(engine: e, company: co) }
        pages(e, co, summary)
        if reviewed && !summary.review.lines.isEmpty {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                Text("What customers say").mbText(.name).accessibilityAddTraits(.isHeader)
                ForEach(summary.review.lines) { (line: ReviewLine) in
                    review(line, isNew: ReviewMarks.isNew(line, week: e.state.week, seen: seenBefore[co.id]))
                }
            }
        }
    }

    private func score(_ s: CustomersSummary, reviewed: Bool) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            if !reviewed {
                Text(ReviewMarks.noReviews).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            } else if s.review.enough {
                HStack(alignment: .lastTextBaseline, spacing: MB.Space.s) {
                    Text(NumberStyle.home.number(s.review.rating, decimals: 1)).mbText(.scoreFigure, color: MB.inkBright).lineLimit(1).minimumScaleFactor(0.5)
                    Text("out of 5").mbText(.name, color: MB.ink)
                }
                MBStarRow(rating: s.review.rating, size: 32, animated: false)
                Text(s.review.word + " \u{00B7} " + s.review.count.countText("review") + " \u{00B7} reputation " + s.reputationWord)
                    .mbText(.body, color: MB.ink)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text("No rating yet").mbText(.pageTitle)
                Text("No reviews yet. Customers write once they have bought.").mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("reviews-score")
    }

    private func pages(_ e: GameEngine, _ co: Company, _ s: CustomersSummary) -> some View {
        let regulars: RegularsSummary? = store.summary("regulars.\(co.id)") { RegularsSummary.make($0, company: co) }
        let count: Int? = regulars?.read?.count
        let asking: String = s.requests.isEmpty ? "" : " \u{00B7} \(s.requests.count) asking"
        let agreements: String = (s.accountsAllowed ? "\(s.accounts.count) of \(s.accountLimit) key accounts" : s.businessCount.countText("agreement")) + asking
        return VStack(spacing: 0) {
            MBHairline()
            pageRow(.team, "Regulars", count.map { $0.countText("regular") } ?? "Who lives nearby", id: "reviews-regulars") { showRegulars = true }
            MBHairline()
            pageRow(.handshake, "Business customers", agreements, id: "customers-business") { showBusiness = true }
            MBHairline()
            pageRow(.chartUp, "Who buys", s.headline, id: "reviews-buyers") { showBuyers = true }
            MBHairline()
        }
    }

    private func pageRow(_ icon: MBIcon, _ title: String, _ detail: String, id: String, _ go: @escaping () -> Void) -> some View {
        Button { MBHaptics.play(.tick); go() } label: {
            MBRow(title: title, subtitle: detail, chevron: true,
                  leading: { MBIconView(icon, size: MB.Icon.m, color: MB.brass) },
                  trailing: { EmptyView() })
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityIdentifier(id)
    }

    private func review(_ line: ReviewLine, isNew: Bool) -> some View {
        let when: String = line.weeksAgo == 0 ? "this week" : line.weeksAgo.weeksText + " ago"
        let who: String = (line.flag.isEmpty ? "" : line.flag + " ") + "\(line.who), \(line.age)"
        return VStack(alignment: .leading, spacing: MB.Space.xs) {
            ReviewBubble(who: line.who, text: line.text)
            HStack(spacing: MB.Space.s) {
                Text([who, "\(line.stars) of 5", when, line.reason].filter { !$0.isEmpty }.joined(separator: " \u{00B7} ")).mbText(.caption, color: MB.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
                if isNew { MBNewDot() }
            }
        }
        .accessibilityElement(children: .combine)
    }
}
