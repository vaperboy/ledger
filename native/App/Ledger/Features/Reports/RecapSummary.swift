import Foundation
import GameCore
import Countries
import Finance
import Simulation

struct RecapCardSummary: Equatable, Sendable, Identifiable {
    var id: String
    var title: String
    var line: String
    var figure: Double?
    var figureKind: MBMoney.Kind
    var crest: MBArtKey?
    var isRecord: Bool
}

struct MonthChapter: Equatable, Sendable {
    var movers: [WeekMover]
    var extremes: [WeekExtreme]
}

struct YearChapter: Equatable, Sendable {
    var monthStrip: [Double]
    var taxPaid: Double
    var netWorthChange: Double
    var tax: [TaxLine]
}

struct DigestChapter: Equatable, Sendable {
    var changes: [String]
    var risks: [String]
    var decisionsAnswered: Int
    var decisionsOpen: Int
}

enum RecapChapter: Equatable, Sendable {
    case month(MonthChapter)
    case year(YearChapter)
    case digest(DigestChapter)
}

struct AnnualFigure: Equatable, Sendable, Identifiable {
    var id: String
    var label: String
    var value: Double
    var change: Double?
    var isCount: Bool
}

struct AnnualCompany: Equatable, Sendable, Identifiable {
    var id: Int
    var name: String
    var sales: Double
    var profit: Double
}

struct AnnualQuarter: Equatable, Sendable, Identifiable {
    var id: String
    var label: String
    var grade: ReviewGrade?
}

struct AnnualReportSummary: Equatable, Sendable, Identifiable {
    var id: Int
    var year: Int
    var author: String
    var company: String
    var partYear: Bool
    var currencyCode: String
    var profit: Double
    var profitBefore: Double?
    var figures: [AnnualFigure]
    var companies: [AnnualCompany]
    var quarters: [AnnualQuarter]
    var yearGrade: ReviewGrade?
    var letter: [String]
    var closing: String

    static func make(_ r: AnnualReport, company: String, currencyCode: String) -> AnnualReportSummary {
        AnnualReportSummary(
            id: r.year, year: r.year, author: r.author, company: company, partYear: r.partYear, currencyCode: currencyCode,
            profit: r.profit, profitBefore: r.profitBefore,
            figures: [
                AnnualFigure(id: "sales", label: "Sales", value: r.sales, change: r.salesBefore.map { r.sales - $0 }, isCount: false),
                AnnualFigure(id: "worth", label: "Net worth", value: r.netWorthEnd, change: r.netWorthChange, isCount: false),
                AnnualFigure(id: "tax", label: "Tax paid", value: r.taxPaid, change: nil, isCount: false),
                AnnualFigure(id: "people", label: "People employed", value: Double(r.staffEnd), change: nil, isCount: true),
            ],
            companies: r.companies.map { AnnualCompany(id: $0.id, name: $0.name, sales: $0.sales, profit: $0.profit) },
            quarters: r.quarters.enumerated().map { AnnualQuarter(id: "q\($0.offset)", label: $0.element.label, grade: $0.element.grade) },
            yearGrade: r.yearGrade, letter: r.letter, closing: r.closing)
    }
}

struct RecapSummary: Equatable, Sendable, Identifiable {
    var id: Int
    var kind: ReportKind
    var title: String
    var range: String
    var currencyCode: String
    var headline: Double
    var previous: Double?
    var vsWord: String
    var story: String
    var cards: [RecapCardSummary]
    var chapters: [RecapChapter]
    var annual: AnnualReportSummary?
    var nextWeekTitle: String
    var offersGrant: Bool
    var goals: [String]
    var isReplay: Bool
    var day: DayReportSummary? = nil

