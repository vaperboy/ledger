public struct AreaShop: Equatable, Sendable {
    public var trade: String
    public var owner: String
    public var openDays: Int
    public var weeklyCustomers: Int

    public init(trade: String, owner: String, openDays: Int, weeklyCustomers: Int) {
        self.trade = trade
        self.owner = owner
        self.openDays = openDays
        self.weeklyCustomers = weeklyCustomers
    }
}

public struct AreaVote: Codable, Equatable, Sendable {
    public var voter: String
    public var street: String
    public var month: Int

    public init(voter: String, street: String, month: Int) {
        self.voter = voter
        self.street = street
        self.month = month
    }
}

public struct AreaPlaque: Codable, Equatable, Sendable {
    public var street: String
    public var month: Int
    public var votes: Int
}

public enum AreaStreets {
    public static func real(_ shops: [AreaShop], tuning: AreaTuning = .bundled) -> [AreaShop] {
        shops.filter { $0.openDays >= tuning.rise.minOpenDays && $0.weeklyCustomers >= tuning.rise.minWeeklyCustomers }
    }

    public static func liftPercent(_ shop: AreaShop, street: [AreaShop], tuning: AreaTuning = .bundled) -> Int {
        guard !real([shop], tuning: tuning).isEmpty else { return 100 }
        let others = Set(real(street, tuning: tuning).map(\.trade)).subtracting([shop.trade])
        let fitting = tuning.streets.themes.filter { $0.trades.contains(shop.trade) }.map { others.intersection($0.trades).count }.max() ?? 0
        return 100 + min(tuning.streets.liftMost, fitting * tuning.streets.liftPerTrade)
    }

    public static func theme(_ shops: [AreaShop], tuning: AreaTuning = .bundled) -> AreaTuning.Theme? {
        let trading = real(shops, tuning: tuning)
        var best: (theme: AreaTuning.Theme, trades: Int, shops: Int)?
        for theme in tuning.streets.themes {
            let fitting = trading.filter { theme.trades.contains($0.trade) }
            let trades = Set(fitting.map(\.trade)).count
            guard fitting.count >= tuning.streets.nameShops, trades >= tuning.streets.nameTrades else { continue }
            if let found = best, (found.trades, found.shops) >= (trades, fitting.count) { continue }
            best = (theme, trades, fitting.count)
        }
        return best?.theme
    }

    public static func cast(_ vote: AreaVote, into votes: [AreaVote]) -> [AreaVote] {
        votes.filter { !($0.voter == vote.voter && $0.month == vote.month) } + [vote]
    }

    public static func winner(_ votes: [AreaVote], month: Int, streets: Set<String>, tuning: AreaTuning = .bundled) -> AreaPlaque? {
        var last: [String: String] = [:]
        for vote in votes where vote.month == month { last[vote.voter] = vote.street }
        var counts: [String: Int] = [:]
        for street in last.values where streets.contains(street) { counts[street, default: 0] += 1 }
        guard let top = counts.min(by: { ($1.value, $0.key) < ($0.value, $1.key) }), top.value >= tuning.streets.monthVotes else { return nil }
        return AreaPlaque(street: top.key, month: month, votes: top.value)
    }
}
