import SwiftUI
import GameCore
import Businesses
import Countries
import Property
import Simulation

struct CityMapTrafficLine: Equatable, Sendable {
    var road: CityMapRoad
    var level: Int
}

enum RoadLines {
    static func make(levels: [String: Int], places: [CityPlaceRead], items: [CityMapItem], roads: [CityMapRoad]) -> [CityMapTrafficLine] {
        if roads.isEmpty || levels.isEmpty { return [] }
        let spots: [String: CGPoint] = Dictionary(items.map { ($0.id, CGPoint(x: $0.x + $0.side / 2, y: $0.y + $0.side / 2)) }, uniquingKeysWith: { first, _ in first })
        var found: [Int: Int] = [:]
        for read in places {
            guard let at = spots[read.id], let level = levels[CityServiceAreas.street(address: read.place.address, area: read.place.area)] else { continue }
            func far(_ i: Int) -> CGFloat { hypot(roads[i].bend.x - at.x, roads[i].bend.y - at.y) }
            guard let near = roads.indices.min(by: { far($0) < far($1) }) else { continue }
            found[near] = max(found[near] ?? 0, level)
        }
        return found.keys.sorted().map { CityMapTrafficLine(road: roads[$0], level: found[$0] ?? 0) }.sorted { $0.level < $1.level }
    }
}

extension RoadStore {
    func levels(_ key: CityKey) -> [String: Int] {
        Dictionary((state(key)?.streets ?? []).map { ($0.street, $0.level) }, uniquingKeysWith: max)
    }

    func openTaking(_ key: CityKey) -> RoadTakingRead? {
        state(key)?.takings.first { $0.open }
    }
}

enum RoadPage: Hashable {
    case jam(String)
    case roads
    case taking(String)
    case suit(String)
}

struct RoadPageView: View {
    var page: RoadPage
    var key: CityKey

    var body: some View {
        screen.mbPageLook(MBAppLook.city)
    }

    @ViewBuilder private var screen: some View {
        switch page {
        case .jam(let street): JamPage(key: key, street: street)
        case .roads: CityRoadsPage(key: key)
        case .taking(let id): TakingPage(key: key, takingID: id)
        case .suit(let id): SuitPage(key: key, takingID: id)
        }
    }
}

extension GameStore {
    func roadMoney(_ key: CityKey, _ value: Int) -> String {
        cityMapSummary(key)?.currency.amount(Double(value)) ?? amount(Double(value))
    }
}

