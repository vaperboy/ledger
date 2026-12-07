import Foundation
import GameCore

public enum SeasonBonusTrack {
    static let file: JSONValue = ContentFile.load("season", "bonus_track")

    public static var xpPerStep: Int { max(1, file["xpPerStep"].int) }
    public static var boxEvery: Int { max(1, file["boxEvery"].int) }

    public struct Prize: Equatable, Sendable {
        public var gold: Int
        public var boxes: Int

        public init(gold: Int = 0, boxes: Int = 0) {
            self.gold = gold
            self.boxes = boxes
        }

        public var isEmpty: Bool { gold <= 0 && boxes <= 0 }

        public static func + (a: Prize, b: Prize) -> Prize { Prize(gold: a.gold + b.gold, boxes: a.boxes + b.boxes) }
    }

    public static func rate(premium: Bool) -> Prize {
        let e: JSONValue = file[premium ? "premium" : "free"]
        return Prize(gold: max(0, e["gold"].int), boxes: max(0, e["boxes"].int))
    }

    public static func isBoxStep(_ step: Int) -> Bool { step > 0 && step % boxEvery == 0 }

    public static func prize(step: Int, premium: Bool) -> Prize {
        guard step > 0 else { return Prize() }
        let r: Prize = rate(premium: premium)
        return isBoxStep(step) ? Prize(boxes: r.boxes) : Prize(gold: r.gold)
    }

    public static func prize(after claimed: Int, through reached: Int, premium: Bool) -> Prize {
        guard reached > claimed else { return Prize() }
        return ((max(0, claimed) + 1)...reached).reduce(Prize()) { (sum: Prize, step: Int) -> Prize in sum + prize(step: step, premium: premium) }
    }
}
