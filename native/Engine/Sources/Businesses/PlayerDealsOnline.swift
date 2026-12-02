import Foundation
import GameCore

public extension PlayerDeals {
    static func snapshot(_ l: CompanyListing) -> JSONValue {
        .object(["name": .string(l.companyName), "trade": .string(l.tradeID), "city": .string(l.cityID), "country": .string(l.countryCode), "size": .number(l.size),
                 "rev": .number(l.yearlyRevenue), "profit": .number(l.yearlyProfit), "staff": .number(Double(l.staff)), "rep": .number(l.reputation),
                 "weeks": .number(Double(l.weeksTrading)), "debt": .number(l.debt), "assets": .number(l.netAssets), "share": .number(l.share)])
    }

    static func listing(fromSnapshot v: JSONValue, id: String, ownerID: String, ownerName: String, profileCode: String, linkKey: String, isFriend: Bool,
                        askPrice: Double, expiresDay: Int, currencyCode: String) -> CompanyListing {
        var l = CompanyListing(id: id, ownerID: ownerID, ownerName: ownerName, profileCode: profileCode, linkKey: linkKey, isFriend: isFriend, companyName: v["name"].string,
                               tradeID: v["trade"].string, cityID: v["city"].string, countryCode: v["country"].string, size: v["size"].double, yearlyRevenue: v["rev"].double,
                               yearlyProfit: v["profit"].double, staff: v["staff"].int, reputation: v["rep"].double, weeksTrading: v["weeks"].int, askPrice: askPrice,
                               expiresDay: expiresDay)
        l.debt = v["debt"].double
        l.netAssets = v["assets"].double
        l.currencyCode = currencyCode
        l.fromServer = true
        l.share = v["share"].isNull ? 1 : min(1, max(0.01, v["share"].double))
        return l
    }

    static func scaled(_ l: CompanyListing, by factor: Double) -> CompanyListing {
        var x = l
        x.askPrice *= factor; x.yearlyRevenue *= factor; x.yearlyProfit *= factor; x.debt *= factor; x.netAssets *= factor; x.reportedValue *= factor
        return x
    }
}
