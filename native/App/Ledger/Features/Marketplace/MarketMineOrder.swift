import Foundation

enum MarketMineOrder {
    static func newestFirst<Item>(_ items: [Item], daysListed: (Item) -> Int, number: (Item) -> Int) -> [Item] {
        items.enumerated().sorted { (a: (offset: Int, element: Item), b: (offset: Int, element: Item)) -> Bool in
            let left: (Int, Int, Int) = (daysListed(a.element), -number(a.element), a.offset)
            let right: (Int, Int, Int) = (daysListed(b.element), -number(b.element), b.offset)
            return left < right
        }.map { $0.element }
    }

    static func isNew(daysListed: Int) -> Bool { daysListed == 0 }

    static func deliveriesTitle(_ count: Int) -> String { count == 1 ? "1 delivery on the way" : "\(count) deliveries on the way" }

    static func deliveriesNext(count: Int, when: String) -> String { (count == 1 ? "It arrives " : "Next one ") + when }

    static func headline(_ count: Int) -> String {
        count == 0 ? "Nothing for sale" : (count == 1 ? "1 thing for sale" : "\(count) things for sale")
    }
}