    static func make(_ e: GameEngine, digest: ReportDigest) -> RecapSummary {
        let cur: Currency = e.homeCurrency
        let report: PeriodReport? = e.reports(digest.kind).first { $0.id == digest.reportID }
        let recap: WeekRecap? = e.weekRecap(kind: digest.kind, id: digest.reportID)
        let headline: Double = recap?.profit ?? digest.netProfit
        let cards: [RecapCardSummary] = report.map { cards(e, $0, recap: recap, headline: headline) } ?? []
        var chapters: [RecapChapter] = []
        var annual: AnnualReportSummary? = nil
        if digest.kind != .week, let recap {
            chapters.append(.month(MonthChapter(movers: recap.movers, extremes: recap.extremeItems)))
        }
        if digest.kind == .year, let recap {
            chapters.append(.year(YearChapter(monthStrip: recap.monthStrip, taxPaid: recap.taxPaid, netWorthChange: recap.netWorthChange, tax: taxLines(e, cur))))
            if let report {
                let year: Int = GameCalendar.year(week: report.lastWeek)
                let company: String = e.state.companies.first?.name ?? ""
                annual = e.annualReports.first { $0.year == year }.map { AnnualReportSummary.make($0, company: company, currencyCode: cur.country.currencyCode) }
            }
        }
        if digest.kind != .week {
            chapters.append(.digest(DigestChapter(changes: digest.changes, risks: digest.risks, decisionsAnswered: digest.decisionsAnswered, decisionsOpen: digest.decisionsOpen)))
        }
        return RecapSummary(
            id: digest.reportID, kind: digest.kind, title: digest.title, range: digest.range, currencyCode: cur.country.currencyCode,
            headline: headline, previous: recap?.previousProfit, vsWord: vsWord(digest.kind), story: recap?.story ?? "",
            cards: cards, chapters: chapters, annual: annual, nextWeekTitle: "Start week \(digest.reportID + 1)",
            offersGrant: digest.kind == .week, goals: [], isReplay: false)
    }

    private static func vsWord(_ kind: ReportKind) -> String {
        switch kind {
        case .week: return "last week"
        case .month: return "last month"
        case .year: return "last year"
        }
    }

    private static func taxLines(_ e: GameEngine, _ cur: Currency) -> [TaxLine] {
        guard let b = e.lastTaxAssessment(), e.state.week - b.week <= 8 else { return [] }
        return TaxExplainer.lines(b, country: e.context.homeCountry(e.state)) { (v: Double) -> String in cur.compact(v) }
    }

    private static func cards(_ e: GameEngine, _ r: PeriodReport, recap: WeekRecap?, headline: Double) -> [RecapCardSummary] {
        var out: [RecapCardSummary] = []
        if r.companies.count > 1, let best = r.best {
            out.append(RecapCardSummary(id: "best", title: best.pnl.netProfit < 0 ? "Smallest loss" : "Best business", line: best.name, figure: best.pnl.netProfit, figureKind: .change,
                                        crest: .file("trade.\(best.tradeID)"), isRecord: false))
        } else {
            out.append(RecapCardSummary(id: "best", title: "Sales", line: "Your company", figure: r.group.pnl.revenue, figureKind: .amount,
                                        crest: nil, isRecord: false))
        }
        if let cost = r.group.pnl.costLines.max(by: { $0.amount < $1.amount }), cost.amount > 0 {
            out.append(RecapCardSummary(id: "cost", title: "Biggest cost", line: cost.label, figure: cost.amount, figureKind: .cost, crest: nil, isRecord: false))
        }
        let hired: Int = r.group.hired
        let left: Int = r.group.left
        let change: String = hired == 0 && left == 0 ? "No change" : "\(hired) hired · \(left) left"
        out.append(RecapCardSummary(id: "team", title: "Team", line: change + " · Wages", figure: r.group.pnl.wages, figureKind: .cost, crest: nil, isRecord: false))
        let health: [CompanyHealth] = e.state.liveCompanies.map { e.companyHealth($0) }
        if let weeks = health.compactMap({ (h: CompanyHealth) -> Int? in h.cashLastsWeeks }).min() {
            out.append(RecapCardSummary(id: "runway", title: "Cash runway", line: CompanyFigures.runwayText(weeks: Double(weeks)),
                                        figure: r.group.cashEnd, figureKind: .amount, crest: nil, isRecord: false))
        } else {
            out.append(RecapCardSummary(id: "cash", title: "Cash", line: "In the bank", figure: r.group.cashEnd, figureKind: .amount, crest: nil, isRecord: false))
        }
        if let record = recap?.record {
            out.append(RecapCardSummary(id: "records", title: "Record", line: record, figure: headline, figureKind: .change, crest: nil, isRecord: true))
        }
        return Array(out.prefix(6))
    }

    func replaying() -> RecapSummary {
        var copy: RecapSummary = self
        copy.isReplay = true
        return copy
    }
}
