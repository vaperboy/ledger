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

    static func rentIn(_ spaces: [WarehouseSpaceWire]) -> Double {
        spaces.filter(\.mine).reduce(0) { $0 + Double($1.price * $1.taken) }
    }

    static func costLine(_ site: HarbourSiteRead, _ cur: Currency) -> String {
        let land: String = "Land at \(site.address) costs \(DeliveryMoney.total(Double(site.price), cur))."
        guard site.buildPrice > 0 else { return land + " Then build a warehouse on it." }
        return land + " Building costs about \(DeliveryMoney.total(site.buildPrice, cur)), then \(DeliveryMoney.total(site.monthlyUpkeep, cur)) a month to keep up."
    }

    static func goodsLine(_ goods: [String]) -> String {
        if goods.count > 3 { return goodsLine([goods[0], goods[1], "\(goods.count - 2) more"]) }
        let text: String = goods.count > 1 ? goods.dropLast().joined(separator: ", ") + " and " + goods[goods.count - 1] : goods.first ?? "Goods from abroad"
        return text.prefix(1).uppercased() + text.dropFirst()
    }

    var body: some View {
        if let e = store.engine {
            let code: String = e.state.homeCountryCode
            let reads: [WarehouseCountryRead] = e.warehouseReads()
            let read: WarehouseCountryRead? = reads.first { (r: WarehouseCountryRead) -> Bool in r.active } ?? reads.first { (r: WarehouseCountryRead) -> Bool in r.countryCode == code }
            let building: Building? = e.state.buildingsOwned().first { (b: Building) -> Bool in read?.ownBuildingIDs.contains(b.id) == true }
            let board: WarehouseBoardWire? = deals.board
            let active: Bool = read?.active == true
            MBScroll {
                VStack(alignment: .leading, spacing: MB.Space.l) {
                    if let art = building.flatMap({ (b: Building) -> ArtShape? in store.buildingPicture(b.assetRef, kind: b.kind, floors: b.floors) }) ?? Self.standardArt(country: code) {
                        BuildingPicture(art: art, height: 190)
                    }
                    if let read {
                        headline(read, board, e)
                        if active, read.floorM2 > 0 { floorArea(read, address: building.flatMap { (b: Building) -> String? in e.cityPlace(of: b.assetRef)?.address }) }
                    }
                    main(read, board, e)
                    if let read { savers(read, e) }
                    if !active { rentRow(board) }
                    if let problem = deals.problem { rentingNotice(problem) }
                    NavigationLink { WarehouseMoreScreen(countryCode: code) } label: { MBMoreLine(detail: active ? "Tenants, how it saves, feedback" : "How it saves, feedback") }
                        .buttonStyle(MBPressStyle())
                        .accessibilityIdentifier("warehouse-more")
                }
                .padding(.bottom, MB.Space.l)
            }
            .accessibilityIdentifier("warehouse")
            .mbScreen(title: "Harbour warehouse", subtitle: "For all your companies")
            .environment(\.mbFeedbackBelow, true)
            .task { await load() }
        }
    }

    @ViewBuilder private func headline(_ r: WarehouseCountryRead, _ board: WarehouseBoardWire?, _ e: GameEngine) -> some View {
        let cur: Currency = DeliveryMoney.home(e)
        let saved: Double = r.weeklySaving * 52 / 12
        let upkeep: Double = r.weeklyUpkeep * 52 / 12
        let rent: Double = Self.rentIn(board?.spaces ?? []) * OnlineSettlements.rate("NOK", e.state, e.data)
        let total: Double = r.active ? saved + rent - upkeep : saved
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            (Text(r.active ? (total < 0 ? "Costs you " : "Earns you ") : "Would save you ")
                + Text(SupplierWords.money(abs(total), cur)).foregroundColor(total < 0 ? MB.loss : MB.gain)
                + Text(" a month."))
                .mbText(.pageTitle)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("warehouse-saving")
            if !r.active {
                Text("Things that come by ship get cheaper.").mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
        }
        if r.active {
            MBFacts(facts: [
                MBFact(value: SupplierWords.money(saved, cur), label: "saved on goods", tone: MB.gain),
                MBFact(value: SupplierWords.money(rent, cur), label: "rent coming in", tone: MB.gain),
                MBFact(value: "\u{2212}" + SupplierWords.money(upkeep, cur), label: "upkeep", tone: MB.loss),
            ])
        }
    }

    @ViewBuilder private func main(_ r: WarehouseCountryRead?, _ board: WarehouseBoardWire?, _ e: GameEngine) -> some View {
        if let r, r.active {
            if r.freeM2 >= 1, deals.problem != .missing, board?.places.isEmpty == false {
                NavigationLink { WarehouseRentOutScreen(countryCode: r.countryCode) } label: { Text("Rent out the free \(Int(r.freeM2)) m\u{00B2}").frame(maxWidth: .infinity) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .accessibilityIdentifier("warehouse-rent-out")
            }
        } else if let harbour {
            Button { store.showOnMap(offerID: "city:" + harbour.placeID) } label: { Text("See warehouses on the map").frame(maxWidth: .infinity) }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .accessibilityIdentifier("warehouse-find")
            Text(Self.costLine(harbour, DeliveryMoney.home(e)))
                .mbText(.caption, color: MB.inkSoft)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder private func savers(_ r: WarehouseCountryRead, _ e: GameEngine) -> some View {
        if r.savers.isEmpty {
            MBEmptyState.nothingYet(title: "None of your companies buys imports yet.")
        } else {
            MBRowStack {
                ForEach(r.savers) { (s: WarehouseSaverRead) in
                    MBRow(title: s.name, subtitle: Self.goodsLine(s.goods), leading: { logo(s.companyID, e) }, trailing: {
                        VStack(alignment: .trailing, spacing: MB.Space.xxs) {
                            Text(DeliveryMoney.monthly(s.weeklySaving, DeliveryMoney.home(e))).mbText(.rowFigure, color: MB.gain)
                            Text("a month").mbText(.caption, color: MB.inkSoft)
                        }
                    })
                }
            }
        }
    }

    private func rentRow(_ board: WarehouseBoardWire?) -> some View {
        let offered: Int = (board?.spaces ?? []).filter { !$0.mine }.count
        let line: String = deals.problem == .signIn ? "Sign in to see who offers one" : offered == 0 ? "Nobody offers one yet" : offered == 1 ? "1 player offers one" : "\(offered) offers"
        return NavigationLink { WarehouseOffersScreen() } label: { MBRow(title: "Rent a corner from a player", subtitle: line, chevron: true) }
            .buttonStyle(MBPressStyle())
            .accessibilityIdentifier("warehouse-rent-from")
    }

    private func rentingNotice(_ problem: ServerFeatureProblem) -> some View {
        VStack(spacing: MB.Space.xs) {
            Text(problem == .signIn ? "Sign in to rent space out or from others." : problem == .missing ? "Not available yet. " + problem.line : "Renting space did not load.")
                .mbText(.caption, color: MB.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
            if problem == .failed {
                Button("Try again") { Task { await load() } }
                    .buttonStyle(MBQuietButtonStyle())
                    .accessibilityIdentifier("warehouse-retry")
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("warehouse-renting-notice")
    }

    private func floorArea(_ r: WarehouseCountryRead, address: String?) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack {
                Text("\(Int(r.floorM2)) m\u{00B2}").mbText(.cardTitle)
                Spacer(minLength: MB.Space.s)
                if let address { Text(address).mbText(.caption, color: MB.inkSoft) }
            }
            MBProgressBar(fraction: min(1, (r.rentedOutM2 + r.goodsM2) / max(1, r.floorM2)), tint: MB.brass)
            Text("Your goods \(Int(r.goodsM2)), rented out \(Int(r.rentedOutM2)), free \(Int(r.freeM2))")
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

    private func load() async {
        harbour = store.engine?.freeHarbourSite()
        guard let service = ServerWorldStore.shared.service, let code = store.engine?.state.homeCountryCode else { return }
        await deals.sync(store: store, service: service)
        await deals.loadBoard(country: code, service: service)
    }
}

struct WarehouseOffersScreen: View {
    @Environment(GameStore.self) var store
    @ObservedObject private var deals = GoodsDealsStore.shared

    var body: some View {
        let others: [WarehouseSpaceWire] = (deals.board?.spaces ?? []).filter { !$0.mine }
        MBScroll {
            VStack(alignment: .leading, spacing: MB.Space.l) {
                if let e = store.engine, !others.isEmpty {
                    MBRowStack {
                        ForEach(others) { (s: WarehouseSpaceWire) in offer(s, e) }
                    }
                } else if let problem = deals.problem {
                    DeliveryUnavailable(problem: problem) { Task { await load() } }
                } else {
                    MBEmptyState.nothingYet(title: "Nobody offers space yet.")
                }
                MBFeedbackRow(place: "Rent a corner")
            }
            .padding(.bottom, MB.Space.l)
        }
        .accessibilityIdentifier("warehouse-offers")
        .mbScreen(title: "Rent a corner", subtitle: "From a player")
        .environment(\.mbFeedbackBelow, true)
        .task { await load() }
    }

    private func offer(_ s: WarehouseSpaceWire, _ e: GameEngine) -> some View {
        MBRow(title: s.ownerName, subtitle: "\(s.address), \(DeliveryMoney.serverTotal(Double(s.price), code: "NOK", e)) a game month") {
            AuthorSafetyButton(author: ContentAuthor(kind: .warehouse, ref: s.id, name: s.ownerName), compact: true)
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

    private func load() async {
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

struct WarehouseMoreScreen: View {
    @Environment(GameStore.self) var store
    @ObservedObject private var deals = GoodsDealsStore.shared
    var countryCode: String

    var body: some View {
        let mine: [WarehouseSpaceWire] = (deals.board?.spaces ?? []).filter(\.mine)
        MBScroll {
            VStack(alignment: .leading, spacing: MB.Space.l) {
                if let e = store.engine {
                    VStack(alignment: .leading, spacing: MB.Space.xs) {
                        Text("How it saves").mbText(.cardTitle).accessibilityAddTraits(.isHeader)
                        Text("Goods that come by ship cost \(Figures.percent(e.warehouseSavingShare, decimals: 0)) less when you have a warehouse at the harbour. The warehouse has upkeep.")
                            .mbText(.body, color: MB.inkSoft)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    ForEach(mine) { (s: WarehouseSpaceWire) in space(s, e) }
                    if deals.problem != .missing, deals.board?.places.isEmpty == false {
                        NavigationLink { WarehouseRentOutScreen(countryCode: countryCode) } label: { MBRow(title: mine.isEmpty ? "Rent out space" : "Change the rent", chevron: true) }
                            .buttonStyle(MBPressStyle())
                            .accessibilityIdentifier("warehouse-rent-change")
                    }
                }
                MBFeedbackRow(place: "Harbour warehouse")
            }
            .padding(.bottom, MB.Space.l)
        }
        .accessibilityIdentifier("warehouse-more-page")
        .mbScreen(title: "More", subtitle: "Harbour warehouse")
        .environment(\.mbFeedbackBelow, true)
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

    private func close(_ s: WarehouseSpaceWire) { run { try await $0.warehouseSpaceClose(s.id) } }

    private func run(_ work: @escaping @Sendable (SupabaseOnlineService) async throws -> Void) {
        guard let service = ServerWorldStore.shared.service else { return }
        Task {
            do { try await work(service) } catch { store.show(GoodsDealsStore.refusal(error), tone: "warn") }
            await deals.loadBoard(country: countryCode, service: service)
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
                    let rate: Double = OnlineSettlements.rate("NOK", e.state, e.data)
                    Text(DeliveryMoney.serverTotal(price, code: "NOK", e) + " a game month for each place").mbText(.cardTitle)
                    MBStepper(value: Binding(get: { RentStepper.shown(price, rate: rate) }, set: { price = RentStepper.server($0, rate: rate) }),
                              range: RentStepper.shown(Double(board.priceMin), rate: rate) ... RentStepper.shown(Double(board.priceMax), rate: rate),
                              step: RentStepper.step(rate: rate), label: "Rent a game month")
                    MBConfirmButton(title: "Offer space", doneTitle: "Offered", identifier: "warehouse-offer") { offer(place ?? board.places.first?.placeID) }
                        .direct()
                } else {
                    DeliveryUnavailable(problem: deals.problem ?? .missing)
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

enum RentStepper {
    static func shown(_ server: Double, rate: Double) -> Double { (server * rate).rounded() }

    static func server(_ shown: Double, rate: Double) -> Double { rate > 0 ? (shown / rate).rounded() : shown }

    static func step(rate: Double) -> Double {
        let raw: Double = 500 * rate
        guard raw > 0 else { return 500 }
        let size: Double = pow(10, floor(log10(raw)))
        return max(1, (raw / size).rounded() * size)
    }
}
