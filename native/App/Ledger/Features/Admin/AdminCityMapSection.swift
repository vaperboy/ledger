import SwiftUI
import Simulation
import Property

struct AdminCityMapSection: View {
    enum Tool: String, CaseIterable, Identifiable {
        case tram = "Tram stop", park = "Park", road = "Road"
        var id: String { rawValue }
        var kind: String { self == .tram ? "tram" : "park" }
    }

    let model: AdminCityModel
    @Binding var pending: PendingAction?
    @Environment(GameStore.self) private var store
    @State private var tool: Tool = .tram
    @State private var selection: String?
    @State private var drawn: CityMapScene?

    private var key: CityKey { CityKey(countryCode: model.country, cityID: model.town?.city ?? "") }

    var body: some View {
        AdminCityNotices(model: model)
        AdminTownPicker(model: model)
        MBSegmented(selection: $tool, items: Tool.allCases, title: { (t: Tool) -> String in t.rawValue }, label: "What to add",
                    identifier: { (t: Tool) -> String in "admin-map-" + (t == .road ? "road" : t.kind) })
        if let town = model.town {
            map
            if let selection, let read = store.cityMapSummary(key)?.read, let place = read.place(selection) {
                choice(town, place: place)
            } else {
                Text("Tap a place on the map.").mbText(.caption, color: MB.inkSoft).frame(maxWidth: .infinity)
            }
            added(town)
        } else {
            AdminCard { Text("No town figures yet.").mbText(.body, color: MB.inkSoft) }
        }
    }

    private var map: some View {
        let hour: Int = Calendar.current.component(.hour, from: Date())
        let job: CitySceneJob? = store.cityMapSummary(key).flatMap {
            store.citySceneJob(key, summary: $0, filter: .all, need: nil, hour: hour, layer: nil)
        }
        return ZStack {
            if let scene = drawn ?? CitySceneKeep.scene(key) {
                CityMapSurface(scene: scene, selection: selection, aim: CityMapAim(), ring: tool == .tram ? CityReachRead.gridRadius : nil) { (id: String?) in selection = id }
                    .accessibilityLabel("City map")
            } else {
                MBSkeletonCard(kind: .strip)
            }
        }
        .frame(height: 360)
        .clipShape(RoundedRectangle(cornerRadius: MB.Radius.control, style: .continuous))
        .task(id: key.text) {
            selection = nil
            drawn = nil
            await CityShared.shared.load(key)
        }
        .task(id: job?.stamp) {
            guard let job, let made = await CitySceneKeep.refresh(key, job: job) else { return }
            drawn = made
        }
    }

    @ViewBuilder private func choice(_ town: AdminCityState.Town, place: CityPlaceRead) -> some View {
        let reach: CityReachRead? = store.engine?.cityReach(placeID: place.id)
        AdminCard {
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                Text(tool.rawValue + ", " + place.place.address).mbText(.cardTitle, color: MB.ink)
                if let reach {
                    AdminFigureRow(title: "Homes within \(CityReachRead.minutes) minutes", value: reach.homes.formatted())
                    if tool != .road { AdminFigureRow(title: "Shops that gain walkers", value: reach.shops.formatted()) }
                }
                if tool == .tram {
                    AdminFigureRow(title: "Staff get to work faster", value: "Yes", tint: MB.gain)
                    AdminFigureRow(title: "Opens", value: "In a week")
                }
                if tool == .road { Text("Opens the next street in this area.").mbText(.caption, color: MB.inkSoft) }
            }
        }
        VStack(spacing: MB.Space.s) {
            Button(tool == .road ? "Open the next street" : "Place " + tool.rawValue.lowercased()) { confirm(town, place: place) }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .disabled(model.busy)
                .accessibilityIdentifier("admin-map-place")
            Text(tool == .tram ? "All players are told now." : "All players see it at once.").mbText(.caption, color: MB.inkSoft)
        }
        .frame(maxWidth: .infinity)
    }

    private func confirm(_ town: AdminCityState.Town, place: CityPlaceRead) {
        let what: Tool = tool
        let area: Int = place.place.area.rawValue
        pending = PendingAction.online(title: what == .road ? "Open the next street?" : "Place the \(what.rawValue.lowercased())?",
                                       effect: what == .tram ? "every player in \(town.name) is told now. It opens in a week." : "every player in \(town.name) sees it at once.", button: what == .road ? "Open" : "Place") {
            if what == .road { model.openStreet(city: town.city, area: area) } else { model.add(place: place.id, kind: what.kind) }
        }
    }

    @ViewBuilder private func added(_ town: AdminCityState.Town) -> some View {
        if !town.additions.isEmpty {
            AdminCard {
                VStack(spacing: 0) {
                    ForEach(town.additions) { (a: AdminCityState.Added) in
                        HStack {
                            AdminRow(title: a.kind == "tram" ? "Tram stop" : "Park",
                                     detail: (a.opensAt ?? 0) > TrustedClock.now().timeIntervalSince1970 ? a.address + ", opens " + CityAreaText.date(a.opensAt) : a.address)
                            Button("Remove") {
                                pending = PendingAction.online(title: "Remove it?", effect: "it leaves the map for every player.",
                                                               button: "Remove", destructive: true) { model.remove(a) }
                            }
                            .buttonStyle(MBQuietButtonStyle())
                            .accessibilityIdentifier("admin-map-remove-\(a.id)")
                        }
                    }
                }
            }
        }
    }
}
