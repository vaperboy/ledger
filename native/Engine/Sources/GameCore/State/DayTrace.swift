import Foundation

public struct DayTrace: Sendable, Equatable {
    public var factors: [String: Double] = [:]
    public var weather = ""
    public var weatherRoom = 1.0
    public var shape = 1.0
    public var price = 0.0
    public var unitCost = 0.0
    public var takenPrice = 0.0
    public var sold = 0.0
    public var wanted = 0.0
    public var room = -1.0
    public var shelf = -1.0
    public var lost = 0.0
    public var capacity = 0.0
    public init() {}

    public var limit: Double {
        let r: Double = room < 0 ? .infinity : room
        let s: Double = shelf < 0 ? .infinity : shelf
        return min(r, s)
    }
}
