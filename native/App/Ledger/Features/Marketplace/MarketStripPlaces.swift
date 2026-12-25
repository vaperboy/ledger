import SwiftUI
import GameCore
import Property
import Simulation

struct PlaceMarketStrip: View {
    var placeID: String
    var countryCode: String
    var rent: Bool
    var land: Bool
    var yours: Double?
    var yoursWhat: String
    var sales = false
    var found: Binding<Double?>? = nil
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online: OnlineSession?
    @State private var recent: [MarketSaleRow] = []

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            MarketStripLoader(id: "place." + placeID + (rent ? ".rent" : ".own"), money: money, found: found, load: {
                let got: MarketStats? = try await online?.service.placeMarket(placeID: placeID, rent: rent)
                recent = got?.sales ?? []
                return got
            }, read: { (s: MarketStats) -> MarketStripRead? in
                MarketStripWords.place(s, rent: rent, land: land, countryName: store.engine?.marketCountryName(countryCode) ?? countryCode, yours: yours, yoursWhat: yoursWhat)
            })
            if sales && !recent.isEmpty {
                Text(rent ? "Last lets nearby" : "Last sales nearby").mbText(.name)
                ForEach(Array(recent.enumerated()), id: \.offset) { (_: Int, row: MarketSaleRow) in
                    MBRow(title: row.address, subtitle: "\(Int(row.size)) m\u{00B2}") {
                        VStack(alignment: .trailing, spacing: 0) {
                            Text(money(row.price)).mbText(.rowFigure)
                            Text(ago(row.daysAgo)).mbText(.caption, color: MB.inkSoft)
                        }
                    }
                }
                .accessibilityIdentifier("market-last-sales")
            }
        }
    }

    private func money(_ v: Double) -> String { store.engine?.homeCurrency.compact(v) ?? "" }

    private func ago(_ days: Int) -> String {
        if days < 14 { return days == 0 ? "today" : days == 1 ? "1 day ago" : "\(days) days ago" }
        return "\(days / 7) weeks ago"
    }
}

struct CompanyMarketStrip: View {
    var tradeID: String
    var countryCode: String
    var value: Double
    var yours: Double?
    var yoursWhat: String
    var found: Binding<Double?>? = nil
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online: OnlineSession?

    var body: some View {
        MarketStripLoader(id: "company." + tradeID + "." + countryCode, money: { (v: Double) -> String in store.unitPrice(v) }, found: found, load: {
            try await online?.service.companyPrice(trade: tradeID, country: countryCode)
        }, read: { (s: MarketStats) -> MarketStripRead? in
            MarketStripWords.company(s, value: value, trade: store.engine?.data.catalog[tradeID]?.name ?? "business",
                                     countryName: store.engine?.marketCountryName(countryCode) ?? countryCode, yours: yours, yoursWhat: yoursWhat)
        })
    }
}

struct PropertyMarketStrip: View {
    var kind: PropertyMarketKind
    var countryCode: String
    var value: Double
    var yours: Double?
    var yoursWhat: String
    var found: Binding<Double?>? = nil
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online: OnlineSession?

    var body: some View {
        MarketStripLoader(id: "property." + kind.rawValue + "." + countryCode, money: { (v: Double) -> String in store.unitPrice(v) }, found: found, load: {
            try await online?.service.propertyMarket(kind, country: countryCode)
        }, read: { (s: MarketStats) -> MarketStripRead? in
            MarketStripWords.ratio(s, value: value, noun: kind == .plot ? "plot" : "building", rent: kind == .buildingForRent,
                                   countryName: store.engine?.marketCountryName(countryCode) ?? countryCode, yours: yours, yoursWhat: yoursWhat)
        })
    }
}

struct ListingMarketStrip: View {
    var listingID: String
    var noun: String
    var yours: Double?
    var yoursWhat: String
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online: OnlineSession?

    var body: some View {
        MarketStripLoader(id: "listing." + listingID, money: { (v: Double) -> String in store.engine?.homeCurrency.compact(v) ?? "" }, load: {
            try await online?.service.listingMarket(listingID)
        }, read: { (s: MarketStats) -> MarketStripRead? in
            let place: String = s.country.map { (code: String) -> String in " in " + (store.engine?.marketCountryName(code) ?? code) } ?? ""
            return MarketStripWords.amounts(s, noun: noun, where: place, yours: yours, yoursWhat: yoursWhat)
        })
    }
}
