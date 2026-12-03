import Foundation

public struct DayMods: Equatable, Sendable {
    public var arrivals: Double
    public var minArrivals: Double
    public var priceFactor: Double
    public var roomFactor: Double
    public var shelfAdd: Double
    public var fillStock: Bool

    public init(arrivals: Double = 0, minArrivals: Double = 0, priceFactor: Double = 1, roomFactor: Double = 1, shelfAdd: Double = 0, fillStock: Bool = false) {
        self.arrivals = arrivals
        self.minArrivals = minArrivals
        self.priceFactor = priceFactor
        self.roomFactor = roomFactor
        self.shelfAdd = shelfAdd
        self.fillStock = fillStock
    }

    public static let none = DayMods()

    public func adding(_ o: DayMods) -> DayMods {
        DayMods(arrivals: arrivals + o.arrivals, minArrivals: minArrivals + o.minArrivals, priceFactor: priceFactor * o.priceFactor,
                roomFactor: roomFactor * o.roomFactor, shelfAdd: shelfAdd + o.shelfAdd, fillStock: fillStock || o.fillStock)
    }
}

public struct DayFigures: Equatable, Sendable {
    public var units: Double
    public var revenue: Double
    public var gross: Double
    public var lost: Double

    public init(units: Double = 0, revenue: Double = 0, gross: Double = 0, lost: Double = 0) {
        self.units = units
        self.revenue = revenue
        self.gross = gross
        self.lost = lost
    }
}

public struct DayPlan: Sendable {
    public var move: DayMods
    public var visit: DayMods
    public var options: [DayOptionMods]

    public init(move: DayMods, visit: DayMods, options: [DayOptionMods]) {
        self.move = move
        self.visit = visit
        self.options = options
    }
}

public struct DayOptionMods: Sendable {
    public var id: String
    public var mods: DayMods

    public init(id: String, mods: DayMods) {
        self.id = id
        self.mods = mods
    }
}

public struct TradeDay: Sendable {
    public var figures: [Int: DayFigures] = [:]
    public var reports: [Int: TradeDayReport] = [:]

    public init() {}
}

public struct TradeDayReport: Sendable {
    public var base: DayFigures
    public var withMove: DayFigures
    public var actual: DayFigures
    public var options: [String: DayFigures]

    public init(base: DayFigures, withMove: DayFigures, actual: DayFigures, options: [String: DayFigures]) {
        self.base = base
        self.withMove = withMove
        self.actual = actual
        self.options = options
    }
}
