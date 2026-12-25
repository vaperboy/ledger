import SwiftUI
import GameCore
import Businesses
import Property
import Simulation

struct CityJobsNearbyPage: View {
    var companyID: Int
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online: OnlineSession?
    @State private var rows: [CityServiceCustomerRow] = []
    @State private var open: String?

    private var model: CityServicesModel { CityServicesModel.shared }

    var body: some View {
        let company: Company? = store.engine?.state.company(companyID)
        CityServiceScreen(title: "Jobs near you", subtitle: company?.name ?? "", identifier: "service-nearby-page") {
            if let company, let engine = store.engine {
                page(company, engine)
            } else {
                CityServiceNote(text: "This company no longer exists.")
            }
        }
        .modifier(CompanyColours(companyID: companyID))
        .task(id: companyID) { await load() }
    }

    private func load() async {
        guard let company = store.engine?.state.company(companyID), let online else { return }
        await model.loadMap(CityKey(countryCode: company.countryCode, cityID: company.cityID), online: online)
        rows = await model.read(online) {
            try await $0.cityServiceStreets(company: CityServiceReads.key(company.id), country: company.countryCode, city: company.cityID)
        } ?? []
    }

    @ViewBuilder private func page(_ company: Company, _ engine: GameEngine) -> some View {
        let key = CityKey(countryCode: company.countryCode, cityID: company.cityID)
        let serves: Bool = CityServicesTuning.bundled.jobs.kinds.contains { kind in kind.trades.contains { $0.trade == company.type } }
        if serves {
            let jobs: [CityServiceJob] = Array(CityServiceReads.nearby(model.jobs[key] ?? [], trade: company.type, inbox: model.inbox).prefix(12))
            let streets: [CityServiceStreetRead] = CityServiceReads.streets(companyID: company.id, trade: company.type, rows: rows)
            let map: CityNeighbourhood? = store.cityMapSummary(key)?.read?.neighbourhood()
            if !jobs.isEmpty || streets.contains(where: \.mine) { CityJobSketch(jobs: jobs, map: map, streets: streets) }
            areas(company, streets)
            CityServiceHeading(title: "Jobs near you", trailing: engine.cityServiceTradeName(company.type))
            if jobs.isEmpty { CityServiceNote(text: "No open jobs for you right now. New ones appear as buildings need service.") }
            VStack(spacing: 0) {
                ForEach(Array(jobs.enumerated()), id: \.element.id) { (index: Int, job: CityServiceJob) in
                    let metres: Int? = map.flatMap { CityServiceReads.metresAway(placeID: job.placeID, company: company, engine: engine, map: $0) }
                    row(index + 1, job, trade: company.type, streets: streets, metres: metres, engine: engine)
                    if open == job.id { CityJobBid(job: job, onSent: { open = nil }) }
                    MBHairline()
                }
            }
            if CityServicesTuning.bundled.areas.trades.contains(company.type) {
                HStack(spacing: MB.Space.m) {
                    CityServiceIcon(icon: .worldMap)
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Win another street").mbText(.bodyStrong, color: MB.ink)
                        Text("\(CityServicesTuning.bundled.areas.minCustomers) customers there and more than half of its \(engine.cityServiceTradeName(company.type).lowercased())")
                            .mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                .padding(MB.Space.l)
                .mbCard(lift: .flat)
            }
        }
        link("Send an offer", "To a business that could use what you sell", icon: .tag, id: "service-new-offer", route: .offer(company.id))
        link("Deals and manager", "Weekly deals and what your manager accepts", icon: .handshake, id: "service-deals", route: .deals(company.id))
    }

    @ViewBuilder private func areas(_ company: Company, _ streets: [CityServiceStreetRead]) -> some View {
        let mine: [CityServiceStreetRead] = streets.filter(\.mine)
        if !mine.isEmpty {
            let percent: Int = CityServiceReads.travelPercent(companyID: company.id, trade: company.type, rows: rows)
            HStack(spacing: MB.Space.s) {
                Capsule().fill(MB.gain).frame(width: 18, height: 7).accessibilityHidden(true)
                Text(mine.count == 1 ? "1 street is yours" : "\(mine.count) streets are yours").mbText(.name, color: MB.ink)
                Spacer(minLength: MB.Space.s)
                if percent < 100 {
                    Text("Trips there cost \((Double(100 - percent) / 100).formatted(.percent.precision(.fractionLength(0)))) less")
                        .mbText(.caption, color: MB.inkSoft)
                }
            }
            .accessibilityElement(children: .combine)
        }
    }

    private func row(_ number: Int, _ job: CityServiceJob, trade: String, streets: [CityServiceStreetRead], metres: Int?, engine: GameEngine) -> some View {
        let yours: Bool = streets.contains { $0.mine && $0.street == CityServiceText.street(job.address) }
        let area: String = CityArea(rawValue: job.area)?.name() ?? ""
        return Button {
            MBHaptics.play(.tick)
            open = open == job.id ? nil : job.id
        } label: {
            HStack(spacing: MB.Space.m) {
                Text("\(number)").mbText(.smallFigure, color: MB.brass).frame(width: 26, height: 26).background(Circle().fill(MB.well)).dynamicTypeSize(...DynamicTypeSize.xxLarge)
                VStack(alignment: .leading, spacing: 0) {
                    Text(job.address).mbText(.name, color: MB.ink).lineLimit(2)
                    let place: String = job.government ? "Town hall, first offer wins" : yours ? "Your street" : area
                    Text(metres.map { "\(place), \($0.formatted()) m, \(CityStaffHomes.minutes(distance: $0)) min away" } ?? place)
                        .mbText(.caption, color: MB.inkSoft).lineLimit(2)
                }
                Spacer(minLength: MB.Space.s)
                VStack(alignment: .trailing, spacing: 0) {
                    Text(CityServiceText.money(job.market(for: trade), engine)).mbText(.rowFigure, color: job.government ? MB.gain : MB.ink)
                    if job.government {
                        Text("you get").mbText(.micro, color: MB.inkSoft)
                    } else {
                        RealTimeLabel(CityServiceText.left(CityServiceReads.hoursLeft(job.expiresAt, now: Date())) + " left", role: .micro)
                    }
                }
            }
            .frame(minHeight: MB.Space.touch)
            .padding(.vertical, MB.Space.s)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier("service-nearby-job")
    }

    private func link(_ title: String, _ detail: String, icon: MBIcon, id: String, route: CityServicesRoute) -> some View {
        Button { store.push(.cityServices(route)) } label: {
            HStack(spacing: MB.Space.m) {
                CityServiceIcon(icon: icon)
                VStack(alignment: .leading, spacing: 0) {
                    Text(title).mbText(.bodyStrong, color: MB.ink)
                    Text(detail).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: MB.Space.s)
                MBIconView(.chevron, size: MB.Icon.s, color: MB.inkSoft)
            }
            .padding(MB.Space.l)
            .mbCard(lift: .flat)
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier(id)
    }
}

struct CityJobSketch: View {
    var jobs: [CityServiceJob]
    var map: CityNeighbourhood? = nil
    var streets: [CityServiceStreetRead] = []

    var body: some View {
        GeometryReader { (g: GeometryProxy) in
            let spots: [CGPoint] = jobs.map { point($0) }
            let fit = CityJobFit(spots: spots.isEmpty ? ownSpots : spots, size: g.size)
            let shown: [CGPoint] = spots.map { fit.place($0) }
            let names: [String] = jobs.map { CityServiceText.street($0.address) }
            ZStack {
                Canvas { (context: inout GraphicsContext, size: CGSize) in draw(&context, fit) }
                ForEach(Array(jobs.enumerated()), id: \.element.id) { (index: Int, job: CityServiceJob) in
                    if names.firstIndex(of: names[index]) == index {
                        Text(names[index]).mbText(.micro, color: MB.ink).position(x: shown[index].x, y: shown[index].y - 20)
                    }
                    Text("\(index + 1)").mbText(.smallFigure, color: MB.ground)
                        .frame(width: 24, height: 24)
                        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                        .background(Circle().fill(MB.brass))
                        .position(shown[index])
                }
            }
        }
        .frame(height: 190)
        .background(RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous).fill(MB.well))
        .clipShape(RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous))
        .accessibilityHidden(true)
    }

    private func draw(_ context: inout GraphicsContext, _ fit: CityJobFit) {
        guard let map else { return }
        for ground in map.plan.grounds where ground.kind == .water {
            var path = Path()
            path.addLines(ground.outline.map { fit.place(CGPoint(x: $0.x, y: $0.y)) })
            path.closeSubpath()
            context.fill(path, with: .color(MB.brass.opacity(0.18)))
        }
        let edges: [CityStreetEdge] = map.plan.edges(in: fit.area)
        for edge in edges {
            context.stroke(line(edge, fit), with: .color(MB.inkSoft.opacity(edge.main ? 0.45 : 0.25)), lineWidth: edge.main ? 6 : 3)
        }
        for street in streets where street.mine {
            for edge in street.places.compactMap({ nearest(map.plan.spots[$0], edges) }) {
                context.stroke(line(edge, fit), with: .color(MB.gain), style: StrokeStyle(lineWidth: 7, lineCap: .round))
            }
        }
    }

    private var ownSpots: [CGPoint] {
        streets.filter(\.mine).flatMap(\.places).compactMap { id in
            map?.plan.spots[id].map { CGPoint(x: $0.x + $0.side * CityPlan.cell / 2, y: $0.y + $0.side * CityPlan.cell / 2) }
        }
    }

    private func point(_ job: CityServiceJob) -> CGPoint {
        guard let spot = map?.plan.spots[job.placeID] else {
            return CGPoint(x: job.x * CityPlan.cell, y: job.y * CityPlan.cell)
        }
        let half: Int = spot.side * CityPlan.cell / 2
        return CGPoint(x: spot.x + half, y: spot.y + half)
    }

    private func line(_ edge: CityStreetEdge, _ fit: CityJobFit) -> Path {
        var path = Path()
        path.move(to: fit.place(CGPoint(x: edge.from.x, y: edge.from.y)))
        path.addQuadCurve(to: fit.place(CGPoint(x: edge.to.x, y: edge.to.y)), control: fit.place(CGPoint(x: edge.bend.x, y: edge.bend.y)))
        return path
    }

    private func nearest(_ spot: CityPlanSpot?, _ edges: [CityStreetEdge]) -> CityStreetEdge? {
        guard let spot else { return nil }
        let x: Int = spot.x + spot.side * CityPlan.cell / 2
        let y: Int = spot.y + spot.side * CityPlan.cell / 2
        func away(_ edge: CityStreetEdge) -> Int { abs((edge.from.x + edge.to.x) / 2 - x) + abs((edge.from.y + edge.to.y) / 2 - y) }
        return edges.min { away($0) < away($1) }
    }
}

private struct CityJobFit {
    var middle: CGPoint
    var centre: CGPoint
    var scale: CGFloat
    var area: CityPlanRect

