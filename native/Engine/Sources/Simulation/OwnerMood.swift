import Foundation
import GameCore

public enum OwnerMood: String, Sendable {
    case calm, smile, proud, worried

    static let daysForRecord = 8

    public static func of(moneyTrouble: Bool, today: Int, milestoneDay: Int?, dayProfits: [(day: Int, profit: Double)]) -> OwnerMood {
        if moneyTrouble { return .worried }
        if let milestoneDay, today - milestoneDay <= 1, today >= milestoneDay { return .proud }
        if dayProfits.count >= daysForRecord, let last = dayProfits.last, today - last.day <= 1, last.profit > 0,
           dayProfits.dropLast().allSatisfy({ last.profit > $0.profit }) { return .smile }
        return .calm
    }
}

public extension GameEngine {
    var ownerMood: OwnerMood {
        let totals = DayPayoff.store(state)["t"].array.map { (day: $0["d"].int, profit: $0["p"].double) }
        return OwnerMood.of(moneyTrouble: state.gameOver != nil || moneyTroubleOpen, today: state.week * 7 + state.day,
                            milestoneDay: milestoneProgress.reached.last?.day, dayProfits: totals)
    }
}
