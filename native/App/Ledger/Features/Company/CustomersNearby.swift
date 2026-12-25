import SwiftUI
import GameCore
import Countries
import Property
import Simulation

struct WalkingCircleSummary: ScreenSummary {
    var circle: CityWalkingCircle?

    static func name(_ kind: CityPeopleKind) -> String {
        switch kind {
        case .residents(let stage):
            switch stage {
            case .family: return "Families"
            case .student: return "Students"
            case .worker: return "Working people living here"
            case .older: return "Older people"
            }
        case .workers(let place):
            switch place {
            case .office: return "Office workers"
            case .shopBuilding: return "Shop and café staff"
            case .warehouse: return "Warehouse staff"
            case .farm: return "Farm workers"
            case .house, .forest, .emptyPlot: return "Other workers"
            }
        }
    }

    static func headline(_ circle: CityWalkingCircle) -> String {
        "\(circle.residents) live and \(circle.workers) work within a short walk."
    }

    static func rivals(_ circle: CityWalkingCircle) -> String {
        let others: Int = circle.sameTrade.filter { !$0.mine }.count
        return others == 0 ? "No shop like yours inside the walk." : others == 1 ? "1 shop like yours inside the walk." : "\(others) shops like yours inside the walk."
    }

    static func shared(_ circle: CityWalkingCircle) -> String? {
        circle.sameTrade.contains { $0.mine } ? "Shares customers with your own store." : nil
    }

    static func stops(_ circle: CityWalkingCircle) -> String? {
        circle.stops.isEmpty ? nil : circle.stops.count == 1 ? "1 bus stop inside the walk." : "\(circle.stops.count) bus stops inside the walk."
    }
}

struct WalkingCircleRows: View {
    var circle: CityWalkingCircle

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            Text(WalkingCircleSummary.headline(circle)).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            MBRowStack {
                ForEach(circle.groups) { (group: CityPeopleGroup) in
                    MBRow(title: WalkingCircleSummary.name(group.kind), subtitle: "\(group.people) people",
                          leading: { MBIconView(.team, size: MB.Icon.m, color: MB.brass) },
                          trailing: { Text(Figures.percent(group.share, decimals: 0)).mbText(.rowFigure) })
                }
            }
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(WalkingCircleSummary.rivals(circle)).mbText(.caption, color: MB.inkSoft)
                if let shared = WalkingCircleSummary.shared(circle) { Text(shared).mbText(.caption, color: MB.caution) }
                if let stops = WalkingCircleSummary.stops(circle) { Text(stops).mbText(.caption, color: MB.inkSoft) }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct CustomersNearby: View {
    var company: Company
    @Environment(GameStore.self) private var store

    var body: some View {
        let held: WalkingCircleSummary? = store.summary("nearby.\(company.id)", stamp: "\(CityShared.shared.revision)") { (e: GameEngine) -> WalkingCircleSummary in
            WalkingCircleSummary(circle: e.whoLivesNearby(companyID: company.id))
        }
        if let circle = held?.circle, !circle.groups.isEmpty {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                Text("Who lives nearby").mbText(.name).accessibilityAddTraits(.isHeader)
                WalkingCircleRows(circle: circle)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("customers-nearby")
        }
    }
}

struct PlaceWalkingCircle: View {
    var placeID: String
    var companyID: Int
    @Environment(GameStore.self) private var store

    var body: some View {
        let held: WalkingCircleSummary? = store.summary("circle.\(companyID).\(placeID)", stamp: "\(CityShared.shared.revision)") { (e: GameEngine) -> WalkingCircleSummary in
            WalkingCircleSummary(circle: e.walkingCircle(placeID: placeID, trade: e.state.company(companyID)?.type))
        }
        if let circle = held?.circle, !circle.groups.isEmpty {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text("Who can walk here").mbText(.cardTitle).accessibilityAddTraits(.isHeader)
                WalkingCircleRows(circle: circle)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("place-walking-circle")
        }
    }
}
