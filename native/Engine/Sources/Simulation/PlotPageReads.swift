import Foundation
import GameCore
import Property

public enum DayLight {
    public static let dayFrom = 7
    public static let nightFrom = 19

    public static func isDay(hour: Int) -> Bool { hour >= dayFrom && hour < nightFrom }

    public static func isDay(_ date: Date, calendar: Calendar = .current) -> Bool { isDay(hour: calendar.component(.hour, from: date)) }
}

public extension GameEngine {
    func plotPaid(_ ref: AssetRef) -> Double? {
        guard let plot = state.plot(ref) else { return nil }
        guard let land = state.paymentContracts.last(where: { $0.subject == .plot && $0.assets.contains(ref) }) else { return plot.price }
        return land.isOpen ? nil : land.contractPrice
    }
}
