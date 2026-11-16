import Foundation
import GameCore
import Countries
import Finance

/// The game has no VAT or sales tax: prices are what customers pay and what suppliers charge. These stay as the single place
/// every sale and purchase asks, so each of them is a plain no-tax case.
public enum Vat {
    /// Always exempt: no company registers for or charges VAT.
    public static func isExempt(_ co: Company, _ w: World) -> Bool { true }

    /// Rate charged on this company's sales: none.
    public static func rate(_ co: Company, _ bd: Trade, _ w: World) -> Double { 0 }

    /// Purchases carry no input tax; the caller posts the net amount itself.
    public static func input(_ s: inout GameState, companyIndex i: Int, net: Double, data: GameData) {}
}
