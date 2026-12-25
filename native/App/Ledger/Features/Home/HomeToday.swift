import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

enum HomePart: String, CaseIterable, Identifiable, Sendable {
    case shortcuts, profit, businesses, offer, today

    var id: String { rawValue }
}

extension HomeSummary {
    var parts: [HomePart] {
        let starting: Bool = firstSteps?.asksForFirstBusiness == true
        return HomePart.allCases.filter { (part: HomePart) -> Bool in
            switch part {
            case .shortcuts, .offer: return true
            case .profit: return trading && !starting
            case .businesses: return !companies.isEmpty && !starting
            case .today: return (today.trade != nil || !today.lines.isEmpty) && !starting
            }
        }
    }
}

struct HomeTodaySummary: Equatable, Sendable {
    enum Kind: String, Sendable { case supply, trading, weather, delivery, team }

    struct Line: Equatable, Sendable, Identifiable {
        var kind: Kind
        var title: String
        var detail: String
        var tone: Int = 0
        var icon: MBIcon
        var companyID: Int = 0
        var id: String { kind.rawValue }
    }

    var lines: [Line] = []
    var trade: Line? = nil
    var profit: Double = 0
    var mood: String = ""
    var change: Double = 0
    var dayText: String = ""
    var cashIn: Double = 0
    var cashOut: Double = 0
    var bankDate: String = ""
    var contractsPaid: Double = 0

    static let shownDeliveries = 3

    static func make(_ e: GameEngine) -> HomeTodaySummary {
        let moved: (moneyIn: Double, moneyOut: Double) = money(e)
        let trade: Line? = trading(e)
        let last: Double = e.recentDayProfits.last ?? 0
        let before: DayBefore? = e.dayBefore
        return HomeTodaySummary(lines: [supply(e), delivery(e), weather(e), team(e)].compactMap { (line: Line?) -> Line? in line },
                                trade: trade, profit: last, mood: HomeDayWords.dayMood(profit: last, before: before?.profit),
                                change: before?.change ?? 0, dayText: e.shortDay,
                                cashIn: moved.moneyIn, cashOut: moved.moneyOut, bankDate: bankDate(e), contractsPaid: paidContracts(e))
    }

    static func moneyWords(cashIn: String, cashOut: String, contracts: String?, lost: Bool) -> String {
        let moved: String = "Bank: " + cashIn + " in, " + cashOut + " out."
        guard let contracts else { return moved }
        return moved + " " + contracts + " was contracts, not part of the " + (lost ? "loss." : "result.")
    }

    private static func paidContracts(_ e: GameEngine) -> Double {
        e.state.paymentContracts.filter { (c: PaymentContract) -> Bool in c.paidOnDay == e.state.contractDay }
            .reduce(0) { (sum: Double, c: PaymentContract) -> Double in sum + max(0, c.paidThatDay) }
    }

    static func dayWords(_ days: Int) -> String { days <= 0 ? "today" : (days == 1 ? "tomorrow" : "in \(days) days") }

    static func orderTitle(_ short: [(name: String, orderByDays: Int)]) -> String? {
        guard let first = short.min(by: { $0.orderByDays < $1.orderByDays }) else { return nil }
        let when: String = dayWords(first.orderByDays)
        return short.count == 1 ? "Order " + first.name.lowercased() + " " + when : "\(short.count) things to order " + when
    }

    static func orderTitle(_ alerts: [SupplyOutlook]) -> String? {
        orderTitle(alerts.flatMap(\.short).map { (l: SupplyLine) -> (name: String, orderByDays: Int) in (name: l.name, orderByDays: l.orderByDays) })
    }

    static func supply(_ e: GameEngine) -> Line? {
        let alerts: [SupplyOutlook] = e.supplyAlerts()
        guard let title: String = orderTitle(alerts), let first = alerts.first,
              let line = first.short.min(by: { $0.runsOutInDays < $1.runsOutInDays }) else { return nil }
        let what: String = alerts.flatMap(\.short).count == 1 ? "it" : line.name.lowercased()
        return Line(kind: .supply, title: title, detail: first.companyName + ": " + what + " runs out " + dayWords(line.runsOutInDays),
                    tone: -1, icon: .warning, companyID: first.companyID)
    }

    private static func newestBankLine(_ e: GameEngine) -> StatementLine? {
        e.state.statement.max { (a: StatementLine, b: StatementLine) -> Bool in a.week * 7 + a.day < b.week * 7 + b.day }
    }

    static func bankDate(_ e: GameEngine) -> String {
        guard let line = newestBankLine(e) else { return "" }
        return HomeDateSight.dayMonth(GameCalendar.dateString(week: line.week, dayOffset: line.day))
    }

