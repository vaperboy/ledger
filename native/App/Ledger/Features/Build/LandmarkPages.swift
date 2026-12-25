import SwiftUI
import GameCore
import Businesses
import Simulation
import OnlineLogic
import LateGame

enum LatePage: Hashable, Identifiable {
    case landmarks
    case landmark(String)
    case supply(String)
    case events
    case host

    var id: Self { self }
}

struct LateGameMapRow: View {
    var open: (LatePage) -> Void

    var body: some View {
        HStack(spacing: MB.Space.s) {
            Button("Landmarks") {
                MBHaptics.play(.tick)
                open(.landmarks)
            }
            .buttonStyle(BuildButtonStyle(kind: .outline))
            .accessibilityIdentifier("build-landmarks")
            Button("Events") {
                MBHaptics.play(.tick)
                open(.events)
            }
            .buttonStyle(BuildButtonStyle(kind: .outline))
            .accessibilityIdentifier("build-events")
        }
    }
}

struct LateGameMapRoutes: ViewModifier {
    var key: CityKey
    @Binding var page: LatePage?
    var show: (String) -> Void
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) {
                if let kind = LandmarkShelf.shared.tapped, let row = LandmarkShelf.shared.rows[key.text]?.first(where: { $0.kind == kind }) {
                    LandmarkSiteCard(key: key, row: row, open: { (p: LatePage) in page = p })
                } else {
                    NewPlayerHeadStart(key: key, show: show)
                }
            }
            .task(id: key) {
                LandmarkShelf.shared.tapped = nil
                await LandmarkShelf.shared.load(key, store: store, online: online)
            }
            .navigationDestination(item: $page) { (p: LatePage) in LatePageView(page: p, key: key) }
    }
}

struct LatePageView: View {
    var page: LatePage
    var key: CityKey

    var body: some View {
        switch page {
        case .landmarks: LandmarkPage(key: key, kind: "stadium", listsOthers: true)
        case .landmark(let kind): LandmarkPage(key: key, kind: kind)
        case .supply(let kind): LandmarkSupplyPage(key: key, kind: kind)
        case .events: CityEventsPage(key: key)
        case .host: HostEventPage(key: key)
        }
    }
}

struct LandmarkPicture: View {
    var mark: CityLandmarkMark
    var height: CGFloat = 140

    var body: some View {
        if let composer = BuildingComposer.bundled, let art = CityLandmarkDressing.art(mark, composer: composer) {
            BuildingPicture(art: art, height: height)
        }
    }
}

struct LandmarkStageBar: View {
    var done: Int
    var stages: Int
    var part: Double

