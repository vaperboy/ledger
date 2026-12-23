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
        var identity: CompanyIdentity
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
            return CompanyRef(id: c.id, identity: CompanyIdentity.make(e, c, ownerName: ""), verdict: verdict)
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
