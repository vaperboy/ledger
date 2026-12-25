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
        let full = catalog.production.good(c.good)?.name ?? c.good.rawValue
        let name = full.lowercased()
        var options: [JSONValue] = []
        let city = s.importListing(of: c.good, countryCode: co.countryCode, world: s.marketWorld).map(s.supplierStandingOrder)
        if let city, city.seller.computerID != sellerID {
            let extra = max(0, (s.supplierPrice(listed: city.unitPrice, companyID: co.id, good: c.good) - c.unitPrice) * Double(missing))
            let cost = extra >= 1 ? "\(World(state: s, data: data).currency(co).amount(extra)) more than usual. " : ""
            options.append(.object(["l": .string("Buy from the city today"), "d": .string("\(cost)It arrives today and \(c.sellerName) stays."),
                                    "do": .string("once"), "o": .string(city.seller.computerID)]))
        } else if let once = others.first(where: { !s.supplierIsExternal($0.sellerID) }) {
            options.append(.object(["l": .string("Buy this week's elsewhere"), "d": .string("One order from \(once.sellerName). \(c.sellerName) stays."),
                                    "do": .string("once"), "o": .string(once.sellerID)]))
        }
        options.append(.object(["l": .string("Find a new supplier"), "d": .string("\(next.sellerName) takes over."), "do": .string("switch"), "o": .string(next.sellerID)]))
        options.append(.object(["l": .string("Sell without \(name)"), "d": .string("Some customers leave. \(c.sellerName) stays."), "do": .string("wait")]))
        _ = s.addMessage(kind: "info", from: c.sellerName, title: "\(full) did not come",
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
            return buyToday(&s, data: data, companyID: m.companyID, good: good, sellerID: pick["o"].string, quantity: m.value("data")["q"].int)
        case "switch":
            guard case .signed = GameEngine.choose(&s, data: data, companyID: m.companyID, good: good, sellerID: pick["o"].string) else { return false }
            if let co = s.company(m.companyID), SupplyOrders.byHand(co) { _ = SupplyOrders.place(&s, data: data, companyID: m.companyID, only: good) }
            return true
        default:
            return true
        }
    }

    private static func buyToday(_ s: inout GameState, data: GameData, companyID: Int, good: GoodID, sellerID: String, quantity: Int) -> Bool {
        guard let co = s.company(companyID), co.status.isLive, quantity > 0 else { return false }
        let catalog = MarketCatalog(state: s, data: data)
        var world = s.marketWorld
        s.ensureComputerPlayers(world: &world, catalog: catalog)
        s.refreshImportOffers(world: &world, catalog: catalog, onlyCountry: co.countryCode)
        guard let listing = s.supplierListing(sellerID: sellerID, good: good, countryCode: co.countryCode, world: world) else { return false }
        let price = s.supplierPrice(listed: listing.unitPrice, companyID: companyID, good: good)
        let units = min(quantity, listing.quantity, Int(s.cash / max(0.01, price)))
        guard units > 0, case .success(let got) = s.supplierBuy(listing: listing, quantity: units, unitPrice: price, companyID: companyID, buyerCountryCode: co.countryCode,
                                                               world: &world, catalog: catalog, atOnce: true) else { return false }
        s.marketWorld = world
        if let i = s.companyIndex(companyID) { s.companies[i].inventory += got.paid }
        SupplyOrders.refreshOrdered(&s, companyID: companyID)
        return true
    }
}