struct RoadCard<Content: View>: View {
    var title: String = ""
    var side: String = ""
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            if !title.isEmpty {
                HStack(alignment: .firstTextBaseline) {
                    Text(title).mbText(.cardTitle)
                    Spacer(minLength: MB.Space.s)
                    Text(side).mbText(.caption, color: MB.inkSoft)
                }
            }
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct RoadRow: View {
    var title: String
    var detail: String = ""
    var value: String = ""
    var tint: Color = MB.ink
    var icon: MBIcon? = nil
    var iconTint: Color = MB.brass
    var detailMark: ClockMark? = nil

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: MB.Space.s) {
                if let icon { MBIconView(icon, size: MB.Icon.m, color: iconTint).frame(width: MB.Icon.l) }
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(title).mbText(.bodyStrong).fixedSize(horizontal: false, vertical: true)
                    if !detail.isEmpty {
                        HStack(alignment: .firstTextBaseline, spacing: MB.Space.xs) {
                            if let detailMark { ClockMarkView(mark: detailMark) }
                            Text(detail).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                Spacer(minLength: MB.Space.s)
                Text(value).mbText(.rowFigure, color: tint).lineLimit(1)
            }
            .padding(.vertical, MB.Space.xs)
            .frame(minHeight: MB.Space.touch)
            MBHairline()
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

struct RoadLegend: View {
    var ink: Color = MB.inkSoft

    var body: some View {
        HStack(spacing: MB.Space.m) {
            dot(CityMapTones.go, "Free")
            dot(CityMapTones.lineYellow, "Slow")
            dot(CityMapTones.stop, "Jam")
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("road-legend")
    }

    private func dot(_ tone: UInt32, _ words: String) -> some View {
        HStack(spacing: MB.Space.xs) {
            Circle().fill(Color(cgColor: CityMapTones.colour(tone))).frame(width: MB.Space.s, height: MB.Space.s)
            Text(words).mbText(.caption, color: ink)
        }
    }
}

struct RoadMapPanel: View {
    var key: CityKey
    var open: (RoadPage) -> Void
    var close: () -> Void
    @Environment(GameStore.self) private var store

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: MBLandShape.sheet, style: .continuous)
        VStack(alignment: .leading, spacing: MB.Space.s) {
            if let state = RoadStore.shared.state(key) {
                content(state)
            } else if let trouble = RoadStore.shared.trouble(key) {
                head("Traffic", line: RoadText.reason(trouble))
                Button("Try again") { Task { await RoadStore.shared.retry(key, store: store) } }
                    .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                    .accessibilityIdentifier("road-retry")
            } else {
                head("Traffic", line: "Loading the streets.")
                MBSkeletonCard(kind: .strip)
            }
        }
        .padding(MB.Space.page)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(shape.fill(CityMapGlass.card).mbMapShadow())
        .padding(.horizontal, MB.Space.s)
        .padding(.bottom, MB.Space.s)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("road-panel")
        .task(id: key) { await RoadStore.shared.load(key, store: store) }
    }

    @ViewBuilder private func content(_ state: RoadStateRead) -> some View {
        let jams: [RoadStreetRead] = state.streets.filter { $0.level > 0 }
        if let worst = jams.first(where: { $0.mine }) ?? jams.first {
            head("\(worst.level == 2 ? "Jam" : "Slow traffic") on \(worst.name)", line: since(worst) + "\(worst.trips) trips a day, room for \(worst.room).")
            effects(worst)
            Button(worst.mine ? "See why and what you can do" : "See who is on the road") { open(.jam(worst.street)) }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .accessibilityIdentifier("road-see-why")
        } else {
            head("No jams", line: "Every street has room right now.")
        }
        RoadLegend()
        Button("Road works and money") { open(.roads) }
            .buttonStyle(MBSecondaryButtonStyle(size: .regular))
            .accessibilityIdentifier("road-works")
    }

    private func head(_ title: String, line: String) -> some View {
        HStack(alignment: .top, spacing: MB.Space.s) {
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(title).mbText(.cardTitle)
                BuildNote(text: line)
            }
            Spacer(minLength: MB.Space.s)
            Button(action: close) {
                MBIconView(.close, size: MB.Icon.m, color: MB.ink)
                    .frame(width: MB.Space.touch, height: MB.Space.touch)
                    .contentShape(Rectangle())
            }
            .buttonStyle(MBPressStyle())
            .accessibilityLabel("Close")
            .accessibilityIdentifier("road-panel-close")
        }
    }

    private func since(_ street: RoadStreetRead) -> String {
        guard let since = street.since else { return "" }
        return "Since " + Date(timeIntervalSince1970: since).formatted(.dateTime.weekday(.wide)) + ". "
    }

    @ViewBuilder private func effects(_ street: RoadStreetRead) -> some View {
        let level: TrafficLevel = TrafficLevel(rawValue: street.level) ?? .free
        let mine: String = street.companies.first { $0.mine }?.name ?? "businesses here"
        RoadRow(title: "Deliveries to \(mine)", detail: "Slower and a bit dearer", value: "+\(Figures.percent(TrafficRules.timeExtra[level.rawValue], decimals: 0)) time", icon: .truck, iconTint: MB.loss)
        RoadRow(title: "Customers who drive", detail: "Fewer stop by", value: "-" + Figures.percent(TrafficRules.driveCut[level.rawValue], decimals: 0), icon: .group, iconTint: MB.loss)
        RoadRow(title: "Customers on foot", detail: "Not affected", icon: .person, iconTint: MB.gain)
    }
}
