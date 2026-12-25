import SwiftUI
import Property
import Simulation

struct CityRecordsSheet: View {
    var key: CityKey
    @Environment(GameStore.self) private var store

    var body: some View {
        let held: CityMapSummary? = store.cityMapSummary(key)
        let records: CityRecordsRead? = CityShared.shared.town(key)?.records
        VStack(alignment: .leading, spacing: 0) {
            if let records {
                facts(records)
            } else {
                BuildNote(text: "City records appear when the city is online.")
            }
            ForEach(held?.read?.areas ?? []) { (area: CityAreaRead) in
                BuildLine(label: area.name, value: "\(area.free) of \(area.places) free")
            }
            CityNeighbourLinks(town: key)
        }
        .accessibilityIdentifier("city-records")
        .task(id: key) { await CityShared.shared.load(key) }
    }

    @ViewBuilder private func facts(_ records: CityRecordsRead) -> some View {
        ForEach(Array(records.longestRunning.prefix(5).enumerated()), id: \.offset) { (_: Int, run: CityRecordsRead.Running) in
            BuildLine(label: "Longest running \(run.trade?.lowercased() ?? "business")", value: run.company ?? run.owner ?? "A player")
        }
        if let growth = records.fastestGrowth {
            BuildLine(label: "Fastest growing this month", value: growth.company ?? growth.owner ?? "A player")
        }
        if let old = records.oldestBuilding {
            BuildLine(label: "Oldest address in use", value: old.address)
        }
        if let street = records.busiestStreet {
            BuildLine(label: "Busiest street", value: street.street)
        }
    }
}

struct CityRecordsScreen: View {
    var countryCode: String
    var cityID: String

    var body: some View {
        VStack(spacing: 0) {
            BuildHeader(title: "City news")
            MBScroll(lazy: false) {
                CityRecordsSheet(key: CityKey(countryCode: countryCode, cityID: cityID))
                    .padding(.horizontal, MB.Space.page)
            }
        }
        .buildPage()
    }
}
