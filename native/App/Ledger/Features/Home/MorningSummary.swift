import Foundation
import Countries
import GameCore
import Simulation

struct MorningSummary: Equatable, Sendable, Identifiable {
    struct Best: Equatable, Sendable {
        var name: String
        var crest: MBArtKey?
        var sales: Int
    }

    var id: Int
    var dateTitle: String
    var currencyCode: String
    var moneyIn: Double
    var moneyOut: Double
    var best: Best?
    var comingLine: String
    var comingWhen: String
    var needsCount: Int
    var needsLine: String
    var cashLow: Bool
    var lines: [String]
    var isQuiet: Bool
    var bestDay: Bool
    var mood: MBManagerMood
    var managerLine: String

    static func make(_ r: DayResult) -> MorningSummary? {
        guard r.digest == nil, !r.outcome.completedWeek, !r.outcome.gameOver else { return nil }
        let e: GameEngine = r.engine
        let cur: Currency = e.homeCurrency
        let net: Double = r.daily.moneyIn - r.daily.moneyOut
        let live: [Company] = e.state.liveCompanies
        var best: Best? = nil
        if r.daily.sales > 0 {
            if live.count == 1, let co = live.first {
                best = Best(name: co.name, crest: .file("trade.\(co.type)"), sales: r.daily.sales)
            } else if let name = r.daily.bestCompany, r.daily.bestSales > 0 {
                let co: Company? = live.first { $0.name == name }
                best = Best(name: name, crest: co.map { MBArtKey.file("trade.\($0.type)") }, sales: r.daily.bestSales)
            }
        }
        var comingLine: String = "The week closes"
        var comingWhen: String = "In \(6 - e.state.day) days"
        if SessionHooks.cliffhanger(e.state), let exp = e.needsYou.compactMap({ $0.expiresWeek }).min() {
            let weeks: Int = exp - e.state.week
            comingLine = "A decision expires"
            comingWhen = weeks <= 0 ? "This week" : weeks == 1 ? "In 1 week" : "In \(weeks) weeks"
        } else if e.state.day == 5 {
            comingWhen = "Tomorrow"
        }
        let decisions: Int = e.needsYou.count
        let needs: Int = decisions + e.payrollAlerts().count
        let needsLine: String = needs == 0 ? "Nothing waits" : decisions == 0 ? "Payroll is late" : decisions == 1 ? "1 decision" : "\(decisions) decisions"
        var raw: [String] = []
        if let p = r.payment { raw.append("Payments of \(cur.display(abs(p.amount))) from \(p.from)") }
        if r.debtAfter - r.debtBefore < -0.5 { raw.append("Loans repaid by \(cur.display(r.debtBefore - r.debtAfter))") }
        raw += r.daily.handled.prefix(1)
        raw += r.daily.wentWell.prefix(2)
        raw += r.daily.staffMessages.prefix(1)
        if let t = r.daily.newInboxTitle { raw.append("\(t) in the Inbox") }
        if r.daily.bestDayOfWeek { raw.append("Best day of the week so far") }
        let lines: [String] = Array(dedup(raw).prefix(3))
        let nw: [Double] = e.dayHistory.netWorth
        let diffs: [Double] = nw.count < 2 ? [] : Array(zip(nw.dropFirst(), nw).map { $0 - $1 }.suffix(7))
        let avg: Double = diffs.isEmpty ? 0 : diffs.reduce(0, +) / Double(diffs.count)
        let quiet: Bool = needs == 0 && lines.isEmpty && abs(net - avg) <= 0.1 * abs(avg)
        let mood: MBManagerMood = MBManagerMood.forDay(net: net, average: avg, cashLow: r.turnedTight, bestDay: r.daily.bestDayOfWeek)
        let managerLine: String
        switch mood {
        case .worried: managerLine = r.turnedTight ? "Cash is running low." : "A rough day."
        case .celebrating: managerLine = r.daily.bestDayOfWeek ? "Best day of the week." : "A great day."
        case .happy: managerLine = "A steady day."
        }
        return MorningSummary(id: e.state.week * 7 + e.state.day, dateTitle: r.daily.dateLabel, currencyCode: cur.country.currencyCode,
                              moneyIn: r.daily.moneyIn, moneyOut: r.daily.moneyOut, best: best, comingLine: comingLine, comingWhen: comingWhen,
                              needsCount: needs, needsLine: needsLine, cashLow: r.turnedTight, lines: lines, isQuiet: quiet,
                              bestDay: r.daily.bestDayOfWeek, mood: mood, managerLine: managerLine)
    }

    var net: Double { moneyIn - moneyOut }

    func adding(lines extra: [String]) -> MorningSummary {
        var copy: MorningSummary = self
        copy.lines = Array(Self.dedup(lines + extra).prefix(3))
        return copy
    }

    private static func dedup(_ items: [String]) -> [String] {
        var seen: Set<String> = []
        return items.filter { seen.insert($0).inserted }
    }
}
