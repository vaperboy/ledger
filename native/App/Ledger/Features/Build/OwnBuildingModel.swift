import SwiftUI
import GameCore
import Businesses
import Countries
import Property
import Simulation

enum OwnBuildingPage: Hashable {
    case floors, rebuild, shop, style
    case floor(level: Int, part: Int)
}

enum OwnBuildingWords {
    static func floor(_ level: Int) -> String { "Floor \(level + 1)" }

    static func unit(_ unit: FloorUnitRead, divided: Bool) -> String {
        divided ? "\(floor(unit.level)), part \(unit.part + 1)" : floor(unit.level)
    }

    static func use(_ use: FloorUse) -> String {
        switch use {
        case .shop: return "Shop"
        case .office: return "Office"
        case .flat: return "Flats"
        }
    }

    static func space(_ use: FloorUse) -> String {
        switch use {
        case .shop: return "shop space"
        case .office: return "office space"
        case .flat: return "space for flats"
        }
    }

    static func refusal(_ error: Error) -> String {
        if let floor = error as? FloorRefusal { return floor.message }
        guard case OnlineError.rejected(let why) = error else { return error.localizedDescription }
        switch why {
        case _ where why.contains("floor_let"): return "Someone is on this floor."
        case _ where why.contains("floor_taken"): return "This floor has just been taken."
        case _ where why.contains("price_changed"): return "The price has changed. Look again."
        case _ where why.contains("insufficient_funds"): return "You do not have enough money for this."
        case _ where why.contains("outside_band"): return "That rent is too far from what the floor is worth."
        case _ where why.contains("own_listing"): return "You cannot rent your own floor."
        case _ where why.contains("not_owned"): return "The city does not list you as the owner of this place."
        case _ where why.contains("too_tall"): return "The city does not allow a building that tall here."
        case _ where why.contains("works_under_way"): return "Building work is already under way."
        case _ where why.contains("stale_week"): return "Your game is still saving. Try again soon."
        case _ where why.contains("joined_building"): return "Separate the two places first."
        case _ where why.contains("not_next_door"): return "Only a place next door that you own can be joined."
        default: return "The city did not accept this."
        }
    }
}

extension GameStore {
    var buildingService: (any BuildingOnlineService)? { OnlineBackend.shared as? any BuildingOnlineService }

    func buildingServer(_ placeID: String) async -> BuildingServerRead? {
        guard let service = buildingService, let read = try? await service.buildingGet(place: placeID) else { return nil }
        if read.owned {
            act { (e: inout GameEngine) in
                for unit in read.units {
                    let rent: Double? = unit.tenant != nil && !unit.mine ? unit.rent.map { Double($0) } : nil
                    e.setFloorTenant(placeID: read.placeID, level: unit.level, part: unit.part, playerRent: rent)
                }
            }
        }
        return read
    }

    func followSharedRebuilds() async {
        guard let service = buildingService, let waiting = try? await service.buildingRebuildWaiting() else { return }
        for works in waiting {
            let built: Bool = act { (e: inout GameEngine) -> Bool in
                e.followSharedRebuild(placeID: works.placeID, floors: works.floors, readyWeek: works.startWeek + works.needWeeks, cost: works.cost)
            } ?? false
            if built { _ = try? await service.buildingRebuildDone(place: works.placeID) }
        }
    }

    func floorAction(_ body: (inout GameEngine) -> Result<Void, FloorRefusal>) -> Bool {
        guard let result: Result<Void, FloorRefusal> = act(body) else { return false }
        if case .failure(let why) = result {
            show(why.message, tone: "warn")
            return false
        }
        return true
    }

    func ownBuildingArt(_ read: BuildingFloorsRead, floors: Int, style: String? = nil) -> ArtShape? {
        guard let composer = BuildingComposer.bundled, let place = engine?.cityPlace(of: read.ref) else { return nil }
        let request = BuildingRequest(country: read.country, style: style ?? ownBuildingStyle(read), floors: floors, floorM2: read.floorM2, side: place.side,
                                      seed: CityHash.text(read.placeID), tenants: [])
        return composer.building(request, look: composer.look(request, near: []))
    }

    func ownBuildingStyle(_ read: BuildingFloorsRead) -> String {
        let spot = cityKey(of: read.ref)
        let listed: String? = spot.flatMap { (s: (key: CityKey, placeID: String)) -> String? in
            CityShared.shared.town(s.key)?.browse.holders.first { $0.placeID == s.placeID }?.style
        }
        return listed ?? engine?.cityPlace(of: read.ref)?.style ?? ""
    }

    func buildingMoney(_ value: Double) -> String { engine?.homeCurrency.amount(value) ?? String(Int(saturating: value)) }
}

struct OwnBuildingRow: View {
    var title: String
    var detail: String = ""
    var value: String = ""
    var tint: Color = MB.ink
    var icon: MBIcon? = nil
    var valueMark: ClockMark? = nil

