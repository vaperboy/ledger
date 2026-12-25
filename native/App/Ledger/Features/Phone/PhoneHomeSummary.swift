import Countries
import Events
import GameCore
import Simulation
import Businesses

struct PhoneBillLine: Equatable, Sendable {
    var title: String
    var amount: Double
    var whenText: String
    var isDue: Bool
    var canPay: Bool = true
}

struct PhoneMoverLine: Equatable, Sendable {
    var title: String
    var detail: String
    var text: String
    var isGain: Bool
}

struct PhoneQuestion: Equatable, Sendable {
    var messageID: Int
    var face: MBArtKey?
    var crest: MBArtKey?
    var sender: String
    var title: String
}

enum PhoneHomeWords {
    private static let numbers: [String] = ["no", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten"]

    static func number(_ n: Int) -> String { numbers.indices.contains(n) ? numbers[n] : String(n) }

    static func headline(waiting: Int) -> String {
        if waiting <= 0 { return "All quiet today" }
        return waiting == 1 ? "1 question needs you" : "\(waiting) questions need you"
    }

    static func line(waiting: Int, dueToday: Int) -> String {
        guard waiting > 0 else { return "" }
        if waiting == 1 { return dueToday > 0 ? "It is due today." : "" }
        if dueToday >= waiting { return "They are all due today." }
        let rest: Int = waiting - max(1, dueToday)
        let others: String = rest == 1 ? "The other one is in the Inbox." : "The other \(number(rest)) are in the Inbox."
        guard dueToday > 0 else { return others }
        let first: String = number(dueToday)
        return first.prefix(1).uppercased() + first.dropFirst() + (dueToday == 1 ? " is due today. " : " are due today. ") + others
    }

    static func bankNote(now: Double, before: Double?) -> (words: String, isUp: Bool?) {
        guard let before, abs(now - before) >= 1 else { return ("", nil) }
        return now > before ? ("up this week", true) : ("down this week", false)
    }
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
    var question: PhoneQuestion?
    var waiting: Int = 0
    var dueToday: Int = 0
    var bankNote: String = ""
    var bankIsUp: Bool?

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
            let company: String = o.companyID != 0 ? (e.state.company(o.companyID)?.name ?? "") : ""
            let title: String = company.isEmpty || o.title.contains(company) ? o.title : o.title + ", " + company
            return PhoneBillLine(title: title, amount: o.amount, whenText: when, isDue: o.daysAway <= 0, canPay: o.amount <= e.state.accountBalance)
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
                text = NumberStyle.home.number(m.change * 100, decimals: 1, signed: true) + " points"
            case .investment:
                text = Figures.percentChange(m.relativeChange, decimals: 1)
            }
            let signed: String = text.hasPrefix("-") ? "\u{2212}" + text.dropFirst() : text
            let detail: String = moverDetail(m.kind, m.kind == .marketShare ? m.detail.replacingOccurrences(of: " \u{00B7} ", with: " in ") : m.detail)
            mover = PhoneMoverLine(title: m.title, detail: detail, text: signed, isGain: m.isGain)
        }

        let today: Int = e.state.week * 7 + e.state.day
        let waiting: [Message] = e.needsYou
        let daysLeft: (Message) -> Int = { (m: Message) -> Int in m.expiresWeek.map { $0 * 7 - today } ?? Int.max }
        let first: Message? = waiting.min { (a: Message, b: Message) -> Bool in daysLeft(a) < daysLeft(b) }
        let question: PhoneQuestion? = first.map { (m: Message) -> PhoneQuestion in
            let company: String = m.companyID != 0 ? (e.state.company(m.companyID)?.name ?? "") : ""
            let name: String = m.senderName.isEmpty ? company : m.senderName
            let sender: String = company.isEmpty || name == company ? name : name + ", " + company
            return PhoneQuestion(messageID: m.id, face: m.inboxFace(e).map { MBArtKey.face($0) }, crest: m.senderCrest(e), sender: sender, title: e.displayText(m.title, companyID: m.companyID))
        }
        let before: Double? = e.state.statement.first { $0.week * 7 + $0.day <= today - 7 }?.balanceAfter ?? spark.first
        let note = PhoneHomeWords.bankNote(now: e.state.accountBalance, before: before)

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
            progress: progress,
            question: question,
            waiting: e.pendingDecisionCount,
            dueToday: waiting.filter { daysLeft($0) <= 1 }.count,
            bankNote: note.words,
            bankIsUp: note.isUp
        )
    }
}
