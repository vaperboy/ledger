import Countries
import GameCore
import Simulation
import Businesses

struct PhoneBillLine: Equatable, Sendable {
    var title: String
    var amount: Double
    var whenText: String
    var isDue: Bool
}

struct PhoneMoverLine: Equatable, Sendable {
    var title: String
    var detail: String
    var text: String
    var isGain: Bool
}

struct PhoneHomeSummary: ScreenSummary {
    var dayTitle: String
    var dayLine: String
    var daySpoken: String
    var currency: Currency
    var balance: Double
    var balanceSpark: [Double]
    var bill: PhoneBillLine?
    var mover: PhoneMoverLine?
    var gates: [PhoneApp: GateVisibility]
    var progress: [PhoneApp: Double]

    static func dayLine(_ day: Int) -> String { "Day \(day + 1) of this week" }

    static func moverDetail(_ kind: MarketMover.Kind, _ detail: String) -> String {
        switch kind {
        case .marketShare: return "Your share of customers, " + detail
        case .investment: return "Your investment, " + detail
        }
    }

    static func make(_ e: GameEngine) -> PhoneHomeSummary {
        let d = GameCalendar.date(week: e.state.week, dayOffset: e.state.day)
        let shortDays: [String] = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
        let longDays: [String] = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]
        let shortMonths: [String] = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
        let longMonths: [String] = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]

        var days: [Int] = []
        var byDay: [Int: Double] = [:]
        for line in e.state.statement {
            let key: Int = line.week * 7 + line.day
            if byDay[key] == nil {
                if days.count >= 14 { break }
                byDay[key] = line.balanceAfter
                days.append(key)
            }
        }
        let spark: [Double] = days.reversed().compactMap { (k: Int) -> Double? in byDay[k] }

        let bill: PhoneBillLine? = e.financeOverview().upcoming.first.map { (o) -> PhoneBillLine in
            let when: String = o.daysAway <= 0 ? "today" : (o.daysAway == 1 ? "tomorrow" : "in \(o.daysAway) days")
            return PhoneBillLine(title: o.title, amount: o.amount, whenText: when, isDue: o.daysAway <= 1)
        }

        var gates: [PhoneApp: GateVisibility] = [:]
        var progress: [PhoneApp: Double] = [:]
        for app in PhoneApp.launcher {
            let gate: GateVisibility = app.launcherState(e)
            gates[app] = gate
            if gate.lockText != nil, let f = app.launcherFeature { progress[app] = LevelGates.progress(f, e.state).fraction }
        }

        var mover: PhoneMoverLine?
        if gates[.market] == .open, let m = e.marketMovers(limit: 1).first {
            let text: String
            switch m.kind {
            case .marketShare:
                text = NumberStyle.home.number(m.change * 100, decimals: 1, signed: true) + "%"
            case .investment:
                text = Figures.percentChange(m.relativeChange, decimals: 1)
            }
            let signed: String = text.hasPrefix("-") ? "\u{2212}" + text.dropFirst() : text
            mover = PhoneMoverLine(title: m.title, detail: moverDetail(m.kind, m.detail), text: signed, isGain: m.isGain)
        }

        return PhoneHomeSummary(
            dayTitle: "\(shortDays[d.weekday % 7]) \(d.day) \(shortMonths[d.month % 12])",
            dayLine: dayLine(e.state.day),
            daySpoken: "\(longDays[d.weekday % 7]) \(d.day) \(longMonths[d.month % 12]), \(dayLine(e.state.day).lowercased())",
            currency: e.homeCurrency,
            balance: e.state.accountBalance,
            balanceSpark: spark,
            bill: bill,
            mover: mover,
            gates: gates,
            progress: progress
        )
    }
}
