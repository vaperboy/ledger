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

    private func card(_ title: String, _ line: String, selected: Bool) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(title).mbFace(14, 700, MB.ink)
            Text(line).mbFace(12, 500, MB.inkSoft)
        }
        .padding(MB.Space.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .overlay(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).strokeBorder(MB.brass, lineWidth: selected ? MB.Stroke.rim : 0))
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func divide(_ read: BuildingFloorsRead) -> some View {
        let shops: [FloorUnitRead] = read.units.filter { $0.level == 0 }
        let divided: Bool = read.divided.contains(0)
        if let first = shops.first {
            let fair: Int = shops.reduce(0) { $0 + $1.fairRent }
            let m2: Int = shops.reduce(0) { $0 + $1.squareMetres }
            let halfRent: Int = divided ? fair : fair * FloorRules.smallUnitPercent / 100
            let wholeRent: Int = divided ? fair * 100 / FloorRules.smallUnitPercent : fair
            HStack(spacing: MB.Space.s) {
                card("Now: \(divided ? "2 shops" : "1 shop")", divided ? "\(first.squareMetres) m\u{00B2} each, \(store.buildingMoney(Double(fair)))" : "\(m2) m\u{00B2}, \(store.buildingMoney(Double(fair)))", selected: false)
                card("After: \(divided ? "1 shop" : "2 shops")", divided ? "\(m2) m\u{00B2}, \(store.buildingMoney(Double(wholeRent)))" : "\(m2 / 2) m\u{00B2} each, \(store.buildingMoney(Double(halfRent)))", selected: true)
            }
            Text(divided ? "One large shop again" : "Two small shops pay more").mbFace(17, 800, MB.ink, .title)
            let let_: Bool = shops.contains { $0.holder != nil }
            if let_ { OwnBuildingRow(title: "The shop is let", detail: "Give notice on the floor first, then come back.", icon: .group) ; MBHairline() }
            OwnBuildingRow(title: divided ? "Take the wall down" : "New wall and second door", detail: "Shop closed for \(FloorRules.dividingWeeks) weeks", value: store.buildingMoney(Double(read.divideFee)), icon: .wrench)
            if !divided {
                MBHairline()
                let more: Int = halfRent - fair
                OwnBuildingRow(title: "More rent a month", detail: more > 0 ? "Paid back in \(max(1, Int((Double(read.divideFee) / Double(more * 12)).rounded(.up)))) years" : "", value: "+\(store.buildingMoney(Double(more)))", tint: MB.gain, icon: .chartUp)
            }
            Button(divided ? "Make it one shop" : "Divide the shop") {
                pending = PendingAction(title: divided ? "Make it one shop" : "Divide the shop", message: "", button: "Pay \(store.buildingMoney(Double(read.divideFee)))", alwaysAsk: true,
                                        amount: Double(read.divideFee), currency: store.engine?.homeCurrency, run: { apply(!divided) })
            }
            .buttonStyle(BuildButtonStyle())
            .disabled(sending || let_ || read.works != nil)
            .accessibilityIdentifier("shop-divide")
        }
        if let next = read.neighbours.first {
            HStack(spacing: MB.Space.s) {
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text("Or join \(next.address), yours too").mbFace(14, 700, MB.ink)
                    Text("One bigger place, \(store.buildingMoney(Double(next.fee))) to build").mbFace(12, 500, MB.inkSoft)
                }
                Spacer(minLength: MB.Space.s)
                Button("See") { change = .join }
                    .buttonStyle(BuildButtonStyle(kind: .outline))
                    .mbFixedUnlessLarge()
                    .accessibilityIdentifier("shop-see-join")
            }
        }
    }

    @ViewBuilder private func join(_ read: BuildingFloorsRead) -> some View {
        if let joined = read.joined {
            OwnBuildingRow(title: "Joined with \(joined.address)", detail: "Floors count as one place.")
            Button("Separate the two places") { separate() }
                .buttonStyle(BuildButtonStyle(kind: .outline))
                .disabled(sending)
                .accessibilityIdentifier("shop-separate")
        } else if read.neighbours.isEmpty {
            BuildNote(text: "Join needs a building next door that you own too.")
        } else {
            ForEach(read.neighbours) { (n: JoinOption) in
                OwnBuildingRow(title: "Join \(n.address)", detail: "Empty floors in both places", value: store.buildingMoney(Double(n.fee)))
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
