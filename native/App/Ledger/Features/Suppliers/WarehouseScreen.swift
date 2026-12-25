import SwiftUI
import GameCore
import Countries
import Businesses
import Property
import Simulation

struct WarehouseScreen: View {
    @Environment(GameStore.self) var store
    @ObservedObject private var deals = GoodsDealsStore.shared
    @State private var harbour: HarbourSiteRead?

    static func standardArt(country: String) -> ArtShape? {
        guard let composer = BuildingComposer.bundled else { return nil }
        let request = BuildingRequest(country: country, style: CityTuning.bundled.styles(country: country).first?.id ?? "", floors: 1, side: 2, seed: 0,
                                      tenants: ["wholesale"])
        return composer.company(trade: "wholesale", request: request) ?? composer.building(request, look: composer.look(request, near: []))
    }

    var body: some View {
        if let e = store.engine {
            let code: String = e.state.homeCountryCode
            let reads: [WarehouseCountryRead] = e.warehouseReads()
            let read: WarehouseCountryRead? = reads.first { (r: WarehouseCountryRead) -> Bool in r.active } ?? reads.first { (r: WarehouseCountryRead) -> Bool in r.countryCode == code }
            let building: Building? = e.state.buildingsOwned().first { (b: Building) -> Bool in read?.ownBuildingIDs.contains(b.id) == true }
            let board: WarehouseBoardWire? = deals.board
            let mine: [WarehouseSpaceWire] = (board?.spaces ?? []).filter { (s: WarehouseSpaceWire) -> Bool in s.mine }
            let others: [WarehouseSpaceWire] = (board?.spaces ?? []).filter { (s: WarehouseSpaceWire) -> Bool in !s.mine }
            MBScroll {
                VStack(alignment: .leading, spacing: MB.Space.l) {
                    if let art = building.flatMap({ (b: Building) -> ArtShape? in store.buildingPicture(b.assetRef, kind: b.kind, floors: b.floors) }) ?? Self.standardArt(country: code) {
                        BuildingPicture(art: art, height: 190)
                    }
                    if let read { savings(read, e) }
                    if let harbour, read?.active != true { find(harbour, e) }
                    if let read, read.floorM2 > 0 { floorArea(read) }
                    ForEach(mine) { (s: WarehouseSpaceWire) in space(s, e) }
                    if deals.problem != .missing, let board, !board.places.isEmpty {
                        NavigationLink { WarehouseRentOutScreen(countryCode: code) } label: { Text(mine.isEmpty ? "Rent out space" : "Change the rent").frame(maxWidth: .infinity) }
                            .buttonStyle(MBSecondaryButtonStyle(size: .large))
                            .accessibilityIdentifier("warehouse-rent-out")
                    }
                    if deals.problem != .missing, !others.isEmpty {
                        Text("Rent space from others").mbText(.cardTitle).accessibilityAddTraits(.isHeader)
                        MBRowStack {
                            ForEach(others) { (s: WarehouseSpaceWire) in offer(s, e) }
                        }
                    }
                    if let failure = deals.failure, failure != .notOnServer { rentingNotice(failure) }
                }
                .padding(.bottom, MB.Space.l)
            }
            .accessibilityIdentifier("warehouse")
            .mbScreen(title: "Harbour warehouse", subtitle: building.flatMap { (b: Building) -> String? in e.cityPlace(of: b.assetRef)?.address } ?? "")
            .task { await load() }
        }
    }

