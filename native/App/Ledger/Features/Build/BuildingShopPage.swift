import SwiftUI
import GameCore
import Countries
import Property
import Simulation

private enum ShopChange: String, CaseIterable, Hashable {
    case divide = "Divide"
    case join = "Join next door"
}

struct BuildingShopPage: View {
    var placeID: String
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online: OnlineSession?
    @State private var change: ShopChange = .divide
    @State private var sending = false
    @State private var pending: PendingAction?

    var body: some View {
        let read: BuildingFloorsRead? = store.engine?.buildingFloors(placeID: placeID)
        MBScroll {
            if let read {
                VStack(alignment: .leading, spacing: MB.Space.m) {
                    MBSegmented(selection: $change, items: ShopChange.allCases, title: { (c: ShopChange) -> String in c.rawValue }, label: "Change the shop",
                                identifier: { (c: ShopChange) -> String in "shop-change-" + (c == .divide ? "divide" : "join") })
                    switch change {
                    case .divide: divide(read)
                    case .join: join(read)
                    }
                }
                .padding(.horizontal, MB.Space.page)
            } else {
                MBEmptyState.nothingYet(title: "You no longer own this building.")
            }
        }
        .mbScreen(title: "Change the shop", subtitle: read.map { "\($0.address), street level" } ?? "")
        .mbConfirm($pending)
        .accessibilityIdentifier("building-shop")
    }

