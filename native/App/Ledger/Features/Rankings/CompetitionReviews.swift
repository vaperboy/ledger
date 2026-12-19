import SwiftUI
import GameCore
import Businesses
import Simulation
import Countries

struct ReviewCardLine: Equatable, Sendable, Identifiable {
    var id: String
    var stars: Int
    var whenText: String
    var text: String
    var whoText: String
    var isNew: Bool
}

struct ReviewsSummary: ScreenSummary {
    struct CompanyRef: Equatable, Sendable, Identifiable {
        var id: Int
        var name: String
        var kindLine: String
        var crest: MBArtKey
        var mark: EmblemSpec?
        var verdict: String
    }

    var companies: [CompanyRef]
    var chosenID: Int
    var excludedNote: String?
    var enough: Bool
    var rating: Double
    var word: String
    var count: Int
    var histogram: [Int]
    var lines: [ReviewCardLine]

    static func make(_ e: GameEngine, companyID: Int, isNew: (String) -> Bool) -> ReviewsSummary {
        let all: [Company] = CompetitionApp.reviewCompanies(e)
        let refs: [CompanyRef] = all.map { (c: Company) -> CompanyRef in
            let own: ReviewSummary = e.reviewSummary(c, limit: max(1, c.value("rv41").array.count))
            let held: Bool = !own.lines.isEmpty && own.enough
            let verdict: String = held ? own.word + " \u{00B7} " + NumberStyle.home.number(own.rating, decimals: 1) + " out of 5" : "No rating yet"
            return CompanyRef(id: c.id, name: c.name, kindLine: HomeSummary.kindLine(c, e),
                              crest: TradeArt.crest(logoID: e.companyLogoID(companyID: c.id), tradeID: c.type), mark: e.businessMark(c), verdict: verdict)
        }
        let excluded: Int = CompetitionApp.excludedCount(e)
        let note: String? = excluded > 0 ? "Banks, energy companies and clubs have no customer reviews." : nil
        guard let co: Company = all.first(where: { $0.id == companyID }) ?? all.first else {
            return ReviewsSummary(companies: refs, chosenID: 0, excludedNote: note, enough: false, rating: 0, word: "", count: 0,
                                  histogram: [], lines: [])
        }
        let r: ReviewSummary = e.reviewSummary(co, limit: max(1, co.value("rv41").array.count))
        let lines: [ReviewCardLine] = r.lines.map { (l: ReviewLine) -> ReviewCardLine in
            let key: String = CompetitionApp.lineKey(e, co, l)
            let who: String = (l.flag.isEmpty ? "" : l.flag + " ") + "\(l.who), \(l.age)"
            return ReviewCardLine(id: key, stars: l.stars, whenText: l.weeksAgo == 0 ? "This week" : "\(l.weeksAgo) wk ago",
                                  text: l.text, whoText: who, isNew: isNew(key))
        }
        let held: Bool = !lines.isEmpty
        return ReviewsSummary(companies: refs, chosenID: co.id, excludedNote: note, enough: held && r.enough, rating: r.rating, word: r.word,
                              count: held ? max(r.count, lines.count) : 0, histogram: r.histogram, lines: lines)
    }
}

struct CompetitionReviews: View {
    @Environment(GameStore.self) var store
    @State private var companyID = 0
    @State private var summary: ReviewsSummary?

    var body: some View {
        Group {
            if let s = summary {
                if s.companies.isEmpty {
                    MBEmptyState(drawing: .emptyReviews, title: "Reviews arrive once a business is open and customers come.", action: nil)
                        .frame(maxWidth: .infinity)
                        .mbCard()
                        .accessibilityIdentifier("empty-reviews")
                } else {
                    page(s)
                }
            } else {
                Color.clear
            }
        }
        .task(id: companyID) { load() }
        .accessibilityIdentifier("competition-reviews")
    }

    private func load() {
        let id = companyID
        let s = store
        summary = s.summary("reviews.\(id)") { (e: GameEngine) -> ReviewsSummary in
            ReviewsSummary.make(e, companyID: id) { (key: String) -> Bool in s.isNew(.rankings, key) }
        }
    }