    init(spots: [CGPoint], size: CGSize) {
        let left: CGFloat = spots.map(\.x).min() ?? 0
        let top: CGFloat = spots.map(\.y).min() ?? 0
        let width: CGFloat = max((spots.map(\.x).max() ?? 0) - left, CGFloat(CityPlan.cell * 4))
        let height: CGFloat = max((spots.map(\.y).max() ?? 0) - top, CGFloat(CityPlan.cell * 4))
        let inset: CGFloat = 28
        scale = max(min((size.width - inset * 2) / width, (size.height - inset * 2) / height), 0.0001)
        middle = CGPoint(x: (left + (spots.map(\.x).max() ?? 0)) / 2, y: (top + (spots.map(\.y).max() ?? 0)) / 2)
        centre = CGPoint(x: size.width / 2, y: size.height / 2)
        let wide: CGFloat = size.width / scale
        let deep: CGFloat = size.height / scale
        area = CityPlanRect(x: Int(middle.x - wide / 2), y: Int(middle.y - deep / 2), width: Int(wide), depth: Int(deep))
    }

    func place(_ p: CGPoint) -> CGPoint {
        CGPoint(x: centre.x + (p.x - middle.x) * scale, y: centre.y + (p.y - middle.y) * scale)
    }
}

struct CityJobBid: View {
    var job: CityServiceJob
    var onSent: () -> Void = {}
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online: OnlineSession?
    @State private var price: Int?

