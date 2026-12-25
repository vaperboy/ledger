import Foundation
import GameCore
import Businesses
import PlayerMarket
import Production

public enum SupplierFailure {
    public static let action = "supfail"

    @discardableResult
    static func ask(_ s: inout GameState, data: GameData, company co: Company, contract c: SupplierContract, missing: Int) -> Bool {
        guard !c.isOwn, let sellerID = c.sellerID, missing > 0 else { return false }
        if s.messages.contains(where: { $0.status == "open" && $0.actionID == action && $0.companyID == co.id && $0.value("data")["g"].string == c.good.rawValue }) { return true }
        let catalog = MarketCatalog(state: s, data: data)
        let need = s.supplierNeeds(of: co, data: data).first { $0.good == c.good }?.weekly ?? Double(missing)
        let others = GameEngine.offersFor(s, data: data, company: co, good: c.good, need: need, catalog: catalog)
            .filter { $0.sellerID != sellerID && !$0.isFull }
            .sorted { ($0.priceAfterGroup, $0.sellerID) < ($1.priceAfterGroup, $1.sellerID) }
        guard let next = others.first else { return false }
        let name = (catalog.production.good(c.good)?.name ?? c.good.rawValue).lowercased()
        var options: [JSONValue] = []
        if let once = others.first(where: { !s.supplierIsExternal($0.sellerID) }) {
            options.append(.object(["l": .string("Buy this week's elsewhere"), "d": .string("One order from \(once.sellerName). \(c.sellerName) stays."),
                                    "do": .string("once"), "o": .string(once.sellerID)]))
        }
        options.append(.object(["l": .string("Change supplier"), "d": .string("\(next.sellerName) takes over the weekly supply."), "do": .string("switch"), "o": .string(next.sellerID)]))
        options.append(.object(["l": .string("Wait a week"), "d": .string("Keep \(c.sellerName) and use what is in stock."), "do": .string("wait")]))
        _ = s.addMessage(kind: "info", from: c.sellerName, title: "No \(name) arrived this week",
                         body: "\(c.sellerName) did not deliver to \(co.name).", companyID: co.id, tone: "bad", status: "open", options: options,
                         action: action, data: .object(["g": .string(c.good.rawValue), "q": .number(Double(missing))]), expiresWeek: s.week + 1, route: .decision)
        return true
    }

    static func answer(_ s: inout GameState, message m: Message, option: Int, data: GameData) -> Bool {
        guard m.options.indices.contains(option) else { return false }
        let pick = m.options[option]
        let good = GoodID(rawValue: m.value("data")["g"].string)
        switch pick["do"].string {
        case "once":
            if ServiceHelp.isService(good) { return true }
            return GameEngine.orderOnce(&s, data: data, companyID: m.companyID, good: good, sellerID: pick["o"].string, quantity: m.value("data")["q"].int) == .done
        case "switch":
            if case .signed = GameEngine.choose(&s, data: data, companyID: m.companyID, good: good, sellerID: pick["o"].string) { return true }
            return false
        default:
            return true
        }
    }
}
