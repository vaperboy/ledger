import SwiftUI
import GameCore
import Countries
import Property
import Simulation

enum CityPlaceFacts {
    static func lines(_ place: CityPlaceRead, records: CityRecordsRead?, places: [CityPlaceRead], city: String, trade: (String) -> String) -> [String] {
        var found: [String] = []
        if let records {
            for run in records.longestRunning where run.placeID == place.id {
                let what: String = run.trade.map(trade)?.lowercased() ?? "business"
                let since: String = run.since.map { ", open since " + Date(timeIntervalSince1970: $0).formatted(.dateTime.month(.wide).year()) } ?? ""
                found.append("The longest running \(what) in \(city)\(since).")
            }
            if let growth = records.fastestGrowth, let company = growth.company, company == place.holder?.company, growth.owner == place.holder?.name {
                found.append("The fastest growing business in \(city) this month.")
            }
            if records.oldestBuilding?.placeID == place.id { found.append("The first building ever taken in \(city).") }
            if let street = records.busiestStreet?.street, !street.isEmpty, place.place.address.contains(street) {
                found.append("On \(street), the busiest street in \(city).")
            }
        }
        if found.isEmpty && place.place.floorM2 > 0 {
            let block: [CityPlaceRead] = places.filter { $0.place.area == place.place.area && $0.place.block == place.place.block && $0.id != place.id }
            if !block.isEmpty && block.allSatisfy({ $0.place.floorM2 < place.place.floorM2 }) { found.append("The biggest building on its block.") }
        }
        return found
    }

    static func summary(_ place: CityPlaceRead, currency: Currency) -> String {
        var parts: [String] = []
        if place.place.floorM2 > 0 { parts.append("Room for \(place.customerCapacity) customers") }
        parts.append("plot \(place.place.landM2) m\u{00B2}")
        parts.append("worth about \(currency.compact(Double(place.landValue + place.buildingValue)))")
        return parts.joined(separator: " \u{00B7} ")
    }
}

struct CityPlaceStory: View {
    var read: CityMapRead
    var place: CityPlaceRead
    var currency: Currency
    @Environment(GameStore.self) private var store

    var body: some View {
        let records: CityRecordsRead? = CityShared.shared.town(CityKey(countryCode: read.countryCode, cityID: read.cityID))?.records
        let lines: [String] = CityPlaceFacts.lines(place, records: records, places: read.places, city: read.cityName) { (id: String) -> String in
            store.engine?.data.catalog[id]?.name ?? id
        }
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(CityPlaceFacts.summary(place, currency: currency)).mbFace(12, 500, MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            ForEach(lines, id: \.self) { (line: String) in
                Text(line).mbFace(12, 700, MB.ink).fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("city-place-story")
    }
}
