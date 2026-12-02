import Foundation
import GameCore

public enum FairRules {
    public static let threatScale = 1.0
    public static let rivalSharpness = 1.0
    public static let badEventCapWeeks = 12

    public static func eventRamp(_ balance: Balance, week: Int) -> Double { balance.eventRampMultiplier(week: week) }
}
