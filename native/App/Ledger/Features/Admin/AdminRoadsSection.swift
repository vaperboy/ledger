import SwiftUI
import Countries
import Simulation

struct AdminRoadsSection: View {
    @Binding var pending: PendingAction?
    @Environment(GameStore.self) private var store
    @State private var kind = "widen"
    @State private var street: String?
    @State private var plan: RoadPlanRead?
    @State private var note: String?
    @State private var working = false
    @State private var startKey = UUID()

    private var key: CityKey { store.cityKey(store.engine?.state.player.cityID ?? "") }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text((store.engine?.roadCityName(countryCode: key.countryCode, cityID: key.cityID) ?? "") + ", only you see this").mbText(.caption, color: MB.inkSoft)
            MBSegmented(selection: $kind, items: ["widen", "new"], title: { (k: String) in k == "new" ? "New road" : "Widen street" }, label: "Kind",
                        identifier: { (k: String) in "admin-road-kind-" + k })
            streets
            if let plan { summary(plan) }
            if let note { BuildNote(text: note, color: MB.loss) }
        }
        .task { await RoadStore.shared.load(key, store: store) }
        .task(id: (street ?? "") + kind) { await read() }
    }

    private var streets: some View {
        AdminCard {
            VStack(spacing: 0) {
                let list: [RoadStreetRead] = Array((RoadStore.shared.state(key)?.streets ?? []).prefix(8))
                if list.isEmpty { BuildNote(text: "No traffic to read yet.") }
                ForEach(list) { (s: RoadStreetRead) in
                    Button {
                        MBHaptics.play(.tick)
                        street = s.street
                        startKey = UUID()
                    } label: {
                        AdminRow(title: s.name, detail: "\(s.trips) trips a day, room for \(s.room)", value: street == s.street ? "Chosen" : "")
                    }
                    .buttonStyle(MBRowButtonStyle())
                    .accessibilityIdentifier("admin-road-street")
                }
            }
        }
    }

    private func summary(_ plan: RoadPlanRead) -> some View {
        let short: Bool = plan.balance < plan.works + plan.purchases
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            if let scene = planScene(plan), let first = plan.places.first {
                CityMapSurface(scene: scene, selection: first.placeID, aim: CityMapAim(placeID: first.placeID, serial: 1)) { (_: String?) in }
                    .frame(height: 180)
                    .clipShape(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous))
                    .allowsHitTesting(false)
                    .id(plan.street + plan.kind)
                    .accessibilityLabel("Map of the planned road and the places it takes")
            }
            AdminCard {
                VStack(spacing: 0) {
                    AdminRow(title: RoadText.street(plan.street))
                    AdminRow(title: "Trips a day now", value: "\(plan.trips)")
                    AdminRow(title: "Room after", value: "\(plan.roomAfter)")
                    AdminRow(title: "Work takes", value: "\(plan.weeks) game weeks")
                }
            }
            AdminCard {
                VStack(spacing: 0) {
                    AdminRow(title: "Takes \(plan.places.count) places", detail: "Each owner gets 4 weeks")
                    ForEach(plan.places) { (p: RoadPlanPlace) in
                        AdminRow(title: p.address, detail: p.owner ?? "Nobody", value: store.roadMoney(key, p.total))
                    }
                }
            }
            AdminCard {
                VStack(spacing: 0) {
                    AdminRow(title: "Road works", value: store.roadMoney(key, plan.works))
                    AdminRow(title: "Buying the places", value: store.roadMoney(key, plan.purchases))
                    AdminRow(title: "Road money now", value: store.roadMoney(key, plan.balance), valueTint: short ? MB.loss : MB.gain)
                }
            }
            Button("Start road project") {
                pending = PendingAction.online(title: "Start this road project?", effect: "owners get notice now and the money is set aside. It is logged.",
                                               button: "Start", tone: .info, icon: "flag") { start(plan) }
            }
            .buttonStyle(MBPrimaryButtonStyle(size: .large))
            .disabled(working || short || plan.places.isEmpty)
            .accessibilityIdentifier("admin-road-start")
            BuildNote(text: "You will be asked once more.")
        }
    }

    private func planScene(_ plan: RoadPlanRead) -> CityMapScene? {
        guard var scene = CitySceneKeep.scene(key) else { return nil }
        let places: [CityPlaceRead] = store.cityMapSummary(key)?.read?.places ?? []
        scene.planned = RoadLines.make(levels: [plan.street: 2], places: places, items: scene.items, roads: scene.roads)
        let items: [String: CityMapItem] = Dictionary(scene.items.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        scene.tags = plan.places.compactMap { (p: RoadPlanPlace) -> CityMapTag? in
            items[p.placeID].map { CityMapTag(at: scene.spot($0), text: p.address, tone: .info) }
        }
        return scene
    }

    private func read() async {
        plan = nil
        note = nil
        guard let street, let service = ServerWorldStore.shared.service else { return }
        do {
            plan = try await service.roadPlan(country: key.countryCode, city: key.cityID, street: street, kind: kind)
        } catch {
            note = RoadStore.refusal(error)
        }
    }

    private func start(_ plan: RoadPlanRead) {
        working = true
        Task {
            do {
                guard let service = ServerWorldStore.shared.service else { throw OnlineError.offline }
                try await service.roadStart(key: startKey, country: key.countryCode, city: key.cityID, street: plan.street, kind: plan.kind)
                startKey = UUID()
                await RoadStore.shared.load(key, store: store)
                await read()
            } catch {
                note = RoadStore.refusal(error)
            }
            working = false
        }
    }
}
