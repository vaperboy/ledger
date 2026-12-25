import Foundation
import GameCore

enum StockLotMigration {
    static let priceScale = 20.0
    static let rescaledGoods: Set<String> = [
        "grain", "grapes", "milk", "cotton", "logs", "olives", "cocoa", "sand", "clay", "limestone", "ironOre", "copper", "flour", "malt", "fabric",
        "oliveOil", "bread", "beer", "wine", "cheese", "chocolate", "clothes", "furniture", "windows", "livestock", "meat", "soap", "medsupplies", "paper",
        "cement", "steel", "glass", "timber", "bricks", "wiring", "pipes",
    ]
    static let constructionGoods: Set<String> = ["cement", "steel", "glass", "timber", "bricks", "wiring", "pipes"]

    static func apply(_ state: [String: JSONValue]) -> [String: JSONValue] {
        var s = state
        rescaleSupply(&s)
        rescaleMarket(&s)
        unifyLots(&s)
        return s
    }

    private static func unifyLots(_ s: inout [String: JSONValue]) {
        guard var holdings = s[StateKey.holdings]?.array else { return }
        let home = s["country"]?.string ?? ""
        var buildingCountries: [Int: String] = [:]
        for record in holdings where record["k"].string == "building" {
            let country = record["d"]["bp"]["country"].string
            buildingCountries[record["id"].int] = country.isEmpty ? record["d"]["cc"].string : country
        }
        holdings.removeAll { $0["k"].string == "stockLot" && !$0["d"]["srv"].isNull }
        for i in holdings.indices where holdings[i]["k"].string == "stockLot" {
            var record = holdings[i].object
            guard var detail = record["d"]?.object else { continue }
            let good = detail["sg"]?.string ?? ""
            guard var quantity = detail["quantity"]?.double else {
                if rescaledGoods.contains(good), let units = detail["sq"]?.double {
                    let unit = (detail["su"]?.double ?? 0) * priceScale
                    detail["sq"] = .number(units / priceScale)
                    detail["su"] = .number(unit)
                    detail["value"] = .number(units / priceScale * unit)
                    record["d"] = .object(detail)
                    holdings[i] = .object(record)
                }
                continue
            }
            var unit = detail["unitCost"]?.double ?? 0
            if rescaledGoods.contains(good), !constructionGoods.contains(good) {
                quantity /= priceScale
                unit *= priceScale
            }
            detail["quantity"] = nil
            detail["unitCost"] = nil
            detail["sq"] = .number(quantity)
            detail["su"] = .number(unit)
            detail["value"] = .number(quantity * unit)
            if detail["cc"] == nil {
                let country = buildingCountries[detail["sh"]?.int ?? 0] ?? ""
                detail["cc"] = .string(country.isEmpty ? home : country)
            }
            record["d"] = .object(detail)
            holdings[i] = .object(record)
        }
        s[StateKey.holdings] = .array(holdings)
    }

    private static func name(_ value: JSONValue) -> String {
        if !value.string.isEmpty { return value.string }
        return value.object.values.map { name($0) }.first { !$0.isEmpty } ?? ""
    }

    private static func rescaleSupply(_ s: inout [String: JSONValue]) {
        if var book = s[StateKey.supplierBook]?.object, var contracts = book["c"]?.array {
            for i in contracts.indices where rescaledGoods.contains(contracts[i]["g"].string) {
                var contract = contracts[i].object
                contract["u"] = .number(max(1, (contracts[i]["u"].double / priceScale).rounded(.up)))
                contract["p"] = .number(contracts[i]["p"].double * priceScale)
                contracts[i] = .object(contract)
            }
            book["c"] = .array(contracts)
            s[StateKey.supplierBook] = .object(book)
        }
        if var companies = s["cos"]?.array {
            for i in companies.indices {
                var company = companies[i].object
                for good in rescaledGoods {
                    if let peak = company["supPk:" + good] { company["supPk:" + good] = .number(peak.double / priceScale) }
                }
                companies[i] = .object(company)
            }
            s["cos"] = .array(companies)
        }
    }

    private static func rescaleMarket(_ s: inout [String: JSONValue]) {
        var removed: Set<Int> = []
        var shadowSellers: [String] = []
        if var mirror = s[StateKey.playerMarketServer]?.object {
            shadowSellers = mirror["shadowSellers"]?.array.map(\.string) ?? []
            mirror["shadowSellers"] = .array([])
            s[StateKey.playerMarketServer] = .object(mirror)
        }
        defer { forgetListings(&s, removed) }
        guard var world = s[StateKey.playerMarket]?.object else { return }
        if var market = world["market"]?.object {
            if let listings = market["listings"]?.array {
                let gone = { (listing: JSONValue) in listing["kind"].string == "goods" && rescaledGoods.contains(name(listing["good"])) }
                removed = Set(listings.filter(gone).map { $0["id"].int })
                market["listings"] = .array(listings.filter { !gone($0) })
            }
            if let trades = market["trades"]?.array {
                market["trades"] = .array(trades.filter { !rescaledGoods.contains(name($0["subject"]["good"])) })
            }
            world["market"] = .object(market)
        }
        if var deliveries = world["deliveries"]?.array {
            for i in deliveries.indices where rescaledGoods.contains(name(deliveries[i]["good"])) && (deliveries[i]["assets"].array.isEmpty) {
                var delivery = deliveries[i].object
                let quantity = deliveries[i]["quantity"].double
                let units = max(1, (quantity / priceScale).rounded())
                delivery["quantity"] = .number(units)
                delivery["unitCost"] = .number(deliveries[i]["unitCost"].double * quantity / units)
                deliveries[i] = .object(delivery)
            }
            world["deliveries"] = .array(deliveries)
        }
        if var cash = world["computerCash"]?.object {
            for seller in shadowSellers { cash[seller] = nil }
            world["computerCash"] = .object(cash)
        }
        s[StateKey.playerMarket] = .object(world)
    }

    private static func forgetListings(_ s: inout [String: JSONValue], _ removed: Set<Int>) {
        guard var mirror = s[StateKey.playerMarketServer]?.object else { return }
        if let ids = mirror["localIDs"]?.object { mirror["localIDs"] = .object(ids.filter { !removed.contains($0.value.int) }) }
        if let approved = mirror["approved"]?.array { mirror["approved"] = .array(approved.filter { !removed.contains($0.int) }) }
        s[StateKey.playerMarketServer] = .object(mirror)
    }
}