    static func money(_ e: GameEngine) -> (moneyIn: Double, moneyOut: Double) {
        guard let newest = newestBankLine(e) else { return (0, 0) }
        let latest: Int = newest.week * 7 + newest.day
        var inflow: Double = 0
        var outflow: Double = 0
        for l in e.state.statement where l.week * 7 + l.day == latest {
            if l.amount > 0 { inflow += l.amount } else { outflow -= l.amount }
        }
        return (inflow, outflow)
    }

    static func trading(_ e: GameEngine) -> Line? {
        guard let last = e.recentDayProfits.last else { return nil }
        let currency: Currency = e.homeCurrency
        let detail: String = e.dayBefore.map { (b: DayBefore) -> String in
            comparison(change: b.change, amount: currency.amount(abs(b.change)), weekday: b.weekday)
        } ?? "Across your businesses"
        return Line(kind: .trading, title: tradingTitle(last, amount: currency.amount(abs(last))), detail: detail,
                    tone: last > 0.5 ? 1 : (last < -0.5 ? -1 : 0), icon: last < -0.5 ? .chartDown : .chartUp)
    }

    static func comparison(change: Double, amount: String, weekday: String) -> String {
        if abs(change) < 0.5 { return "The same as " + weekday + "." }
        return amount + (change > 0 ? " better than " : " worse than ") + weekday + "."
    }

    static func tradingTitle(_ profit: Double, amount: String) -> String {
        if abs(profit) < 0.5 { return "Today you broke even" }
        return (profit > 0 ? "Today you made " : "Today you lost ") + amount
    }

    static func listed(_ words: [String]) -> String {
        guard words.count > 1, let last = words.last else { return words.first ?? "" }
        return words.dropLast().joined(separator: ", ") + " and " + last
    }

    static func deliveryText(_ groups: [(company: String, goods: [String])]) -> String {
        var room: Int = shownDeliveries
        var hidden: Int = 0
        var parts: [String] = []
        for group in groups {
            let shown: [String] = Array(group.goods.prefix(room))
            room -= shown.count
            hidden += group.goods.count - shown.count
            if !shown.isEmpty { parts.append(listed(shown) + " for " + group.company) }
        }
        return parts.joined(separator: "; ") + (hidden > 0 ? " and \(hidden) more goods" : "")
    }

    static func goodWords(count: Int, unit: String, name: String) -> String {
        let plain: Bool = unit.isEmpty || unit == "pcs"
        return count.whole + (plain ? "" : " " + unit) + " " + name.lowercased()
    }

    static func deliveryTitle(_ count: Int) -> String {
        count == 1 ? "1 delivery on the way" : "\(count) deliveries on the way"
    }

    static func delivery(_ e: GameEngine) -> Line? {
        var groups: [(company: String, goods: [String])] = []
        var first: Int = 0
        for co in e.state.liveCompanies where co.status == .open {
            let goods: [String] = e.supplierGoods(companyID: co.id).filter { $0.inTransit > 0 }
                .map { goodWords(count: $0.inTransit, unit: $0.unitName, name: $0.name) }
            guard !goods.isEmpty else { continue }
            groups.append((company: co.name, goods: goods))
            if first == 0 { first = co.id }
        }
        guard !groups.isEmpty else { return nil }
        let total: Int = groups.reduce(0) { $0 + $1.goods.count }
        return Line(kind: .delivery, title: deliveryTitle(total), detail: deliveryText(groups), icon: .truck, companyID: first)
    }

    static func weatherWords(company: String, weather: Double, tourists: Double) -> (text: String, tone: Int)? {
        let both: Double = WeatherEvents.customers(weather: weather, tourists: tourists)
        guard abs(both - 1) >= 0.03 else { return nil }
        let cause: String = abs(tourists - 1) >= 0.03 ? "the weather and tourists" : "the weather"
        return (company + ": customers " + WeatherText.pct(both) + " from " + cause, both > 1 ? 1 : -1)
    }

    static func weather(_ e: GameEngine) -> Line? {
        guard Gates.isOpen(.weather, e.state, data: e.data) else { return nil }
        let code: String = e.state.homeCountryCode
        let now = e.weatherForecast(countryCode: code).now
        let title: String = WeatherText.word(now.kind) + ", " + WeatherText.deg(now.temperature) + " in " + WeatherCity.name(e, code)
        var detail: String = "Usual trade for your businesses"
        var tone: Int = 0
        for co in e.state.liveCompanies where co.status == .open {
            guard let line = e.weatherLine(companyID: co.id),
                  let words = weatherWords(company: co.name, weather: line.weather, tourists: line.tourists) else { continue }
            detail = words.text
            tone = words.tone
            break
        }
        return Line(kind: .weather, title: title, detail: detail, tone: tone, icon: WeatherText.icon(now.kind))
    }

