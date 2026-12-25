import SwiftUI
import GameCore
import Businesses
import Simulation
import OnlineLogic

enum LatePage: Hashable, Identifiable {
    case landmarks
    case landmark(String)

    var id: Self { self }
}

struct LateGameMapRow: View {
    var open: (LatePage) -> Void

    var body: some View {
        Button("Landmarks") {
            MBHaptics.play(.tick)
            open(.landmarks)
        }
        .buttonStyle(BuildButtonStyle(kind: .outline))
        .accessibilityIdentifier("build-landmarks")
    }
}

struct LateGameMapRoutes: ViewModifier {
    var key: CityKey
    @Binding var page: LatePage?
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online

    func body(content: Content) -> some View {
        content
            .task(id: key) { await LandmarkShelf.shared.load(key, store: store, online: online) }
            .navigationDestination(item: $page) { (p: LatePage) in LatePageView(page: p, key: key) }
    }
}

struct LatePageView: View {
    var page: LatePage
    var key: CityKey

    var body: some View {
        switch page {
        case .landmarks: LandmarksPage(key: key)
        case .landmark(let kind): LandmarkPage(key: key, kind: kind)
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

struct LandmarksPage: View {
    var key: CityKey
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online
    @State private var chosen: LandmarkChoice?

    var body: some View {
        let shelf: LandmarkShelf = LandmarkShelf.shared
        MBTaskPage(title: "Landmarks", subtitle: "Built by many players") {
            VStack(alignment: .leading, spacing: MB.Space.l) {
                Text("A landmark pays its funders nothing. It helps every business in the city.")
                    .mbText(.body, color: MB.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
                if let why = shelf.failed[key.text] {
                    MBEmptyState.error(title: why, retry: { Task { await shelf.load(key, store: store, online: online) } })
                } else if !shelf.loaded(key) {
                    MBSkeletonCard(kind: .hero)
                } else {
                    ForEach(LandmarkWords.kinds, id: \.self) { (kind: String) in card(kind, shelf: shelf) }
                }
            }
        }
        .task { await shelf.load(key, store: store, online: online) }
        .navigationDestination(item: $chosen) { (c: LandmarkChoice) in LandmarkPage(key: key, kind: c.id) }
    }

    private func card(_ kind: String, shelf: LandmarkShelf) -> some View {
        let row: LandmarkRow? = shelf.rows[key.text]?.first { $0.kind == kind }
        let pledge: LandmarkFundingRow? = shelf.funding[key.text]?.first { $0.kind == kind }
        let mark = CityLandmarkMark(kind: kind, opened: row?.status != "building", done: row?.stagesDone ?? 0, stages: row?.stages ?? LandmarkWords.stages(kind))
        return Button {
            MBHaptics.play(.tick)
            chosen = LandmarkChoice(id: kind)
        } label: {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                LandmarkPicture(mark: mark, height: 120)
                HStack(alignment: .firstTextBaseline) {
                    Text(LandmarkWords.title(kind)).mbText(.name)
                    Spacer(minLength: MB.Space.s)
                    Text(state(kind, row, pledge)).mbText(.rowFigure, color: MB.inkSoft)
                }
                Text(LandmarkWords.gives(kind)).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
            .padding(MB.Space.page)
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("landmark-\(kind)")
    }

    private func state(_ kind: String, _ row: LandmarkRow?, _ pledge: LandmarkFundingRow?) -> String {
        if let row { return row.status == "open" ? "Open" : "Stage \(row.stagesDone + 1) of \(row.stages)" }
        if let pledge, pledge.status == "open", pledge.target > 0 { return "Funding \(Int(pledge.raised / pledge.target * 100))\u{2009}%" }
        return store.compact(LandmarkWords.price(kind))
    }
}

struct LandmarkChoice: Identifiable, Hashable {
    var id: String
}

struct LandmarkPage: View {
    var key: CityKey
    var kind: String
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online
    @State private var company: String = ""
    @State private var good: String = ""
    @State private var amount: Double = 1
    @State private var deliveryKey: String?
    @State private var working = false
    @State private var message: String?
    @State private var pending: PendingAction?
    @State private var funding = false

    private var shelf: LandmarkShelf { LandmarkShelf.shared }

    var body: some View {
        let row: LandmarkRow? = shelf.rows[key.text]?.first { $0.kind == kind }
        let pledge: LandmarkFundingRow? = shelf.funding[key.text]?.first { $0.kind == kind }
        MBTaskPage(title: LandmarkWords.title(kind)) {
            VStack(alignment: .leading, spacing: MB.Space.l) {
                LandmarkPicture(mark: CityLandmarkMark(kind: kind, opened: row?.status != "building", done: row?.stagesDone ?? 0, stages: row?.stages ?? LandmarkWords.stages(kind)), height: 180)
                Text(LandmarkWords.gives(kind)).mbText(.body).fixedSize(horizontal: false, vertical: true)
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
            }
        }
        .mbConfirm($pending)
        .task { await reload() }
        .navigationDestination(isPresented: $funding) {
            if let page = LandmarkShelf.fundingPage { page(key, kind) }
        }
    }

    private func reload() async { await shelf.load(key, store: store, online: online) }

    private func fundingBlock(_ pledge: LandmarkFundingRow?) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            MBFigureGrid(items: [
                MBFigureItem(label: "Price", value: store.compact(pledge?.target ?? LandmarkWords.price(kind))),
                MBFigureItem(label: "Stages", value: "\(LandmarkWords.stages(kind))"),
                MBFigureItem(label: "Raised", value: store.compact(pledge?.raised ?? 0))
            ])
            if let pledge, pledge.target > 0 { MBProgressBar(fraction: pledge.raised / pledge.target, height: 7) }
            Text("Funding is shared: invite players, or join one already open. Upkeep is paid by whoever keeps it open.")
                .mbText(.caption, color: MB.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
            if LandmarkShelf.fundingPage != nil {
                Button("Fund it with others") { funding = true }
                    .buttonStyle(MBPrimaryButtonStyle())
                    .accessibilityIdentifier("landmark-fund")
            }
        }
    }

    private func buildingBlock(_ row: LandmarkRow) -> some View {
        let needed: Double = row.materialNeeded ?? 0
        let supplied: Double = row.materialSupplied ?? 0
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            BuildLine(label: "Stage", value: "\(row.stagesDone + 1) of \(row.stages)")
            MBProgressBar(fraction: row.stages > 0 ? Double(row.stagesDone) / Double(row.stages) : 0, height: 7)
            BuildLine(label: "Materials this stage", value: "\(store.compact(supplied)) of \(store.compact(needed))", ruled: false)
            MBProgressBar(fraction: needed > 0 ? supplied / needed : 0, tint: MB.gain, height: 7)
            Text("Suppliers are paid market price. After two weeks without one the import desk fills the gap.")
                .mbText(.caption, color: MB.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
            if row.maySupply {
                supplyForm(row, room: max(0, needed - supplied))
            } else {
                Text("You funded this landmark, so you cannot supply it.").mbText(.caption, color: MB.inkSoft)
            }
        }
    }

    private var companies: [Company] { (store.engine?.state.companies ?? []).filter { $0.status == .open } }

    private func held(_ id: String) -> Int { Int((store.engine?.state.stockHeld(of: GoodID(rawValue: id)) ?? 0).rounded(.down)) }

    @ViewBuilder private func supplyForm(_ row: LandmarkRow, room: Double) -> some View {
        let materials: [LandmarkMaterial] = row.materials.filter { ($0.price ?? 0) > 0 }
        let chosenGood: String = materials.contains { $0.good == good } ? good : (materials.first { held($0.good) > 0 }?.good ?? materials.first?.good ?? "")
        let price: Double = materials.first { $0.good == chosenGood }?.price ?? 0
        let most: Int = price > 0 ? min(held(chosenGood), Int(room / price)) : 0
        Text("Deliver your goods").mbText(.name)
        if companies.isEmpty {
            MBEmptyState.nothingYet(title: "You need a company to supply a landmark.")
        } else {
            ForEach(companies, id: \.id) { (c: Company) in
                MBChoiceRow(title: c.name, selected: selectedCompany == "own.\(c.id)") { company = "own.\(c.id)" }
                    .accessibilityIdentifier("landmark-company-\(c.id)")
            }
            ForEach(materials, id: \.good) { (m: LandmarkMaterial) in
                MBChoiceRow(title: LandmarkWords.good(m.good), subtitle: "You hold \(held(m.good))", trailing: store.compact(m.price ?? 0), selected: m.good == chosenGood) {
                    good = m.good
                    amount = 1
                    deliveryKey = nil
                }
                .accessibilityIdentifier("landmark-good-\(m.good)")
            }
            if most >= 1 {
                let count: Int = min(most, max(1, Int(amount)))
                if most > 1 {
                    MBSlider(value: Binding(get: { Double(count) }, set: { (v: Double) in amount = v.rounded(); deliveryKey = nil }), range: 1...Double(most), step: 1, marks: [], label: "Units")
                        .accessibilityIdentifier("landmark-quantity")
                }
                BuildLine(label: "You get", value: "\(store.compact(Double(count) * price)) for \(count)", ruled: false)
                Button("Deliver") { confirm(row, good: chosenGood, count: count, price: price) }
                    .buttonStyle(MBPrimaryButtonStyle())
                    .disabled(working)
                    .accessibilityIdentifier("landmark-deliver")
            } else {
                Text(held(chosenGood) == 0 ? "You have none of this in stock." : "This stage has no room left for that much.")
                    .mbText(.caption, color: MB.inkSoft)
            }
        }
    }

    private var selectedCompany: String {
        companies.contains { "own.\($0.id)" == company } ? company : companies.first.map { "own.\($0.id)" } ?? ""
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
            await reload()
            working = false
        }
    }

    private func openBlock(_ row: LandmarkRow) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            MBStatusPill(text: row.upkeepPaid ? "Open" : "Upkeep unpaid", state: row.upkeepPaid ? .ok : .tight)
            BuildLine(label: "Upkeep every 28 days", value: store.compact(row.upkeep), ruled: false)
            if !row.upkeepPaid {
                Text("Unpaid upkeep lowers what it gives the city. The names stay on the wall.").mbText(.caption, color: MB.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Button("Pay upkeep") { payUpkeep(row) }
                .buttonStyle(MBSecondaryButtonStyle())
                .disabled(working)
                .accessibilityIdentifier("landmark-upkeep")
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
                BuildLine(label: funder.state ? "The state" : funder.mine ? "You" : funder.name ?? "A player", value: store.compact(funder.amount))
            }
            ForEach(row.suppliers, id: \.self) { (name: String) in BuildLine(label: name, value: "Supplier") }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("landmark-wall")
    }
}
