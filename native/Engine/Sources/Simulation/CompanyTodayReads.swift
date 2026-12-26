import GameCore
import Finance
import Businesses
import Employees

public struct CompanyWeekMoney: Equatable, Sendable {
    public var cameIn: Double
    public var wentOut: Double
    public var left: Double
    public var oneOff: Double

    public init(cameIn: Double, wentOut: Double, left: Double, oneOff: Double = 0) {
        self.cameIn = cameIn
        self.wentOut = wentOut
        self.left = left
        self.oneOff = oneOff
    }
}

public struct CompanyMonth: Equatable, Sendable {
    public var profit: Double
    public var sales: Double
    public var pay: Double
    public var goods: Double
    public var rent: Double
    public var other: Double
    public var days: [Double]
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
    static let oneOffFloor = 5.0
    static let serviceTradeIDs: Set<String> = ["cleaning", "carclean", "photo", "handy", "webdev", "mktg", "law", "acctfirm", "staffing", "barber", "drivsk", "physio", "estate", "pets", "carrepair", "electrician", "plumber", "engcons", "dental", "vet", "laundry", "moving", "phonerepair"]

    func companyWeek(companyID: Int) -> CompanyWeekMoney? {
        guard let figures = businessResults(companyID: companyID)?.lastSevenDays else { return nil }
        let days = companyDayProfits(companyID: companyID).suffix(DayAccrual.windowDays)
        let apart = days.isEmpty ? 0 : figures.estimatedProfit - days.reduce(0, +)
        return CompanyWeekMoney(cameIn: figures.sales, wentOut: max(0, figures.sales - figures.estimatedProfit), left: figures.estimatedProfit,
                                oneOff: abs(apart) < Self.oneOffFloor ? 0 : apart)
    }

    func companyMonth(companyID: Int) -> CompanyMonth? {
        guard let co = state.company(companyID), let figures = businessResults(companyID: companyID)?.lastThirtyDays else { return nil }
        let booked = lastThirtyDaysBooked(co)
        let pay = booked["wages"] ?? 0
        let goods = booked["cogs"] ?? 0
        let rent = booked["rent"] ?? 0
        return CompanyMonth(profit: figures.estimatedProfit, sales: figures.sales, pay: pay, goods: goods, rent: rent,
                            other: figures.sales - figures.estimatedProfit - pay - goods - rent,
                            days: companyThirtyDayProfits(companyID: companyID))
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
        let sold = items.reduce(0) { $0 + $1.recentUnits }
        let costs = items.reduce(0) { total, item in total + item.recentUnits * (itemPage(companyID: companyID, itemID: item.id)?.unitCost ?? 0) }
        let margin: Double
        if sold > 0 {
            margin = (week.cameIn - costs) / sold
        } else {
            guard let first = items.first, let page = itemPage(companyID: companyID, itemID: first.id) else { return nil }
            margin = first.price * (1 - first.discountPercent / 100) - page.unitCost
        }
        guard margin > 0 else { return nil }
        let fixed = max(0, week.wentOut + min(0, week.oneOff) - costs)
        let needed = Int(saturating: (fixed / margin).rounded(.up))
        guard needed > 0 else { return nil }
        return SalesNeed(sold: sold, needed: needed)
    }

    func supplyShortage(companyID: Int) -> SupplyShortage? {
        guard let outlook = supplyOutlook(companyID: companyID), outlook.byHand, let first = outlook.runsOutInDays else { return nil }
        let ordered = outlook.short.sorted { ($0.runsOutInDays, $0.name) < ($1.runsOutInDays, $1.name) }
        return SupplyShortage(names: ordered.map(\.name), days: first)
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

    public static func oneOffLine(_ amount: String, cost: Bool) -> String {
        cost ? "\(amount) of one-off costs in these 7 days are not in the daily figures." : "\(amount) of one-off money in these 7 days is not in the daily figures."
    }

    public static func running(_ shortage: SupplyShortage) -> String {
        let when = shortage.days < 1 ? "today" : (shortage.days == 1 ? "tomorrow" : "in \(shortage.days) days")
        if shortage.names.count == 1 { return "\(shortage.names[0]) runs out \(when)" }
        return "\(shortage.names.count) supplies run out \(when)"
    }

    public static func list(_ names: [String]) -> String {
        if names.count <= 1 { return names.first ?? "" }
        return names.dropLast().joined(separator: ", ") + " and " + names[names.count - 1]
    }
}