    private func page(_ s: ReviewsSummary) -> some View {
        MBScroll {
            companyRows(s)
            if let note = s.excludedNote {
                Text(note).mbText(.caption, color: MB.inkSoft).frame(maxWidth: .infinity, alignment: .leading)
            }
            ratingCard(s).id(s.chosenID)
            if s.lines.isEmpty {
                MBEmptyState(drawing: .emptyReviews, title: "No reviews yet. Customers write once they have bought.", action: nil)
                    .frame(maxWidth: .infinity)
                    .mbCard()
                    .accessibilityIdentifier("empty-reviews")
            } else {
                histogramCard(s)
                reviewRows(s)
                    .id(s.chosenID)
                    .transition(.opacity)
            }
        }
    }

    private func companyRows(_ s: ReviewsSummary) -> some View {
        MBRowStack {
            ForEach(s.companies) { (c: ReviewsSummary.CompanyRef) in
                Button {
                    MBHaptics.play(.tick)
                    withAnimation(MBMotion.enter) { companyID = c.id }
                } label: {
                    HStack(spacing: MB.Space.m) {
                        MBBusinessCrest(art: c.crest, mark: c.mark, size: .s44, label: c.name)
                        VStack(alignment: .leading, spacing: MB.Space.xxs) {
                            Text(c.name).mbText(.name, color: c.id == s.chosenID ? MB.brassHi : MB.ink).fixedSize(horizontal: false, vertical: true)
                            Text(c.kindLine).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                            Text(c.verdict).mbText(.caption, color: MB.ink).fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: MB.Space.s)
                        if c.id == s.chosenID { MBIconView(.check, size: 18, color: MB.brassHi) }
                    }
                    .padding(.vertical, MB.Space.m)
                    .frame(minHeight: MB.Space.row)
                    .contentShape(Rectangle())
                }
                .buttonStyle(MBRowButtonStyle())
                .accessibilityAddTraits(c.id == s.chosenID ? .isSelected : [])
                .accessibilityIdentifier("competition-business-\(c.id)")
            }
        }
        .padding(.horizontal, MB.Space.l)
        .frame(maxWidth: .infinity)
        .mbCard()
    }

    private func ratingCard(_ s: ReviewsSummary) -> some View {
        let accent: MBAccent = PhoneApp.rankings.mbAccent
        return VStack(alignment: .leading, spacing: MB.Space.snug) {
            Text("Customer voice").mbText(.overline, color: accent.color)
            if s.enough {
                HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                    Text(NumberStyle.home.number(s.rating, decimals: 1)).mbText(.displayFigure).contentTransition(.numericText(value: s.rating))
                    Text("out of 5").mbText(.caption, color: MB.inkSoft)
                }
                MBStarRow(rating: s.rating, size: 24, animated: true)
                Text(s.word + " \u{00B7} " + (s.count == 1 ? "1 review" : "\(s.count) reviews")).mbText(.body, color: MB.inkSoft)
            } else {
                Text("No rating yet").mbText(.bigFigure, color: MB.inkSoft)
                Text("No reviews so far").mbText(.caption, color: MB.inkFaint)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(MB.Space.l)
        .mbCard(tint: accent.color)
        .accessibilityElement(children: .combine)
    }

    private func histogramCard(_ s: ReviewsSummary) -> some View {
        let values: [Double?] = (0..<5).map { (i: Int) -> Double? in s.histogram.indices.contains(i) ? Double(s.histogram[i]) : 0 }
        return MBBarSlots(values: values, labels: ["1\u{2605}", "2\u{2605}", "3\u{2605}", "4\u{2605}", "5\u{2605}"],
                          currentIndex: Int(s.rating.rounded()) - 1, spoken: "Stars given, one to five")
            .frame(maxWidth: .infinity)
            .padding(MB.Space.gutter)
            .mbCard()
    }

    private func reviewRows(_ s: ReviewsSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text("What customers say").mbText(.cardTitle)
            MBRowStack(inset: 0) {
                ForEach(s.lines) { (line: ReviewCardLine) in reviewRow(line) }
            }
        }
        .padding(.horizontal, MB.Space.l)
        .padding(.vertical, MB.Space.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }

    private func reviewRow(_ line: ReviewCardLine) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text(line.text).mbText(.name).fixedSize(horizontal: false, vertical: true)
            HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                MBStarRow(rating: Double(line.stars), size: 14, animated: false)
                Text(line.whoText).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if line.isNew { MBNewDot() }
                Text(line.whenText).mbText(.caption, color: MB.inkSoft)
            }
        }
        .padding(.vertical, MB.Space.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
