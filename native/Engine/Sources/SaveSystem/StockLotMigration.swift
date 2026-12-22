import Foundation
import GameCore

enum StockLotMigration {
    static func apply(_ state: [String: JSONValue]) -> [String: JSONValue] {
        var s = state
        guard var holdings = s[StateKey.holdings]?.array else { return s }
        let home = s["country"]?.string ?? ""
        var buildingCountries: [Int: String] = [:]
        for record in holdings where record["k"].string == "building" {
            let country = record["d"]["bp"]["country"].string
            buildingCountries[record["id"].int] = country.isEmpty ? record["d"]["cc"].string : country
        }
        for i in holdings.indices where holdings[i]["k"].string == "stockLot" {
            var record = holdings[i].object
            guard var detail = record["d"]?.object, let quantity = detail["quantity"]?.double else { continue }
            let unit = detail["unitCost"]?.double ?? 0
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
        return s
    }
}