    @ViewBuilder private func savings(_ r: WarehouseCountryRead, _ e: GameEngine) -> some View {
        let cur: Currency = DeliveryMoney.home(e)
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(r.active ? "Saves your companies every game month" : "With a warehouse here you save each game month").mbText(.body, color: MB.ink)
                .fixedSize(horizontal: false, vertical: true)
            Text(DeliveryMoney.total(r.weeklySaving * 52 / 12, cur)).mbText(.bigFigure, color: MB.gain).lineLimit(1).minimumScaleFactor(0.6)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("warehouse-saving")
        if r.savers.isEmpty {
            MBEmptyState.nothingYet(title: "None of your companies buys imports yet.")
        } else {
            MBRowStack {
                ForEach(r.savers) { (s: WarehouseSaverRead) in
                    MBRow(title: s.name, subtitle: DeliveryWords.savedGoods(s.goods), leading: { logo(s.companyID, e) }, trailing: {
                        Text(DeliveryMoney.total(s.weeklySaving * 52 / 12, cur)).mbText(.rowFigure, color: MB.ink)
                    })
                }
            }
        }
        if r.weeklyUpkeep > 0 {
            Text("Upkeep \(DeliveryMoney.total(r.weeklyUpkeep * 52 / 12, cur)) a game month").mbText(.caption, color: MB.inkSoft)
        }
    }