    private var model: CityServicesModel { CityServicesModel.shared }

    var body: some View {
        if let engine = store.engine {
            let able: Company? = engine.state.companies.filter { $0.status == .open && job.trades.contains($0.type) }
                .max { job.market(for: $0.type) < job.market(for: $1.type) }
            let usual: Int = job.market(for: able?.type)
            let top: Int = CityServiceText.highest(usual, percent: job.government ? 100 : 115)
            let range: ClosedRange<Int> = CityServiceText.lowest(usual)...top
            let asked: Int = job.government ? usual : price ?? usual
            let sent: Bool = model.inbox?.sent.contains { $0.jobID == job.id && $0.status == "open" } ?? false
            VStack(alignment: .leading, spacing: MB.Space.s) {
                if sent {
                    CityServiceNote(text: "Your offer is waiting for an answer.")
                } else if let able {
                    HStack(spacing: MB.Space.s) {
                        MBIconView(.check, size: MB.Icon.s, color: MB.gain)
                        Text("\(able.name) can do it").mbText(.caption, color: MB.ink)
                    }
                    if job.government {
                        CityServiceNote(text: "Town job for \(CityServiceText.money(asked, engine)). The first to take it wins.")
                    } else {
                        CityServicePriceStepper(price: Binding(get: { asked }, set: { price = $0 }), range: range,
                                                text: CityServiceText.money(asked, engine), caption: "your price")
                        CityServiceNote(text: "You may ask \(CityServiceText.money(range.lowerBound, engine)) to \(CityServiceText.money(top, engine)). The owner picks one offer.")
                    }
                    Button(job.government ? "Take the job" : "Send offer") { send(able, asked) }
                        .buttonStyle(MBPrimaryButtonStyle(size: .large))
                        .disabled(model.sending)
                        .accessibilityIdentifier("service-bid-send")
                } else {
                    CityServiceNote(text: "None of your businesses can do this job.")
                }
            }
            .padding(.vertical, MB.Space.s)
        }
    }

