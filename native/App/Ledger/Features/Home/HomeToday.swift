import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

enum HomePart: String, CaseIterable, Identifiable, Sendable {
    case shortcuts, businesses, offer, today, goal, season

    var id: String { rawValue }
}

extension HomeSummary {
    var parts: [HomePart] {
        let starting: Bool = firstSteps?.asksForFirstBusiness == true
        return HomePart.allCases.filter { (part: HomePart) -> Bool in
            switch part {
            case .shortcuts, .offer: return true
            case .businesses: return !companies.isEmpty && !starting
            case .today: return (today.trade != nil || !today.lines.isEmpty) && !starting
            case .goal: return goal != nil && !starting
            case .season: return season != nil && !starting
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

struct HomeGoalSummary: Equatable, Sendable {
    var title: String
    var progress: String
    var fraction: Double
    var ready: Bool
    var xp: Int
    var gold: Int
    var entry: PlayMissions.Entry

    var heading: String { (ready ? "Goal done: " : "Next goal: ") + title }

    var reward: String { gold > 0 ? "+\(gold) gold and \(xp) XP" : "+\(xp) XP" }

    var detail: String { ready ? reward : progress + ", " + reward }

    var line: String { ready ? "Done: " + reward : detail }

    static func pick(_ entries: [PlayMissions.Entry]) -> PlayMissions.Entry? {
        let open: [PlayMissions.Entry] = entries.filter { (m: PlayMissions.Entry) -> Bool in !m.claimed }
        return open.first { (m: PlayMissions.Entry) -> Bool in m.ready }
            ?? open.max { (a: PlayMissions.Entry, b: PlayMissions.Entry) -> Bool in a.fraction < b.fraction }
    }

    static func make(_ e: GameEngine) -> HomeGoalSummary? {
        guard let m = pick(e.missionEntries(.day)) ?? pick(e.missionEntries(.week)) else { return nil }
        let currency: Currency = e.homeCurrency
        let words: String = MissionCardSummary.words(progress: m.progress, target: m.target, money: m.money) { (v: Double) -> String in currency.amount(v) }
        return HomeGoalSummary(title: m.title, progress: words, fraction: m.fraction, ready: m.ready, xp: m.xp, gold: m.gold, entry: m)
    }
}

struct HomeSeasonSummary: Equatable, Sendable {
    var number: Int
    var tier: Int
    var tiers: Int
    var fraction: Double
    var daysLeft: Int
    var nextTier: Int
    var nextID: String
    var nextTitle: String
    var nextKind: String = ""

    var detail: String {
        let days: String = RealTimeWords.daysLeft(daysLeft)
        guard !nextTitle.isEmpty else { return days }
        let named: Bool = nextKind.isEmpty || nextTitle.localizedCaseInsensitiveContains(nextKind)
        return "Next reward: " + nextTitle + (named ? "" : " " + nextKind.lowercased()) + ". " + days
    }

    static func kindWords(_ reward: SeasonReward) -> String {
        switch reward.kind {
        case .gold, .box, .xp: return ""
        default: return reward.kindLabel
        }
    }

    static func make(_ pass: SeasonPass, today: Int) -> HomeSeasonSummary? {
        let left: Int = pass.daysLeft(today: today)
        guard left > 0 else { return nil }
        var nextTier: Int = 0
        var next: SeasonReward?
        var tier: Int = pass.tier + 1
        while next == nil && tier <= SeasonPass.tierCount {
            if let reward = pass.reward(.free, tier: tier) ?? pass.reward(.premium, tier: tier) {
                next = reward
                nextTier = tier
            }
            tier += 1
        }
        let fraction: Double = pass.isComplete ? 1 : (Double(pass.tier) + pass.tierProgress) / Double(SeasonPass.tierCount)
        return HomeSeasonSummary(number: pass.seasonNumber, tier: pass.tier, tiers: SeasonPass.tierCount, fraction: min(1, max(0, fraction)),
                                 daysLeft: left, nextTier: nextTier, nextID: next?.id ?? "", nextTitle: next?.title ?? "",
                                 nextKind: next.map { (r: SeasonReward) -> String in kindWords(r) } ?? "")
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
        Button {
            MBHaptics.play(.tick)
            store.openApp(.profile, request: .stats)
        } label: {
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
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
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
            Button {
                MBHaptics.play(.tick)
                store.openApp(.bank)
            } label: {
                Text(HomeTodaySummary.moneyWords(cashIn: currency.amount(summary.cashIn), cashOut: currency.amount(summary.cashOut),
                                                 contracts: summary.contractsPaid > 0 ? currency.amount(summary.contractsPaid) : nil, lost: summary.profit < -0.5))
                    .mbText(.caption, color: look.soft)
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, minHeight: MB.Space.touch, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(MBPressStyle())
            .accessibilityHint("Opens the bank")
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
        case .trading: store.openApp(.profile, request: .stats)
        case .weather: store.openApp(.inbox, tab: .news)
        case .delivery: store.push(.company(line.companyID))
        case .team:
            if line.companyID != 0 { store.push(.company(line.companyID)) } else { store.openApp(.inbox) }
        }
    }
}

private struct HomeRewardRow<Trailing: View>: View {
    let look: PlayerLook
    let title: String
    let detail: String
    var mark: ClockMark? = nil
    let fraction: Double
    let reward: Unlockable?
    let identifier: String
    let action: () -> Void
    @ViewBuilder let trailing: () -> Trailing
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        HStack(spacing: MB.Space.s) {
            Button {
                MBHaptics.play(.tick)
                action()
            } label: {
                HStack(spacing: MB.Space.m) {
                    picture.accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text(title).mbText(.bodyStrong, color: look.ink).lineLimit(type.isAccessibilitySize ? 4 : 2)
                        HStack(alignment: .firstTextBaseline, spacing: MB.Space.xs) {
                            if let mark { ClockMarkView(mark: mark, color: look.soft) }
                            Text(detail).mbText(.caption, color: look.soft).lineLimit(type.isAccessibilitySize ? 4 : 2)
                        }
                    }
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .frame(minHeight: MB.Space.touch)
                .contentShape(Rectangle())
            }
            .buttonStyle(MBPressStyle())
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier(identifier)
            trailing()
        }
        .padding(.vertical, MB.Space.xs)
        .accessibilityElement(children: .contain)
    }

    private var picture: some View {
        Group {
            if let reward {
                RewardPicture(item: reward, size: MB.Space.touch - MB.Space.m)
            } else {
                MBIconView(.trophy, size: MB.Icon.l, color: look.accent)
            }
        }
        .frame(width: MB.Space.touch, height: MB.Space.touch)
        .background(Circle().fill(look.tile))
        .overlay {
            Circle().stroke(look.line, lineWidth: 3)
            Circle().trim(from: 0, to: min(max(fraction, 0), 1))
                .stroke(look.accent, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .padding(MB.Space.xxs)
    }
}

struct HomeGoalCard: View {
    let summary: HomeGoalSummary
    let look: PlayerLook
    @Environment(GameStore.self) private var store

    var body: some View {
        HomeRewardRow(look: look, title: summary.title, detail: summary.line, fraction: summary.fraction,
                      reward: summary.gold > 0 ? .gold(summary.gold) : .xp(summary.xp), identifier: "home-next-goal",
                      action: { store.openGoals(tab: .missions) }) {
            if summary.ready {
                Button("Collect") { claim() }
                    .buttonStyle(MBSecondaryButtonStyle(size: .compact))
                    .fixedSize()
                    .accessibilityLabel("Collect " + summary.title)
                    .accessibilityIdentifier("home-goal-claim")
            }
        }
    }

    private func claim() {
        guard store.claimMission(summary.entry) != nil else { return }
        store.tell("Reward claimed", summary.reward, tone: "good")
    }
}

struct HomeSeasonCard: View {
    let summary: HomeSeasonSummary
    let look: PlayerLook
    @Environment(GameStore.self) private var store

    var body: some View {
        HomeRewardRow(look: look, title: "Season \(summary.number), step \(summary.tier) of \(summary.tiers)", detail: summary.detail, mark: .real,
                      fraction: summary.fraction, reward: LookKit.item(summary.nextID).map { (r: SeasonReward) -> Unlockable in Unlockable(r) },
                      identifier: "home-season", action: { store.openGoals(tab: .pass) }) {
            MBIconView(.chevron, size: MB.Icon.s, color: look.soft).accessibilityHidden(true)
        }
    }
}