    private func find(_ site: HarbourSiteRead, _ e: GameEngine) -> some View {
        VStack(spacing: MB.Space.xs) {
            Button { store.showOnMap(offerID: "city:" + site.placeID) } label: { Text("Find a warehouse at the harbour").frame(maxWidth: .infinity) }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .accessibilityIdentifier("warehouse-find")
            Text("Land at \(site.address) costs \(DeliveryMoney.total(Double(site.price), DeliveryMoney.home(e))). Then build a warehouse on it.")
                .mbText(.caption, color: MB.inkSoft)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func rentingNotice(_ failure: GoodsDealsFailure) -> some View {
        VStack(spacing: MB.Space.xs) {
            Text(failure == .notSignedIn ? "Sign in to rent space out or from others." : "Renting space did not load.")
                .mbText(.caption, color: MB.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
            if failure == .failed {
                Button("Try again") { Task { await load() } }
                    .buttonStyle(MBQuietButtonStyle())
                    .accessibilityIdentifier("warehouse-retry")
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("warehouse-renting-notice")
    }

    private func floorArea(_ r: WarehouseCountryRead) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("\(Int(r.floorM2)) m\u{00B2} of floor").mbText(.cardTitle)
            MBProgressBar(fraction: min(1, (r.rentedOutM2 + r.goodsM2) / max(1, r.floorM2)), tint: MB.brass)
            Text("\(Int(r.goodsM2)) m\u{00B2} holds your goods, \(Int(r.rentedOutM2)) m\u{00B2} is rented out, \(Int(r.freeM2)) m\u{00B2} is free.")
                .mbText(.caption, color: MB.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("warehouse-floor")
    }

    private func logo(_ companyID: Int, _ e: GameEngine) -> some View {
        let style: (theme: String, badge: String) = e.companyStyle(companyID: companyID)
        return LogoTile(logoID: e.companyLogoID(companyID: companyID), tradeID: e.state.company(companyID)?.type ?? "", hue: style.theme, mark: style.badge, size: MBRowMetrics.slot)
    }

    private func space(_ s: WarehouseSpaceWire, _ e: GameEngine) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack {
                Text(s.address).mbText(.name, color: MB.ink)
                Spacer(minLength: MB.Space.s)
                Text("\(s.taken) of \(s.slots) places rented" + (s.spaceM2.map { (m: Int) -> String in ", \(m) m\u{00B2} each" } ?? "")).mbText(.caption, color: MB.inkSoft)
            }
            MBProgressBar(fraction: Double(s.taken) / Double(max(1, s.slots)), tint: MB.brass)
            ForEach(Array((s.tenants ?? []).enumerated()), id: \.offset) { (_: Int, name: String) in
                MBRow(title: name, subtitle: "Rents space from you") {
                    Text("+" + DeliveryMoney.serverTotal(Double(s.price), code: "NOK", e) + " a game month").mbText(.rowFigure, color: MB.gain)
                }
            }
            if let arrived = s.arrivedAt {
                RealTimeLabel("Rent last arrived \(RealTimeWords.when(Date(timeIntervalSince1970: arrived))).", identifier: "warehouse-arrived")
            }
            if (s.unpaid ?? 0) > 0 {
                Button("Remove tenants with no rent for 30 real days") { run { try await $0.warehouseSpaceRemoveIdle(s.id) } }
                    .buttonStyle(MBSecondaryButtonStyle(size: .compact))
                    .accessibilityIdentifier("warehouse-remove-unpaid")
            }
            Button("Stop renting out") { close(s) }
                .buttonStyle(MBQuietButtonStyle())
                .accessibilityIdentifier("warehouse-close")
        }
        .mbCard()
    }

    private func offer(_ s: WarehouseSpaceWire, _ e: GameEngine) -> some View {
        MBRow(title: s.ownerName, subtitle: "\(s.address), \(DeliveryMoney.serverTotal(Double(s.price), code: "NOK", e)) a game month") {
            if !s.mine { AuthorSafetyButton(author: ContentAuthor(kind: .warehouse, ref: s.id, name: s.ownerName), compact: true) }
            if s.rented {
                Button("Leave") { run { try await $0.warehouseSpaceLeave(s.id) } }
                    .buttonStyle(MBSecondaryButtonStyle(size: .compact))
            } else if s.taken < s.slots {
                Button("Rent") { run { try await $0.warehouseSpaceTake(s.id) } }
                    .buttonStyle(MBSecondaryButtonStyle(size: .compact))
                    .accessibilityIdentifier("warehouse-take-\(s.id)")
            } else {
                MBStatusPill(text: "Full", state: .closed)
            }
        }
    }

    private func close(_ s: WarehouseSpaceWire) { run { try await $0.warehouseSpaceClose(s.id) } }

    private func load() async {
        harbour = store.engine?.freeHarbourSite()
        guard let service = ServerWorldStore.shared.service, let code = store.engine?.state.homeCountryCode else { return }
        await deals.sync(store: store, service: service)
        await deals.loadBoard(country: code, service: service)
    }

    private func run(_ work: @escaping @Sendable (SupabaseOnlineService) async throws -> Void) {
        guard let service = ServerWorldStore.shared.service else { return }
        Task {
            do { try await work(service) } catch { store.show(GoodsDealsStore.refusal(error), tone: "warn") }
            await load()
        }
    }
}

struct WarehouseRentOutScreen: View {
    @Environment(GameStore.self) var store
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var deals = GoodsDealsStore.shared
    var countryCode: String
    @State private var place: String?
    @State private var price: Double = 2000

    var body: some View {
        MBScroll {
            VStack(alignment: .leading, spacing: MB.Space.l) {
                if let board = deals.board, let e = store.engine {
                    VStack(spacing: MB.Space.s) {
                        ForEach(board.places) { (p: WarehousePlaceWire) in
                            MBChoiceRow(title: p.address, selected: p.placeID == (place ?? board.places.first?.placeID)) { place = p.placeID }
                        }
                    }
                    Text(DeliveryMoney.serverTotal(price, code: "NOK", e) + " a game month for each place").mbText(.cardTitle)
                    MBStepper(value: $price, range: Double(board.priceMin) ... Double(board.priceMax), step: 500, label: "Rent a game month")
                    MBConfirmButton(title: "Offer space", doneTitle: "Offered", identifier: "warehouse-offer") { offer(place ?? board.places.first?.placeID) }
                        .direct()
                } else {
                    DeliveryUnavailable(failure: deals.failure ?? .notOnServer)
                }
            }
            .padding(.bottom, MB.Space.l)
        }
        .mbScreen(title: "Rent out space")
    }

    private func offer(_ chosen: String?) {
        guard let chosen, let service = ServerWorldStore.shared.service else { return }
        let weekly = Int(price)
        let code: String = countryCode
        Task {
            do {
                try await service.warehouseSpaceOffer(place: chosen, price: weekly)
                await deals.loadBoard(country: code, service: service)
                dismiss()
            } catch {
                store.show(GoodsDealsStore.refusal(error), tone: "warn")
            }
        }
    }
}