    private func send(_ company: Company, _ asked: Int) {
        guard let online else { return }
        Task {
            if await model.send(.bid(job: job.id, company: CityServiceReads.key(company.id), price: asked), done: job.government ? "The job is yours." : "Offer sent.", online: online, store: store) {
                onSent()
            }
        }
    }
}

struct CityJobMapCard: View {
    var job: CityServiceJob
    var map: CityNeighbourhood
    var close: () -> Void
    @Environment(GameStore.self) private var store

    var body: some View {
        let mine: Bool = CityServicesModel.shared.inbox?.jobs.contains { $0.id == job.id } ?? false
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(alignment: .top, spacing: MB.Space.m) {
                CityServiceIcon(icon: .wrench)
                VStack(alignment: .leading, spacing: 0) {
                    Text("\(CityServiceReads.jobName(job.kind)), \(job.address)").mbText(.cardTitle, color: MB.ink).lineLimit(2)
                    Text(job.government ? "Town job" : mine ? "Your building" : posted).mbText(.caption, color: MB.inkSoft)
                }
                Spacer(minLength: MB.Space.s)
                Button(action: close) {
                    MBIconView(.close, size: MB.Icon.m, color: MB.ink)
                        .frame(width: MB.Space.touch, height: MB.Space.touch)
                        .contentShape(Rectangle())
                }
                .buttonStyle(MBPressStyle())
                .accessibilityLabel("Close")
                .accessibilityIdentifier("city-job-close")
            }
            if let engine = store.engine {
                HStack(alignment: .top, spacing: MB.Space.m) {
                    let trade: String? = engine.state.companies.first { $0.status == .open && job.trades.contains($0.type) }?.type
                    CityServiceFigure(value: CityServiceText.money(job.market(for: trade), engine), label: "price offered")
                    CityServiceFigure(value: CityServiceText.left(CityServiceReads.hoursLeft(job.expiresAt, now: Date())), label: "left of " + RealTimeWords.days(3), clock: .real)
                    if !mine, let near = nearest(engine) {
                        CityServiceFigure(value: "\(near.formatted()) m", label: "\(CityStaffHomes.minutes(distance: near)) min away")
                    }
                }
            }
            if mine {
                Button("Choose what to do") { store.push(.cityServices(.job(job.id))) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .accessibilityIdentifier("city-job-choose")
            } else {
                CityJobBid(job: job)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("city-job-card")
    }

    private var posted: String {
        let hours: Int = max(0, Int((Date().timeIntervalSince1970 - job.openedAt) / 3600))
        let ago: String = hours < 1 ? "just now" : hours < 24 ? (hours == 1 ? "1 hour ago" : "\(hours) hours ago") : (hours < 48 ? "1 day ago" : "\(hours / 24) days ago")
        return "Posted by \(job.poster ?? "the owner") \(ago)"
    }

    private func nearest(_ engine: GameEngine) -> Int? {
        let able: [Company] = engine.state.companies.filter { $0.status == .open && job.trades.contains($0.type) }
        return able.compactMap { (company: Company) -> Int? in
            CityServiceReads.metresAway(placeID: job.placeID, company: company, engine: engine, map: map)
        }.min()
    }
}
