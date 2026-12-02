import Foundation
import GameCore
import Countries
import Finance

public enum Vat {
    public static func isExempt(_ co: Company, _ w: World) -> Bool { true }

    public static func rate(_ co: Company, _ bd: Trade, _ w: World) -> Double { 0 }

    public static func input(_ s: inout GameState, companyIndex i: Int, net: Double, data: GameData) {}
}
