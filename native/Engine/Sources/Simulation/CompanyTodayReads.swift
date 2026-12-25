import GameCore
import Finance
import Businesses
import Employees

public struct CompanyWeekMoney: Equatable, Sendable {
    public var cameIn: Double
    public var wentOut: Double
    public var left: Double

    public init(cameIn: Double, wentOut: Double, left: Double) {
        self.cameIn = cameIn
        self.wentOut = wentOut
        self.left = left
    }
}

public struct OfferWords: Equatable, Sendable {
    public var title: String
    public var one: String
    public var many: String

    public init(title: String, one: String, many: String) {
        self.title = title
        self.one = one
        self.many = many
    }
}

public struct SalesNeed: Equatable, Sendable {
    public var sold: Double
    public var needed: Int

    public init(sold: Double, needed: Int) {
        self.sold = sold
        self.needed = needed
    }
}

public struct SupplyShortage: Equatable, Sendable {
    public var names: [String]
    public var days: Int

    public init(names: [String], days: Int) {
        self.names = names
        self.days = days
    }
}

public extension GameEngine {
    static let menuTradeIDs: Set<String> = ["cafe", "restaurant", "foodtruck", "bakery", "pub", "icecream", "nightclub", "brewery", "vineyard"]
    static let serviceTradeIDs: Set<String> = ["cleaning", "carclean", "photo", "handy", "webdev", "mktg", "law", "acctfirm", "staffing", "barber", "drivsk", "physio", "estate", "pets", "carrepair", "electrician", "plumber", "engcons", "dental", "vet", "laundry", "moving", "phonerepair"]
    static let shortSupplyDays = 2.0

    func companyWeek(companyID: Int) -> CompanyWeekMoney? {
        guard let figures = businessResults(companyID: companyID)?.lastSevenDays else { return nil }
        return CompanyWeekMoney(cameIn: figures.sales, wentOut: max(0, figures.sales - figures.estimatedProfit), left: figures.estimatedProfit)
    }

    func offerWords(companyID: Int) -> OfferWords {
        let type = state.company(companyID)?.type ?? ""
        switch type {
        case "tutor": return OfferWords(title: "Lessons and prices", one: "lesson", many: "lessons")
        case "hotel": return OfferWords(title: "Rooms and prices", one: "room", many: "rooms")
        default: break
        }
        if GameEngine.menuTradeIDs.contains(type) { return OfferWords(title: "Menu and prices", one: "item", many: "items") }
        let items = salesItems(companyID: companyID)
        if GameEngine.serviceTradeIDs.contains(type) || (!items.isEmpty && items.allSatisfy({ $0.isService })) { return OfferWords(title: "Services and prices", one: "service", many: "services") }
        return OfferWords(title: "Products and prices", one: "product", many: "products")
    }

    func keptPerSale(companyID: Int, price: Double, unitCost: Double) -> Double {
        guard let type = state.company(companyID)?.type, GameEngine.menuTradeIDs.contains(type) else { return price - unitCost }
        return priceParts(companyID: companyID, price: price, unitCost: unitCost).keep
    }

    func salesNeed(companyID: Int) -> SalesNeed? {
        guard let week = companyWeek(companyID: companyID), week.wentOut > 0, !companyDayProfits(companyID: companyID).isEmpty else { return nil }
        let items = salesItems(companyID: companyID)
        guard let best = items.max(by: { $0.recentRevenue < $1.recentRevenue }),
              let page = itemPage(companyID: companyID, itemID: best.id) else { return nil }
        let margin = best.price * (1 - best.discountPercent / 100) - page.unitCost
        guard margin > 0 else { return nil }
        let sold = items.reduce(0) { $0 + $1.recentUnits }
        let fixed = max(0, week.wentOut - sold * page.unitCost)
        let needed = Int(saturating: (fixed / margin).rounded(.up))
        guard needed > 0 else { return nil }
        return SalesNeed(sold: sold, needed: needed)
    }

    func supplyShortage(companyID: Int) -> SupplyShortage? {
        guard let co = state.company(companyID), !Delegation.hasManager(co) else { return nil }
        let short = stockOutlook(companyID: companyID, supplies: true).filter { row in
            row.onTheWay == 0 && (row.daysLeft.map { $0 < GameEngine.shortSupplyDays } ?? false)
        }
        guard let least = short.compactMap(\.daysLeft).min() else { return nil }
        let ordered = short.sorted { ($0.daysLeft ?? 0, $0.name) < ($1.daysLeft ?? 0, $1.name) }
        return SupplyShortage(names: ordered.map(\.name), days: Int(saturating: least.rounded(.down)))
    }
}

public enum CompanyTodayWords {
    public static func headline(left: Double, traded: Bool) -> String {
        if !traded { return "No full day yet." }
        if left >= 0.5 { return "You earned {money} in 7 days." }
        if left <= -0.5 { return "You lost {money} in 7 days." }
        return "You broke even in 7 days."
    }

    public static func needLine(_ need: SalesNeed, words: OfferWords) -> String? {
        guard need.sold < Double(need.needed) else { return nil }
        let count = Int(saturating: need.sold.rounded())
        let sold = need.sold <= 0 ? "No \(words.many) sold" : "About \(max(1, count)) \(max(1, count) == 1 ? words.one : words.many) sold"
        return "\(sold). You need \(need.needed) a week."
    }

    public static func running(_ shortage: SupplyShortage) -> String {
        let when = shortage.days < 1 ? "today" : "tomorrow"
        if shortage.names.count == 1 { return "\(shortage.names[0]) runs out \(when)" }
        return "\(shortage.names.count) supplies run out \(when)"
    }

    public static func list(_ names: [String]) -> String {
        if names.count <= 1 { return names.first ?? "" }
        return names.dropLast().joined(separator: ", ") + " and " + names[names.count - 1]
    }
}
