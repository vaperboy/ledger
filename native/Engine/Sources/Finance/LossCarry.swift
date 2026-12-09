import Foundation
import GameCore
import Countries

public struct LossCarry: Equatable, Sendable {
    public struct Lot: Equatable, Sendable {
        public var year: Int
        public var amount: Double
        public init(year: Int, amount: Double) { self.year = year; self.amount = amount }
    }

    public var lots: [Lot]

    public init(lots: [Lot] = []) { self.lots = lots }

    public init(json: JSONValue?) {
        lots = (json?.array ?? []).map { Lot(year: $0[0].int, amount: $0[1].double) }
    }

    public var json: JSONValue {
        .array(lots.map { .array([.number(Double($0.year)), .number($0.amount)]) })
    }

    public var total: Double { lots.reduce(0) { $0 + $1.amount } }

    public func usable(against profit: Double, in country: Country) -> Double {
        min(total, Taxes.lossOffsetLimit(profit: profit, in: country))
    }

    public mutating func roll(used: Double, newLoss: Double, year: Int, in country: Country) {
        var remaining = used
        lots.sort { $0.year < $1.year }
        for i in lots.indices where remaining > 0 {
            let take = min(remaining, lots[i].amount)
            lots[i].amount -= take
            remaining -= take
        }
        if newLoss > 0 { lots.append(Lot(year: year, amount: newLoss)) }
        lots = lots.filter { $0.amount > 0.005 && (country.lossYears == 0 || year - $0.year < country.lossYears) }
    }
}
