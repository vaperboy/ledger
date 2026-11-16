import Foundation
import GameCore

public extension PlayerDeals {
    /// What the server keeps of a listed company, so the buyer's game can rebuild it. Money figures are in the currency the listing names.
    static func snapshot(_ l: CompanyListing) -> JSONValue {
        .object(["name": .string(l.companyName), "trade": .string(l.tradeID), "city": .string(l.cityID), "country": .string(l.countryCode), "size": .number(l.size),
                 "rev": .number(l.yearlyRevenue), "profit": .number(l.yearlyProfit), "staff": .number(Double(l.staff)), "rep": .number(l.reputation),
                 "weeks": .number(Double(l.weeksTrading)), "debt": .number(l.debt), "assets": .number(l.netAssets)])
    }

    /// A company listing read back from a snapshot the server held, with the terms the server gives it.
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
        return l
    }

    /// The same company with every money figure multiplied by `factor`, to move a listing between a currency and the game's own money.
    static func scaled(_ l: CompanyListing, by factor: Double) -> CompanyListing {
        var x = l
        x.askPrice *= factor; x.yearlyRevenue *= factor; x.yearlyProfit *= factor; x.debt *= factor; x.netAssets *= factor; x.reportedValue *= factor
        return x
    }
}
