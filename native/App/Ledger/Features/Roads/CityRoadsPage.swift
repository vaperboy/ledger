import SwiftUI
import GameCore
import Countries
import Simulation

struct CityRoadsPage: View {
    var key: CityKey
    @Environment(GameStore.self) private var store
    @State private var next: RoadPage?

    var body: some View {
        MBTaskPage(title: "Roads", subtitle: store.engine?.roadCityName(countryCode: key.countryCode, cityID: key.cityID) ?? "") {
            VStack(alignment: .leading, spacing: MB.Space.l) {
                if let state = RoadStore.shared.state(key) {
                    money(state)
                    works(state)
                    yours(state)
                    ForEach(state.takings) { (t: RoadTakingRead) in
                        Button { next = .taking(t.id) } label: {
                            RoadRow(title: "The city and \(t.address)", detail: "Your place", value: "\u{203A}", icon: .building)
                        }
                        .buttonStyle(MBPressStyle())
                        .accessibilityIdentifier("road-taking-row")
                    }
                } else if RoadStore.shared.failed.contains(key.text) {
                    MBEmptyState.error(title: "Road money appears when the city is online.", retry: { Task { await RoadStore.shared.load(key, store: store) } })
                } else {
                    MBSkeletonCard(kind: .hero)
                }
            }
        }
        .task { await RoadStore.shared.load(key, store: store) }
        .navigationDestination(item: $next) { (p: RoadPage) in RoadPageView(page: p, key: key) }
    }

    private func money(_ state: RoadStateRead) -> some View {
        let yearly: Int = Int((store.engine?.cityRoadTaxPerYear(countryCode: key.countryCode) ?? 0).rounded())
        return RoadCard {
            BuildNote(text: "Road money now")
            Text(store.roadMoney(key, state.balance)).mbFace(42, 300, MB.ink, .figure).lineLimit(1).minimumScaleFactor(0.6)
            HStack(alignment: .top, spacing: MB.Space.l) {
                figure(state.income["land_tax"] ?? 0, "land tax share")
                figure(state.income["vehicle_tax"] ?? 0, "vehicle tax")
                figure(state.income["toll"] ?? 0, "tolls")
            }
            BuildNote(text: "Last 4 real days. Vehicle tax is \(store.roadMoney(key, yearly)) a year per company vehicle. A toll is \(store.roadMoney(key, state.tollPerTrip)) each time a van drives into the Centre.")
        }
    }

    private func figure(_ value: Int, _ words: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(store.roadMoney(key, value)).mbText(.cardFigure).lineLimit(1).minimumScaleFactor(0.6)
            Text(words).mbText(.caption, color: MB.inkSoft)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func works(_ state: RoadStateRead) -> some View {
        RoadCard(title: "Road works", side: "spent") {
            if state.projects.isEmpty { BuildNote(text: "No road works yet.") }
            ForEach(state.projects) { (p: RoadProjectRead) in
                RoadRow(title: (p.kind == "new" ? "New road by " : "Wider ") + RoadText.street(p.street), detail: status(p), value: store.roadMoney(key, p.works + p.purchases), icon: p.status == "done" ? .check : .wrench, detailMark: p.status == "done" ? nil : .real)
            }
        }
    }

    private func status(_ p: RoadProjectRead) -> String {
        if p.status == "done" { return "Finished" }
        if p.status == "building" { return "Being built, done in " + RoadText.wait(until: p.doneAt ?? 0) + (p.doneAt.map { ", " + RealTimeWords.when(Date(timeIntervalSince1970: $0)) } ?? "") }
        return "Starts in " + RoadText.wait(until: p.noticeEnds ?? 0) + (p.noticeEnds.map { ", " + RealTimeWords.when(Date(timeIntervalSince1970: $0)) } ?? "") + ", takes 2 real days"
    }

    private func yours(_ state: RoadStateRead) -> some View {
        let tax: RoadTaxRead? = store.engine?.roadTax(countryCode: key.countryCode, cityID: key.cityID)
        let tolls: Int = state.mine["toll"] ?? 0
        return RoadCard(title: "Your part", side: "last 4 real days") {
            RoadRow(title: (tax?.vehicles ?? 0) == 1 ? "1 vehicle" : "\(tax?.vehicles ?? 0) vehicles", detail: "Vehicle tax", value: store.roadMoney(key, state.mine["vehicle_tax"] ?? 0), icon: .truck)
            RoadRow(title: "\(tolls / max(1, state.tollPerTrip)) trips into the Centre", detail: "Tolls", value: store.roadMoney(key, tolls), icon: .tag)
        }
    }
}
