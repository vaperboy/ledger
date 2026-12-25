import Foundation
import GameCore

public enum EconomyPhases {
    public static let demand: [String: Double] = ["boom": 1.05, "steady": 1.0, "slowdown": 0.96, "recession": 0.9]
    static let pull = 0.04

    public static func step(_ now: Double, phase: String) -> Double { now + ((demand[phase] ?? 1) - now) * pull }
}
