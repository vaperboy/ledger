import SwiftUI
import GameCore
import Businesses
import Countries
import Simulation

struct JamPage: View {
    var key: CityKey
    var street: String
    @Environment(GameStore.self) private var store
    @State private var next: RoadPage?
    @State private var working = false

    private var read: RoadStreetRead? { RoadStore.shared.state(key)?.streets.first { $0.street == street } }

    private var mine: [Int] {
        guard let engine = store.engine else { return [] }
        return engine.state.companies.filter { $0.status.isLive && $0.countryCode == key.countryCode && $0.cityID == key.cityID && engine.trafficStreet(companyID: $0.id) == street }.map(\.id)
    }

    var body: some View {
        let name: String = RoadText.street(street)
        MBTaskPage(title: "\((read?.level ?? 0) == 2 ? "Jam" : "Traffic") on \(name)", subtitle: mine.compactMap { store.engine?.state.company($0)?.name }.joined(separator: ", ")) {
            VStack(alignment: .leading, spacing: MB.Space.l) {
                if let read {
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        BuildNote(text: "\(name) has room for \(read.room)")
                        Text("\(read.trips) trips a day").mbFace(42, 300, read.level == 2 ? MB.loss : MB.ink, .figure)
                            .lineLimit(1).minimumScaleFactor(0.6)
                    }
                    .accessibilityElement(children: .combine)
                    road(read)
                    ForEach(mine, id: \.self) { (id: Int) in costs(id) }
                    ForEach(mine, id: \.self) { (id: Int) in choices(id, read) }
                } else {
                    MBSkeletonCard(kind: .hero)
                }
            }
        }
        .task { await RoadStore.shared.load(key, store: store) }
        .navigationDestination(item: $next) { (p: RoadPage) in RoadPageView(page: p, key: key) }
    }

    private func road(_ read: RoadStreetRead) -> some View {
        let vans: [RoadCompanyRead] = read.companies.filter { $0.vans > 0 }.sorted { $0.vans > $1.vans }
        let cars: Int = read.companies.reduce(0) { $0 + $1.cars }
        let most: Int = max(1, max(vans.first?.vans ?? 0, cars))
        return RoadCard(title: "Who is on the road", side: "trips a day") {
            ForEach(Array(vans.prefix(8).enumerated()), id: \.offset) { (_, c: RoadCompanyRead) in
                bar(c.name, c.mine ? "your vans" : "vans", c.vans, most, mine: c.mine)
            }
            if cars > 0 { bar("Customers who drive", "all shops", cars, most, mine: false) }
        }
    }

    private func bar(_ name: String, _ kind: String, _ trips: Int, _ most: Int, mine: Bool) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            HStack(spacing: MB.Space.xs) {
                Text(name).mbText(.body).lineLimit(1)
                Text(kind).mbText(.body, color: MB.inkSoft).lineLimit(1).layoutPriority(1)
                Spacer(minLength: MB.Space.s)
                Text("\(trips)").mbText(.rowFigure)
            }
            GeometryReader { (g: GeometryProxy) in
                ZStack(alignment: .leading) {
                    Capsule().fill(MBInk(MB.hairStrong))
                    Capsule().fill(MBInk(mine ? MB.brass : MB.loss))
                        .frame(width: max(MB.Space.s, g.size.width * CGFloat(trips) / CGFloat(most)))
                }
            }
            .frame(height: MB.Space.s)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func costs(_ id: Int) -> some View {
        if let engine = store.engine {
            let cost: JamCostRead = engine.jamCost(companyID: id)
            let own: CompanyTraffic = engine.companyTraffic(companyID: id)
            let load: String = Figures.percent(TrafficRules.costFactor(level: own.level, night: own.night) - 1, decimals: 0)
            let cut: String = Figures.percent(TrafficRules.driveCut[own.level.rawValue], decimals: 0)
            RoadCard(title: "What it costs you", side: "a week") {
                RoadRow(title: own.night ? "Night deliveries" : "Dearer deliveries", detail: "\(load) on each load",
                        value: "-" + store.roadMoney(key, Int(cost.deliveries.rounded())), tint: MB.loss, icon: .truck)
                RoadRow(title: "Fewer drive-in customers", detail: "\(cut) of them", value: "-" + store.roadMoney(key, Int(cost.customers.rounded())), tint: MB.loss, icon: .group)
            }
        }
    }

    @ViewBuilder private func choices(_ id: Int, _ read: RoadStreetRead) -> some View {
        if let engine = store.engine {
            let night: Bool = engine.companyTraffic(companyID: id).night
            let works: RoadProjectRead? = RoadStore.shared.state(key)?.projects.first { $0.street == street && $0.status != "done" }
            let supplierJam: Bool = SupplierBook.contracts(engine.state, companyID: id).contains {
                TrafficRules.sellerLevel(engine.state, sellerID: $0.sellerID ?? "").rawValue > engine.companyTraffic(companyID: id).level.rawValue
            }
            RoadCard(title: "What you can do") {
                RoadRow(title: "Deliver at night", detail: "Skips the jam, costs \(Figures.percent(TrafficRules.nightCost, decimals: 0)) on deliveries", value: night ? "On" : "", icon: .hourglass)
                if supplierJam {
                    Button { store.openApp(.market, request: .market(companyID: id)) } label: {
                        RoadRow(title: "Switch supplier", detail: "One of yours is behind a worse jam", value: "\u{203A}", icon: .exchange)
                    }
                    .buttonStyle(MBRowButtonStyle())
                    .accessibilityIdentifier("road-switch-supplier")
                }
                Button { next = .roads } label: {
                    RoadRow(title: "See the city road works", detail: works == nil ? "\(read.name) is not planned yet" : "\(read.name) is planned", value: "\u{203A}", icon: .worldMap)
                }
                .buttonStyle(MBRowButtonStyle())
                .accessibilityIdentifier("road-see-works")
            }
            Button(night ? "Deliver in the day" : "Deliver at night") {
                MBHaptics.play(.tick)
                working = true
                Task {
                    await RoadStore.shared.night(companyID: id, on: !night, store: store)
                    working = false
                }
            }
            .buttonStyle(MBPrimaryButtonStyle(size: .large))
            .disabled(working)
            .accessibilityIdentifier("road-night-\(id)")
        }
    }
}
