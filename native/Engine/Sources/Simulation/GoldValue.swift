import Foundation
import GameCore
import Countries

public enum GoldValue {
    public static func gameMoney(gold: Double) -> Double { gold * GoldPrices.gameNokPerGold }

    public static func local(gold: Double, currency: Currency) -> Double { gameMoney(gold: gold) / currency.rate }

    public static func gold(gameMoney: Double) -> Double { GoldPrices.gameNokPerGold > 0 ? gameMoney / GoldPrices.gameNokPerGold : 0 }
}
