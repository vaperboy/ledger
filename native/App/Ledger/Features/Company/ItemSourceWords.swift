import Foundation
import GameCore
import Businesses

enum ItemSourceWords {
    static func goods(_ names: [String]) -> String {
        guard let first = names.first else { return "Goods" }
        let head: String = first.prefix(1).uppercased() + first.dropFirst()
        switch names.count {
        case 1: return head
        case 2: return "\(head) and \(names[1].lowercased())"
        default: return "\(head), \(names[1].lowercased()) and more"
        }
    }

    static func delivery(_ s: ItemSource, local: Bool) -> String {
        if local { return s.localDays <= 1 ? "Made nearby, fresh every day" : "Made nearby, \(s.localDays) days" }
        return "\(s.usualIsImport ? "From abroad" : "From your supplier"), \(s.usualDays) days"
    }

    static func effect(_ s: ItemSource, local: Bool) -> String {
        guard local else { return "Costs less. You need stock in store." }
        let points: Int = Int(s.localQuality.rounded())
        return points >= 1 ? "Better quality, about \(points.countText("point")) more for the company." : "Slightly better quality."
    }
}
