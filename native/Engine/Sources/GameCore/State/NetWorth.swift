import Foundation

public struct NetWorth: Equatable, Sendable {
    public var personal: Double
    public var crypto: Double
    public var funds: Double
    public var companies: Double
    public var luxury: Double
    public var debt: Double
    public var pendingTax: Double
    public var exchange: Double = 0
    public var heldInBids: Double = 0

    public init(personal: Double, crypto: Double, funds: Double, companies: Double, luxury: Double, debt: Double, pendingTax: Double, exchange: Double = 0, heldInBids: Double = 0) {
        self.personal = personal; self.crypto = crypto; self.funds = funds; self.companies = companies; self.luxury = luxury
        self.debt = debt; self.pendingTax = pendingTax; self.exchange = exchange; self.heldInBids = heldInBids
    }

    public var totalAssets: Double { personal + heldInBids + crypto + funds + companies + luxury + exchange }
    public var total: Double { totalAssets - debt - pendingTax }
    public var investments: Double { crypto + funds + exchange }
}

public struct DayNetWorth: Equatable, Sendable {
    public var week: Int
    public var day: Int
    public var reading: NetWorth
    public init(week: Int, day: Int, reading: NetWorth) { self.week = week; self.day = day; self.reading = reading }
}