    var body: some View {
        HStack(alignment: icon == nil ? .firstTextBaseline : .center, spacing: MB.Space.s) {
            if let icon { MBIconView(icon, size: MB.Icon.m, color: MB.brass).frame(width: 28).accessibilityHidden(true) }
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(title).mbFace(14, 700, MB.ink)
                if !detail.isEmpty { Text(detail).mbFace(12, 500, MB.inkSoft).fixedSize(horizontal: false, vertical: true) }
            }
            Spacer(minLength: MB.Space.s)
            if let valueMark { ClockMarkView(mark: valueMark) }
            if !value.isEmpty { Text(value).mbFace(14, 800, tint, .figure).lineLimit(1).minimumScaleFactor(0.7) }
        }
        .frame(minHeight: MB.Space.touch)
        .accessibilityElement(children: .combine)
    }
}

struct OwnBuildingChoice: View {
    var title: String
    var detail: String
    var value: String = ""
    var selected: Bool
    var pick: () -> Void

    var body: some View {
        Button(action: pick) {
            HStack(spacing: MB.Space.m) {
                Circle().strokeBorder(MB.brass, lineWidth: selected ? 7 : 1.5).frame(width: 22, height: 22)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(title).mbFace(14, 700, MB.ink)
                    Text(detail).mbFace(12, 500, MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if !value.isEmpty { Text(value).mbFace(14, 800, MB.ink, .figure).lineLimit(1).minimumScaleFactor(0.7) }
            }
            .padding(MB.Space.m)
            .mbCard()
            .overlay(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).strokeBorder(MB.brass, lineWidth: selected ? MB.Stroke.rim : 0))
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct OwnBuildingStats: View {
    var items: [(value: String, label: String)]

    var body: some View {
        HStack(alignment: .top, spacing: MB.Space.s) {
            ForEach(Array(items.enumerated()), id: \.offset) { (_: Int, item: (value: String, label: String)) in
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(item.value).mbFace(17, 800, MB.ink, .figure).lineLimit(1).minimumScaleFactor(0.6)
                    Text(item.label).mbFace(11, 600, MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
            }
        }
        .padding(MB.Space.m)
        .mbCard()
    }
}

struct OwnBuildingScreen: View {
    var placeID: String
    var page: OwnBuildingPage

    var body: some View {
        switch page {
        case .floors: BuildingFloorsPage(placeID: placeID)
        case .floor(let level, let part): BuildingFloorPage(placeID: placeID, level: level, part: part)
        case .rebuild: BuildingRebuildPage(placeID: placeID)
        case .shop: BuildingShopPage(placeID: placeID)
        case .style: BuildingStylePage(placeID: placeID)
        }
    }
}

struct OwnBuildingCard: View {
    var read: BuildingFloorsRead
    var areaName: String
    var open: () -> Void
    var details: () -> Void
    var close: () -> Void
    @Environment(GameStore.self) private var store

    var body: some View {
        let earning: Int = read.units.filter { $0.holder != nil }.count
        let empty: FloorUnitRead? = read.units.first { $0.holder == nil }
        let room: Int = read.rebuild.last.map { $0.floors - read.floors } ?? 0
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(alignment: .top, spacing: MB.Space.s) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("\(read.address), yours").mbFace(17, 800, MB.ink, .title).lineLimit(2)
                    Text("\(areaName), \(read.floors) floors, \(store.buildingMoney(read.monthlyIncome)) a month in rent").mbFace(12, 500, MB.inkSoft).lineLimit(2)
                }
                Spacer(minLength: MB.Space.s)
                Button(action: close) {
                    MBIconView(.close, size: MB.Icon.m, color: MB.ink)
                        .frame(width: MB.Space.touch, height: MB.Space.touch)
                        .contentShape(Rectangle())
                }
                .buttonStyle(MBPressStyle())
                .accessibilityLabel("Close")
                .accessibilityIdentifier("city-place-close")
            }
            line(true, "\(earning) of \(read.units.count) floors are earning")
            if let empty {
                line(false, empty.emptyWeeks.map { "\(OwnBuildingWords.floor(empty.level)) has been empty \($0 * 7) days" } ?? "\(OwnBuildingWords.floor(empty.level)) is empty")
            }
            if room > 0 { line(true, room == 1 ? "Room for 1 more floor" : "Room for \(room) more floors") }
            Button("Open the building", action: open)
                .buttonStyle(BuildButtonStyle())
                .accessibilityIdentifier("city-open-building")
            Button("Place details", action: details)
                .buttonStyle(BuildButtonStyle(kind: .outline))
                .accessibilityIdentifier("city-see")
        }
    }

    private func line(_ good: Bool, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
            MBIconView(good ? .check : .close, size: MB.Icon.s, color: good ? MB.gain : MB.loss)
            Text(text).mbFace(13, 500, MB.ink).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}