    static func team(_ e: GameEngine) -> Line? {
        let handled: [Message] = e.state.messages.filter { (m: Message) -> Bool in
            !m.handledBy.isEmpty && !m.title.isEmpty && m.week == e.state.week && m.arrivedDay == e.state.day
        }
        guard let newest = handled.max(by: { (a: Message, b: Message) -> Bool in a.id < b.id }) else { return nil }
        let company: String = e.state.company(newest.companyID)?.name ?? ""
        var detail: String = "By " + newest.handledBy + (company.isEmpty ? "" : " for " + company)
        if handled.count > 1 { detail += ". \(handled.count - 1) more today" }
        return Line(kind: .team, title: newest.title, detail: detail, icon: .team, companyID: newest.companyID)
    }
}

struct HomeTodayCard: View {
    let summary: HomeTodaySummary
    let look: PlayerLook
    @Environment(GameStore.self) private var store
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            header
            if let trade = summary.trade { figure(trade) }
            if summary.cashIn > 0 || summary.cashOut > 0 { money }
            ForEach(Array(summary.lines.enumerated()), id: \.element.id) { (i: Int, line: HomeTodaySummary.Line) in
                if i > 0 { Rectangle().fill(look.line).frame(height: 1) }
                row(line)
            }
            HomeCityCard(look: look)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("home-today")
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
            Text("Today").mbText(.momentTitle, color: look.ink).accessibilityAddTraits(.isHeader)
            Text(summary.dayText).mbText(.caption, color: look.soft).lineLimit(1).minimumScaleFactor(0.7)
            Spacer(minLength: MB.Space.s)
            if store.lastDayReport != nil {
                Button {
                    MBHaptics.play(.tick)
                    store.reopenDayReport()
                } label: {
                    Text("Day report \u{203A}").mbText(.buttonS, color: look.accent)
                        .frame(minHeight: MB.Space.touch)
                        .contentShape(Rectangle())
                }
                .buttonStyle(MBPressStyle())
                .accessibilityIdentifier("home-day-report")
            }
        }
    }

    private func figure(_ trade: HomeTodaySummary.Line) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if let currency = store.engine?.homeCurrency {
                Text(currency.change(summary.profit))
                    .mbText(.displayFigure, color: look.money(summary.profit))
                    .contentTransition(.numericText(value: summary.profit))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
            }
            (Text(summary.mood + " ") + Text(mark).foregroundStyle(summary.change > 0 ? look.gain : look.loss) + Text(trade.detail))
                .mbText(.body, color: look.ink)
                .lineLimit(type.isAccessibilitySize ? 5 : 2)
                .fixedSize(horizontal: false, vertical: true)
                .multilineTextAlignment(.leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(trade.title + ". " + trade.detail)
        .accessibilityIdentifier("home-today-trading")
    }

    private var mark: String {
        if abs(summary.change) < 0.5 { return "" }
        return summary.change > 0 ? "\u{25B2} " : "\u{25BC} "
    }

    @ViewBuilder private var money: some View {
        if let currency = store.engine?.homeCurrency {
            Text(HomeTodaySummary.moneyWords(cashIn: currency.amount(summary.cashIn), cashOut: currency.amount(summary.cashOut),
                                             contracts: summary.contractsPaid > 0 ? currency.amount(summary.contractsPaid) : nil, lost: summary.profit < -0.5))
                .mbText(.caption, color: look.soft)
                .fixedSize(horizontal: false, vertical: true)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier("home-money")
        }
    }

    private func row(_ line: HomeTodaySummary.Line) -> some View {
        Button {
            MBHaptics.play(.tick)
            open(line)
        } label: {
            HStack(spacing: MB.Space.m) {
                MBIconView(line.icon, size: MB.Icon.m, color: line.tone > 0 ? look.gain : (line.tone < 0 ? look.loss : look.second))
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(look.tile))
                VStack(alignment: .leading, spacing: 0) {
                    Text(line.title).mbText(.bodyStrong, color: look.ink).lineLimit(type.isAccessibilitySize ? 4 : 2)
                    Text(line.detail).mbText(.caption, color: look.soft).lineLimit(type.isAccessibilitySize ? 4 : 2)
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                MBIconView(.chevron, size: MB.Icon.s, color: look.soft)
            }
            .padding(.vertical, MB.Space.s)
            .frame(minHeight: MB.Space.touch)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("home-today-" + line.kind.rawValue)
    }

    private func open(_ line: HomeTodaySummary.Line) {
        switch line.kind {
        case .supply: store.openCompany(line.companyID, section: .suppliers)
        case .trading: break
        case .weather: store.openApp(.inbox, tab: .news, request: .newsWeather)
        case .delivery: store.push(.company(line.companyID))
        case .team:
            if line.companyID != 0 { store.push(.company(line.companyID)) } else { store.openApp(.inbox) }
        }
    }
}