    private func card(_ art: ArtShape?, _ title: String, _ line: String, selected: Bool) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            if let art { BuildingPicture(art: art, height: 96) }
            Text(title).mbFace(14, 700, MB.ink)
            Text(line).mbFace(12, 500, MB.inkSoft).fixedSize(horizontal: false, vertical: true)
        }
        .padding(MB.Space.m)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .mbCard()
        .overlay(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).strokeBorder(MB.brass, lineWidth: selected ? MB.Stroke.rim : 0))
        .accessibilityElement(children: .combine)
    }

    private func nextArt(_ n: JoinOption) -> ArtShape? {
        guard let other = store.engine?.buildingFloors(placeID: n.placeID) else { return nil }
        return store.ownBuildingArt(other, floors: other.floors)
    }

    private func joinedLine(_ n: JoinOption) -> String {
        let shops: String = n.streetShops == 1 ? "One shop of" : "\(n.streetShops) shops,"
        return "\(shops) \(n.streetM2) m\u{00B2}, \(store.buildingMoney(Double(n.streetRent)))"
    }

    @ViewBuilder private func divide(_ read: BuildingFloorsRead) -> some View {
        let shops: [FloorUnitRead] = read.units.filter { $0.level == 0 }
        let divided: Bool = read.divided.contains(0)
        if let first = shops.first {
            let fair: Int = shops.reduce(0) { $0 + $1.fairRent }
            let m2: Int = shops.reduce(0) { $0 + $1.squareMetres }
            let halfRent: Int = divided ? fair : fair * FloorRules.smallUnitPercent / 100
            let wholeRent: Int = divided ? fair * 100 / FloorRules.smallUnitPercent : fair
            let art: ArtShape? = store.ownBuildingArt(read, floors: 1)
            HStack(alignment: .top, spacing: MB.Space.s) {
                card(art, "Now: \(divided ? "2 shops" : "1 shop")", divided ? "\(first.squareMetres) m\u{00B2} each, \(store.buildingMoney(Double(fair)))" : "\(m2) m\u{00B2}, \(store.buildingMoney(Double(fair)))", selected: false)
                card(art, "After: \(divided ? "1 shop" : "2 shops")", divided ? "\(m2) m\u{00B2}, \(store.buildingMoney(Double(wholeRent)))" : "\(m2 / 2) m\u{00B2} each, \(store.buildingMoney(Double(halfRent)))", selected: true)
            }
            .fixedSize(horizontal: false, vertical: true)
            Text(divided ? "One large shop again" : "Two small shops pay more").mbFace(17, 800, MB.ink, .title)
            let held: [FloorUnitRead] = shops.filter { $0.holder != nil }
            if !held.isEmpty {
                holderRow(held)
                MBHairline()
            }
            OwnBuildingRow(title: divided ? "Take the wall down" : "New wall and second door", detail: "Shop closed for \(FloorRules.dividingWeeks) weeks", value: store.buildingMoney(Double(read.divideFee)), icon: .wrench)
            if !divided {
                MBHairline()
                let more: Int = halfRent - fair
                OwnBuildingRow(title: "More rent a month", detail: more > 0 ? "Paid back in \(max(1, Int((Double(read.divideFee) / Double(more * 12)).rounded(.up)))) years" : "", value: "+\(store.buildingMoney(Double(more)))", tint: MB.gain, icon: .chartUp)
            }
            mainButton(read, held: held, divided: divided)
        }
        if let next = read.neighbours.first {
            HStack(spacing: MB.Space.s) {
                if let art = nextArt(next) { BuildingPicture(art: art, height: 48).frame(width: 48) }
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text("Or join \(next.address), yours too").mbFace(14, 700, MB.ink)
                    Text(joinedLine(next)).mbFace(12, 500, MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: MB.Space.s)
                Button("See") { change = .join }
                    .buttonStyle(BuildButtonStyle(kind: .outline))
                    .mbFixedUnlessLarge()
                    .accessibilityIdentifier("shop-see-join")
            }
        }
    }

    private func unnoticed(_ held: [FloorUnitRead]) -> [FloorUnitRead] {
        held.filter { (u: FloorUnitRead) -> Bool in
            if case .town = u.holder { return u.noticeWeeks == nil }
            return false
        }
    }

    private func companyUnit(_ held: [FloorUnitRead]) -> FloorUnitRead? {
        held.first { (u: FloorUnitRead) -> Bool in
            if case .company = u.holder { return true }
            return false
        }
    }

    private func playerUnit(_ held: [FloorUnitRead]) -> FloorUnitRead? {
        held.first { (u: FloorUnitRead) -> Bool in
            if case .player = u.holder { return true }
            return false
        }
    }

    @ViewBuilder private func holderRow(_ held: [FloorUnitRead]) -> some View {
        if !unnoticed(held).isEmpty {
            OwnBuildingRow(title: "The town tenant gets \(FloorRules.noticeWeeks) weeks notice", detail: "Moves out, then the shop can be changed", icon: .group)
        } else if let unit = companyUnit(held) {
            OwnBuildingRow(title: "\(unit.companyName ?? "Your business") is in the shop", detail: "Move it out, then the shop can be changed", icon: .group)
        } else if playerUnit(held) != nil {
            OwnBuildingRow(title: "A player rents the shop", detail: "Give notice on the floor first", icon: .group)
        } else if let weeks = held.compactMap(\.noticeWeeks).max() {
            OwnBuildingRow(title: "Notice given", detail: "The town tenant moves out in \(weeks) \(weeks == 1 ? "week" : "weeks")", icon: .group)
        }
    }

    @ViewBuilder private func mainButton(_ read: BuildingFloorsRead, held: [FloorUnitRead], divided: Bool) -> some View {
        let waiting: [FloorUnitRead] = unnoticed(held)
        if !waiting.isEmpty {
            Button("Give \(FloorRules.noticeWeeks) weeks notice") {
                pending = PendingAction(title: "Give notice", message: "The town tenant moves out in \(FloorRules.noticeWeeks) weeks.", button: "Give notice", alwaysAsk: true,
                                        run: { notice(waiting) })
            }
            .buttonStyle(BuildButtonStyle())
            .disabled(read.works != nil)
            .accessibilityIdentifier("shop-notice")
        } else if let unit = companyUnit(held) {
            Button("Move \(unit.companyName ?? "your business") out") {
                _ = store.floorAction { (e: inout GameEngine) -> Result<Void, FloorRefusal> in e.clearFloor(placeID: placeID, level: 0, part: unit.part) }
            }
            .buttonStyle(BuildButtonStyle())
            .disabled(read.works != nil)
            .accessibilityIdentifier("shop-move-out")
        } else if let unit = playerUnit(held) {
            Button("Open the floor") { store.push(.ownBuilding(placeID, .floor(level: 0, part: unit.part))) }
                .buttonStyle(BuildButtonStyle())
                .accessibilityIdentifier("shop-open-floor")
        } else {
            Button(divided ? "Make it one shop" : "Divide the shop") {
                pending = PendingAction(title: divided ? "Make it one shop" : "Divide the shop", message: "", button: "Pay \(store.buildingMoney(Double(read.divideFee)))", alwaysAsk: true,
                                        amount: Double(read.divideFee), currency: store.engine?.homeCurrency, run: { apply(!divided) })
            }
            .buttonStyle(BuildButtonStyle())
            .disabled(sending || !held.isEmpty || read.works != nil)
            .accessibilityIdentifier("shop-divide")
        }
    }

    private func notice(_ units: [FloorUnitRead]) {
        for unit in units {
            _ = store.floorAction { (e: inout GameEngine) -> Result<Void, FloorRefusal> in e.giveFloorNotice(placeID: placeID, level: 0, part: unit.part) }
        }
    }

    @ViewBuilder private func join(_ read: BuildingFloorsRead) -> some View {
        if let joined = read.joined {
            if let art = store.ownBuildingArt(read, floors: read.floors) { BuildingPicture(art: art, height: 180) }
            OwnBuildingRow(title: "Joined with \(joined.address)", detail: "Floors count as one place.")
            Button("Separate the two places") { separate() }
                .buttonStyle(BuildButtonStyle(kind: .outline))
                .disabled(sending)
                .accessibilityIdentifier("shop-separate")
        } else if read.neighbours.isEmpty {
            BuildNote(text: "Join needs a building next door that you own too.")
        } else {
            ForEach(read.neighbours) { (n: JoinOption) in
                HStack(alignment: .top, spacing: MB.Space.s) {
                    card(store.ownBuildingArt(read, floors: read.floors), read.address, "This one", selected: false)
                    card(nextArt(n), n.address, "Next door", selected: false)
                }
                .fixedSize(horizontal: false, vertical: true)
                OwnBuildingRow(title: "Join \(n.address)", detail: joinedLine(n), value: store.buildingMoney(Double(n.fee)))
                Button("Join \(n.address)") {
                    pending = PendingAction(title: "Join \(n.address)", message: "The two places become one.", button: "Pay \(store.buildingMoney(Double(n.fee)))", alwaysAsk: true,
                                            amount: Double(n.fee), currency: store.engine?.homeCurrency, run: { joinPlace(n) })
                }
                .buttonStyle(BuildButtonStyle())
                .disabled(sending || read.works != nil)
                .accessibilityIdentifier("shop-join")
            }
        }
    }

    private func run(_ call: @escaping @Sendable (any BuildingOnlineService) async throws -> Void, apply: @escaping (Bool) -> Void) {
        guard let service = store.buildingService else { return apply(true) }
        sending = true
        Task {
            defer { sending = false }
            do {
                try await call(service)
                apply(false)
                await online?.syncMarketMoney(store: store)
            } catch {
                store.show(OwnBuildingWords.refusal(error), tone: "warn")
            }
        }
    }

    private func apply(_ divided: Bool) {
        let id: String = placeID
        run({ (s: any BuildingOnlineService) in try await s.buildingDivide(place: id, level: 0, divided: divided) },
            apply: { (charged: Bool) in _ = store.floorAction { (e: inout GameEngine) -> Result<Void, FloorRefusal> in e.divideFloor(placeID: id, level: 0, divided: divided, charged: charged) } })
    }

    private func joinPlace(_ n: JoinOption) {
        let id: String = placeID
        run({ (s: any BuildingOnlineService) in try await s.buildingJoin(place: id, other: n.placeID) },
            apply: { (charged: Bool) in _ = store.floorAction { (e: inout GameEngine) -> Result<Void, FloorRefusal> in e.joinPlaces(placeID: id, with: n.placeID, charged: charged) } })
    }

    private func separate() {
        let id: String = placeID
        run({ (s: any BuildingOnlineService) in try await s.buildingSeparate(place: id) },
            apply: { (_: Bool) in _ = store.floorAction { (e: inout GameEngine) -> Result<Void, FloorRefusal> in e.separatePlaces(placeID: id) } })
    }
}