    var body: some View {
        HStack(spacing: MB.Space.xs) {
            ForEach(0..<max(1, stages), id: \.self) { (i: Int) in
                MBProgressBar(fraction: i < done ? 1 : i == done ? part : 0, tint: MB.gain, height: 7)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Stage \(min(done + 1, stages)) of \(stages)")
    }
}

struct LandmarkSiteCard: View {
    var key: CityKey
    var row: LandmarkRow
    var open: (LatePage) -> Void
    @Environment(GameStore.self) private var store

    var body: some View {
        let finished: Bool = row.status == "open"
        let needed: Double = row.materialNeeded ?? 0
        let supplied: Double = row.materialSupplied ?? 0
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(finished ? "\(EventWords.cityName(key, store: store)) \(LandmarkWords.title(row.kind))" : "\(LandmarkWords.title(row.kind)), stage \(row.stagesDone + 1) of \(row.stages)").mbText(.name)
                    Text(finished ? "Open. By \(row.funders.count) funders and \(row.suppliers.count) suppliers." : "Opens when every stage has its materials.")
                        .mbText(.caption, color: MB.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: MB.Space.s)
                Button {
                    LandmarkShelf.shared.tapped = nil
                } label: {
                    MBIconView(.close, size: MB.Icon.m, color: MB.ink).frame(width: MB.Space.touch, height: MB.Space.touch)
                }
                .buttonStyle(MBPressStyle())
                .accessibilityLabel("Close")
            }
            if finished {
                MBRow(title: LandmarkWords.gives(row.kind))
                BuildLine(label: row.upkeepPaid ? "Upkeep paid" : "Upkeep unpaid", value: store.compact(row.upkeep) + " a month")
                Button("See the wall") { open(.landmark(row.kind)) }
                    .buttonStyle(MBSecondaryButtonStyle())
                    .accessibilityIdentifier("landmark-card-wall")
                if row.kind == "stadium" {
                    Button("Host an event here") { open(.host) }
                        .buttonStyle(MBPrimaryButtonStyle())
                        .accessibilityIdentifier("landmark-card-host")
                }
            } else {
                LandmarkStageBar(done: row.stagesDone, stages: row.stages, part: needed > 0 ? supplied / needed : 0)
                BuildLine(label: "Materials for this stage", value: "\(store.compact(supplied)) of \(store.compact(needed))")
                BuildLine(label: "Still needed", value: store.compact(max(0, needed - supplied)), ruled: false)
                HStack(spacing: MB.Space.s) {
                    ForEach(row.materials, id: \.good) { (m: LandmarkMaterial) in
                        VStack(spacing: MB.Space.xxs) {
                            Text(LandmarkWords.good(m.good)).mbText(.caption)
                            Text(store.compact(m.price ?? 0)).mbText(.caption, color: MB.inkSoft)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                Button("Supply it") { open(.supply(row.kind)) }
                    .buttonStyle(MBPrimaryButtonStyle())
                    .disabled(!row.maySupply)
                    .accessibilityIdentifier("landmark-card-supply")
                if !row.maySupply { Text("You funded this landmark, so you cannot supply it.").mbText(.caption, color: MB.inkSoft) }
            }
        }
        .padding(MB.Space.page)
        .mbCard()
        .padding(MB.Space.page)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("landmark-card")
    }
}

struct LandmarkPage: View {
    var key: CityKey
    var kind: String
    var listsOthers = false
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online
    @State private var working = false
    @State private var message: String?
    @State private var pending: PendingAction?
    @State private var funding = false
    @State private var next: LatePage?

    private var shelf: LandmarkShelf { LandmarkShelf.shared }

    var body: some View {
        let row: LandmarkRow? = shelf.rows[key.text]?.first { $0.kind == kind }
        let pledge: LandmarkFundingRow? = shelf.funding[key.text]?.first { $0.kind == kind }
        MBTaskPage(title: listsOthers ? "Landmarks" : LandmarkWords.title(kind), subtitle: EventWords.cityName(key, store: store)) {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                LandmarkPicture(mark: CityLandmarkMark(kind: kind, opened: row?.status != "building", done: row?.stagesDone ?? 0, stages: row?.stages ?? LandmarkWords.stages(kind)), height: 180)
                HStack(alignment: .firstTextBaseline) {
                    Text(LandmarkWords.title(kind)).mbText(.dashFigure)
                    Spacer(minLength: MB.Space.s)
                    Text(store.compact(pledge?.target ?? LandmarkWords.price(kind))).mbText(.name)
                }
                Text("\(LandmarkWords.stages(kind)) weeks to build. \(LandmarkWords.gives(kind))").mbText(.body).fixedSize(horizontal: false, vertical: true)
                if let why = shelf.failed[key.text] {
                    MBEmptyState.error(title: why, retry: { Task { await reload() } })
                } else if !shelf.loaded(key) {
                    MBSkeletonCard(kind: .half)
                } else if let row, row.status == "open" {
                    openBlock(row)
                } else if let row {
                    buildingBlock(row)
                } else {
                    fundingBlock(pledge)
                }
                if let message { Text(message).mbText(.caption, color: MB.loss).fixedSize(horizontal: false, vertical: true) }
                if let row { wall(row) }
                if listsOthers { others }
            }
        }
        .mbConfirm($pending)
        .task { await reload() }
        .navigationDestination(item: $next) { (p: LatePage) in LatePageView(page: p, key: key) }
        .navigationDestination(isPresented: $funding) {
            if let page = LandmarkShelf.fundingPage { page(key, kind) }
        }
    }

    private func reload() async { await shelf.load(key, store: store, online: online) }

    private var others: some View {
        VStack(spacing: 0) {
            ForEach(LandmarkWords.kinds.filter { $0 != kind }, id: \.self) { (other: String) in
                Button {
                    MBHaptics.play(.tick)
                    next = .landmark(other)
                } label: {
                    HStack(spacing: MB.Space.s) {
                        LandmarkPicture(mark: CityLandmarkMark(kind: other, opened: true, done: 0, stages: 1), height: 44).frame(width: 64)
                        VStack(alignment: .leading, spacing: MB.Space.xxs) {
                            Text(LandmarkWords.title(other)).mbText(.name)
                            Text("\(store.compact(LandmarkWords.price(other))), \(LandmarkWords.stages(other)) weeks").mbText(.caption, color: MB.inkSoft)
                        }
                        Spacer(minLength: MB.Space.s)
                        MBIconView(.chevron, size: MB.Icon.s, color: MB.inkSoft)
                    }
                    .frame(minHeight: MB.Space.touch)
                    .contentShape(Rectangle())
                }
                .buttonStyle(MBPressStyle())
                .accessibilityIdentifier("landmark-\(other)")
                MBHairline()
            }
        }
    }

    private func fundingBlock(_ pledge: LandmarkFundingRow?) -> some View {
        let target: Double = pledge?.target ?? LandmarkWords.price(kind)
        let city: Double = pledge?.stateShare ?? 0
        let players: Double = max(0, (pledge?.raised ?? 0) - city)
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            MBProgressBar(fraction: target > 0 ? (pledge?.raised ?? 0) / target : 0, height: 7)
            HStack {
                Text("City \(store.compact(city))").mbText(.caption)
                Spacer()
                Text("Players \(store.compact(players))").mbText(.caption)
                Spacer()
                Text("\(store.compact(max(0, target - (pledge?.raised ?? 0)))) to go").mbText(.caption, color: MB.inkSoft)
            }
            if LandmarkShelf.fundingPage != nil {
                Button("Fund it with others") { funding = true }
                    .buttonStyle(MBPrimaryButtonStyle())
                    .accessibilityIdentifier("landmark-fund")
            }
            Text("Your name goes on the wall. No money back from it. If the sum is not reached in a year, everyone is repaid.")
                .mbText(.caption, color: MB.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func buildingBlock(_ row: LandmarkRow) -> some View {
        let needed: Double = row.materialNeeded ?? 0
        let supplied: Double = row.materialSupplied ?? 0
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            LandmarkStageBar(done: row.stagesDone, stages: row.stages, part: needed > 0 ? supplied / needed : 0)
            BuildLine(label: "Stage", value: "\(row.stagesDone + 1) of \(row.stages)")
            BuildLine(label: "Materials for this stage", value: "\(store.compact(supplied)) of \(store.compact(needed))", ruled: false)
            if row.maySupply {
                Button("Supply it") { next = .supply(row.kind) }
                    .buttonStyle(MBPrimaryButtonStyle())
                    .accessibilityIdentifier("landmark-supply")
            } else {
                Text("You funded this landmark, so you cannot supply it.").mbText(.caption, color: MB.inkSoft)
            }
        }
    }

    private func openBlock(_ row: LandmarkRow) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            MBStatusPill(text: row.upkeepPaid ? "Open" : "Upkeep unpaid", state: row.upkeepPaid ? .ok : .tight)
            BuildLine(label: "Upkeep every 28 days", value: store.compact(row.upkeep), ruled: false)
            if !row.upkeepPaid {
                Text("Unpaid upkeep leaves a quarter of the effect. The names stay on the wall.").mbText(.caption, color: MB.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Button("Pay upkeep") { payUpkeep(row) }
                .buttonStyle(MBSecondaryButtonStyle())
                .disabled(working)
                .accessibilityIdentifier("landmark-upkeep")
            if row.kind == "stadium" {
                Button("Host an event here") { next = .host }
                    .buttonStyle(MBPrimaryButtonStyle())
                    .accessibilityIdentifier("landmark-host")
            }
        }
    }

    private func payUpkeep(_ row: LandmarkRow) {
        pending = PendingAction(title: "Pay upkeep?", message: store.compact(row.upkeep) + " from your cash keeps it at full strength for 28 days.",
                                button: "Pay", amount: row.upkeep, currency: store.engine?.homeCurrency) {
            working = true
            Task {
                switch await LateGameOps.run("landmark_upkeep", ["id": .string(row.id)], store: store, online: online) {
                case .success: message = nil
                case .failure(let error): message = error.errorDescription
                }
                await reload()
                working = false
            }
        }
    }

    private func wall(_ row: LandmarkRow) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text("The wall").mbText(.name)
            ForEach(Array(row.funders.enumerated()), id: \.offset) { (_: Int, funder: LandmarkFunder) in
                BuildLine(label: funder.state ? "The city" : funder.mine ? "You" : funder.name ?? "A player", value: store.compact(funder.amount))
            }
            ForEach(row.suppliers, id: \.self) { (name: String) in BuildLine(label: name, value: "Supplier") }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("landmark-wall")
    }
}

struct LandmarkSupplyPage: View {
    var key: CityKey
    var kind: String
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online
    @State private var company = ""
    @State private var choosing = false
    @State private var good = ""
    @State private var amount: Double = 1_000_000_000
    @State private var deliveryKey: String?
    @State private var working = false
    @State private var message: String?
    @State private var pending: PendingAction?

    private var companies: [Company] { (store.engine?.state.companies ?? []).filter { $0.status == .open } }

    private var selectedCompany: String {
        companies.contains { "own.\($0.id)" == company } ? company : companies.first.map { "own.\($0.id)" } ?? ""
    }

    private func held(_ id: String) -> Int { Int((store.engine?.state.stockHeld(of: GoodID(rawValue: id)) ?? 0).rounded(.down)) }

    var body: some View {
        let row: LandmarkRow? = LandmarkShelf.shared.rows[key.text]?.first { $0.kind == kind }
        MBTaskPage(title: "Supply the \(LandmarkWords.title(kind).lowercased())", subtitle: row.map { "Stage \($0.stagesDone + 1) of \($0.stages)" } ?? "") {
            if let row, row.status == "building" {
                content(row)
            } else {
                MBEmptyState.nothingFound(title: "Nothing to supply right now")
            }
        }
        .mbConfirm($pending)
        .task { await LandmarkShelf.shared.load(key, store: store, online: online) }
    }

    private func content(_ row: LandmarkRow) -> some View {
        let needed: Int = Int(row.materialNeeded ?? 0)
        let supplied: Int = Int(row.materialSupplied ?? 0)
        let fresh: Bool = store.engine?.newPlayerProtection.active ?? false
        let groupSize: Int = store.engine?.state.liveCompanyCount ?? 0
        let room: Int = LandmarkRules.room(for: LandmarkRules.Supplier(companies: groupSize, newPlayer: fresh), needed: needed,
                                           taken: LandmarkRules.StageSupply(total: supplied, fromEstablished: supplied), daysOpen: 0)
        let materials: [LandmarkMaterial] = row.materials.filter { ($0.price ?? 0) > 0 }
        let chosen: String = materials.contains { $0.good == good } ? good : (materials.first { held($0.good) > 0 }?.good ?? materials.first?.good ?? "")
        let price: Double = materials.first { $0.good == chosen }?.price ?? 0
        let most: Int = price > 0 ? min(held(chosen), Int(Double(room) / price)) : 0
        let count: Int = max(0, Int(min(Double(most), amount)))
        let name: String = companies.first { "own.\($0.id)" == selectedCompany }?.name ?? "No company"
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            HStack(spacing: MB.Space.s) {
                MBRow(title: name, subtitle: "Your company, \(groupSize) \(groupSize == 1 ? "company" : "companies") in your group")
                if companies.count > 1 {
                    Button("Change") { choosing.toggle() }
                        .buttonStyle(MBQuietButtonStyle(textOnly: true))
                        .frame(minHeight: MB.Space.touch)
                        .accessibilityIdentifier("landmark-company-change")
                }
            }
            if choosing {
                ForEach(companies, id: \.id) { (c: Company) in
                    MBChoiceRow(title: c.name, selected: selectedCompany == "own.\(c.id)") {
                        company = "own.\(c.id)"
                        choosing = false
                    }
                    .accessibilityIdentifier("landmark-company-\(c.id)")
                }
            }
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                HStack(alignment: .firstTextBaseline) {
                    Text(store.compact(Double(room))).mbText(.dashFigure)
                    Spacer()
                    Text("you can deliver at most").mbText(.caption, color: MB.inkSoft)
                }
                Text("One supplier fills at most half a stage. A tenth of each stage is kept for new players.")
                    .mbText(.caption, color: MB.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(MB.Space.page)
            .mbCard()
            HStack {
                Text("What you hold").mbText(.name)
                Spacer()
                Text("Market price").mbText(.caption, color: MB.inkSoft)
            }
            ForEach(materials, id: \.good) { (m: LandmarkMaterial) in
                MBChoiceRow(title: LandmarkWords.good(m.good), subtitle: held(m.good) > 0 ? "\(held(m.good)) in stock" : "None in stock", trailing: store.compact(m.price ?? 0), selected: m.good == chosen) {
                    good = m.good
                    amount = 1_000_000_000
                    deliveryKey = nil
                }
                .accessibilityIdentifier("landmark-good-\(m.good)")
            }
            if most >= 1 {
                HStack(alignment: .firstTextBaseline) {
                    Text("\(count) units").mbText(.dashFigure)
                    Spacer()
                    Text(store.compact(Double(count) * price)).mbText(.dashFigure)
                }
                if most > 1 {
                    MBSlider(value: Binding(get: { Double(count) }, set: { (v: Double) in amount = v.rounded(); deliveryKey = nil }), range: 1...Double(most), step: 1, marks: [], label: "Units")
                        .accessibilityIdentifier("landmark-quantity")
                }
            }
            Button("Deliver and get paid") { confirm(row, good: chosen, count: count, price: price) }
                .buttonStyle(MBPrimaryButtonStyle())
                .disabled(working || most < 1 || selectedCompany.isEmpty || !row.maySupply)
                .accessibilityIdentifier("landmark-deliver")
            if let message { Text(message).mbText(.caption, color: MB.loss).fixedSize(horizontal: false, vertical: true) }
            Text("Paid once, straight away. After 2 weeks without a supplier, the import desk fills the gap.")
                .mbText(.caption, color: MB.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func confirm(_ row: LandmarkRow, good chosen: String, count: Int, price: Double) {
        pending = PendingAction(title: "Deliver \(count) \(LandmarkWords.good(chosen).lowercased())?",
                                message: "The goods leave your stock and you are paid " + store.compact(Double(count) * price) + ".",
                                button: "Deliver", alwaysAsk: true) { deliver(row, good: chosen, count: count) }
    }

    private func deliver(_ row: LandmarkRow, good chosen: String, count: Int) {
        let requestKey: String = deliveryKey ?? RequestKey.make()
        deliveryKey = requestKey
        let args: [String: JSONScalar] = ["id": .string(row.id), "company": .string(selectedCompany), "good": .string(chosen), "quantity": .number(Double(count))]
        working = true
        Task {
            switch await LateGameOps.run("landmark_supply", args, key: requestKey, store: store, online: online) {
            case .success(let result):
                let sent: Int = result.raw["quantity"].int
                let what: String = result.raw["good"].string
                store.act { (e: inout GameEngine) in _ = e.removeDeliveredGoods(what, quantity: sent, delivery: requestKey) }
                MBHaptics.play(.sealThud)
                deliveryKey = nil
                message = nil
            case .failure(let error):
                if error != .timedOut && error != .offline && error != .busy { deliveryKey = nil }
                message = error.errorDescription
            }
            await LandmarkShelf.shared.load(key, store: store, online: online)
            working = false
        }
    }
}
