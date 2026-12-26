import SwiftUI
import GameCore
import Countries
import Businesses
import PlayerMarket
import OnlineLogic
import Simulation

enum ClosingArt {
    static func source(kind: String, good: String, seed: String) -> ArtSource? {
        if kind == "equipmentOrVehicle" {
            let parts: [String] = good.split(separator: ".", maxSplits: 2).map(String.init)
            return MarketPhoto.engineEquipment(family: parts.last ?? "", trade: parts.count == 3 ? parts[1] : "", isVehicle: parts.first == "veh", seed: seed)
        }
        if let own: String = GoodPictures.cell(good) { return ArtLibrary.productSource([own]) }
        return ArtLibrary.productSource(MarketPhoto.goodProducts[good] ?? [good])
    }
}

struct ClosingSaleScreen: View {
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online: OnlineSession?
    @State private var shares: [String: Double] = [:]
    @State private var sending: String?
    @State private var problem: String?

    private var machines: [ClosingSaleMachine] { store.engine?.closingSaleMachines() ?? [] }
    private var stock: [ClosingSaleStock] { store.engine?.closingSaleStock() ?? [] }
    private var auctions: [ClosingAuction] { (store.engine?.closingAuctions() ?? []).reversed() }

    var body: some View {
        MBScroll {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                if !auctions.isEmpty {
                    Text("Machines, vehicles and stock are on sale for \(RealTimeWords.days(ClosingAuctionRules.days)). The city buys what is left for a fifth of its value. Debts are paid first.")
                        .mbFace(14, 500, MB.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                }
                ForEach(auctions) { (a: ClosingAuction) in ClosingAuctionCard(auction: a) }
                if !machines.isEmpty || !stock.isEmpty {
                    Text("Left over from an older closing. You can sell it at 50 to 70% of the usual price, for \(RealTimeWords.days(ClosingSaleRules.days)).")
                        .mbFace(14, 500, MB.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                } else if auctions.isEmpty {
                    MBEmptyState.nothingYet(title: "Nothing from a closed business is on sale.")
                }
                ForEach(machines) { (m: ClosingSaleMachine) in machine(m) }
                ForEach(stock) { (s: ClosingSaleStock) in goods(s) }
                if let problem { BuildNote(text: problem) }
            }
            .padding(.horizontal, MB.Space.page)
        }
        .mbScreen(title: "Closing sale")
        .accessibilityIdentifier("closing-sale-page")
        .task {
            store.settleClosingSales()
            await store.postClosingLots(online: online)
        }
    }

    private func money(_ value: Double) -> String { store.engine?.homeCurrency.amount(value) ?? "" }

    private func entry(id: String, kind: String, good: String, title: String, detail: String, reference: Double, count: Int, list: @escaping (Double) -> Void) -> some View {
        let share: Double = shares[id] ?? 0.65
        let price: Double = ClosingSaleRules.price(reference: reference, share: share)
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(spacing: MB.Space.s) {
                MarketThumb(source: ClosingArt.source(kind: kind, good: good, seed: id), icon: .storefront)
                VStack(alignment: .leading, spacing: 0) {
                    Text(title).mbFace(15, 800, MB.ink).lineLimit(2)
                    Text(detail).mbFace(12, 500, MB.inkSoft).lineLimit(2)
                }
                Spacer(minLength: MB.Space.s)
                Text(money(price)).mbFace(15, 800, MB.ink, .figure)
            }
            MBSlider(value: Binding(get: { share }, set: { (v: Double) in shares[id] = v }), range: ClosingSaleRules.lowShare...ClosingSaleRules.highShare,
                     step: 0.01, marks: [], label: "Price for \(title)")
            Button(count > 1 ? "List all \(count) at \(money(price)) each" : "List at \(money(price))") { list(price) }
                .buttonStyle(MBPrimaryButtonStyle(size: .compact))
                .disabled(sending != nil)
                .accessibilityIdentifier("closing-list-\(id)")
            MBHairline()
        }
    }

    private func machine(_ m: ClosingSaleMachine) -> some View {
        entry(id: m.id, kind: "equipmentOrVehicle", good: m.model, title: m.name, detail: "\(m.companyName), \(m.ageYears) years old", reference: m.reference, count: 1) { (price: Double) in
            list(id: m.id, companyID: m.companyID, company: m.companyName) { (e: GameEngine) in
                var trial = e
                return trial.listMachineForSale(asset: m.ref, unitPrice: price)
            } send: { (service: any CityNeighbourService, country: String) in
                try await service.cityBargainSell(companyKey: "own.\(m.companyID)", kind: "equipmentOrVehicle", country: country, good: m.model, asset: m.ref, quantity: 1, price: price, ageYears: m.ageYears)
            } apply: { (e: inout GameEngine, serverID: String) in
                if let local = e.listMachineForSale(asset: m.ref, unitPrice: price).listingID { e.attachServerPlace(localID: local, serverID: serverID) }
            }
        }
    }

    private func goods(_ s: ClosingSaleStock) -> some View {
        entry(id: s.id, kind: "goods", good: s.good.rawValue, title: s.name, detail: "\(s.companyName), \(s.quantity) in stock", reference: s.reference, count: s.quantity) { (price: Double) in
            list(id: s.id, companyID: s.companyID, company: s.companyName) { (e: GameEngine) in
                var trial = e
                return trial.listGoodsForSale(good: s.good, quantity: s.quantity, unitPrice: price, countryCode: s.countryCode)
            } send: { (service: any CityNeighbourService, country: String) in
                try await service.cityBargainSell(companyKey: "own.\(s.companyID)", kind: "goods", country: s.countryCode, good: s.good.rawValue, asset: nil, quantity: s.quantity, price: price, ageYears: 0)
            } apply: { (e: inout GameEngine, serverID: String) in
                if let local = e.listGoodsForSale(good: s.good, quantity: s.quantity, unitPrice: price, countryCode: s.countryCode).listingID { e.attachServerListing(localID: local, serverID: serverID) }
            }
        }
    }

    private func list(id: String, companyID: Int, company: String, trial: (GameEngine) -> MarketActionResult,
                      send: @escaping (any CityNeighbourService, String) async throws -> String,
                      apply: @escaping (inout GameEngine, String) -> Void) {
        guard let online, online.isSignedIn, let engine = store.engine else {
            problem = "No connection. Connect and try again."
            return
        }
        if case .refused(let why) = trial(engine) {
            problem = why
            return
        }
        sending = id
        Task {
            await online.shareProgress(from: engine)
            await online.syncValue(from: engine)
            do {
                let serverID: String = try await send(online.service, engine.state.homeCountryCode)
                store.act { (e: inout GameEngine) in apply(&e, serverID) }
                try? await online.service.cityBargainName(listingID: serverID, company: company)
                problem = nil
                MBHaptics.play(.outcomeGood)
                store.show("Listed in Bargains for \(RealTimeWords.days(ClosingSaleRules.days))")
            } catch {
                problem = CityNeighbourWords.refusal(error)
                MBHaptics.play(.refuse)
            }
            sending = nil
        }
    }
}

enum BargainWords {
    static func closed(_ count: Int) -> String {
        count == 1 ? "1 business has closed" : "\(count) businesses have closed"
    }

    static func cheaper(_ percents: [Int]) -> String {
        guard let low = percents.min(), let high = percents.max() else { return "What they left behind costs less." }
        let span: String = low == high ? Figures.percentPoints(Double(low), decimals: 0) : "\(low) to " + Figures.percentPoints(Double(high), decimals: 0)
        return "What they left behind costs " + span + " less."
    }
}

struct BargainCard: View {
    let item: CityBargainRead.Item
    let name: String
    let line: String
    let price: String
    let usual: String?

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Color.clear
                .aspectRatio(167.0 / 92.0, contentMode: .fit)
                .overlay { GeometryReader { (geo: GeometryProxy) in BrandPhoto(source: ClosingArt.source(kind: item.kind, good: item.good ?? "", seed: item.id), size: geo.size, icon: .storefront, iconSize: 40) } }
                .clipShape(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous))
                .overlay(alignment: .topLeading) {
                    if let percent = item.percentBelow {
                        Text("\u{2212}" + Figures.percentPoints(Double(percent), decimals: 0))
                            .marketType(12, 700, MB.glint)
                            .padding(.horizontal, MB.Space.s)
                            .padding(.vertical, MB.Space.xxs)
                            .background(Capsule().fill(MB.loss))
                            .padding(MB.Space.s)
                    }
                }
                .padding(.bottom, MB.Space.snug)
            Text(name).marketType(15, 600).lineLimit(2).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            if !line.isEmpty { Text(line).marketType(13, 400, MB.inkSoft).lineLimit(1) }
            MarketPriceTag(price: price, usual: usual)
            if item.mine { Text("Your listing").marketType(12, 700, MB.brass) }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

extension GameEngine {
    func bargainName(_ item: CityBargainRead.Item) -> String {
        guard let good = item.good else { return "Item" }
        return item.kind == "equipmentOrVehicle" ? marketModelName(good) : marketGoodName(good)
    }
}

struct MarketBargainShelf: View {
    var openAll: () -> Void
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online: OnlineSession?
    @Environment(\.dynamicTypeSize) private var type
    @State private var read: CityBargainRead?

    private var items: [CityBargainRead.Item] { read?.items ?? [] }
    private var places: Int { read?.places.count ?? 0 }

    private var mineToClear: Bool {
        guard let e = store.engine else { return false }
        return !e.openClosingAuctions().isEmpty || !e.closingSaleMachines().isEmpty || !e.closingSaleStock().isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            if !items.isEmpty || places > 0 || mineToClear {
                let total: Int = items.count + places
                MarketSectionTitle(title: "Bargains this week", actionTitle: total > 0 ? "See all \(total)" : "See all", actionID: "mk-bargains-all", action: openAll)
            }
            if !items.isEmpty {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: MB.Space.m, alignment: .top), count: type.isAccessibilitySize ? 1 : 2), alignment: .leading, spacing: MB.Space.m) {
                    ForEach(Array(items.prefix(2))) { (item: CityBargainRead.Item) in
                        Button(action: openAll) { card(item) }
                            .buttonStyle(MBPressStyle())
                            .accessibilityIdentifier("mk-bargain-" + item.id)
                    }
                }
            }
        }
        .task {
            guard let online, online.isSignedIn, let country = store.engine?.state.homeCountryCode else { return }
            read = try? await online.service.cityBargains(country: country)
        }
    }

    private func card(_ item: CityBargainRead.Item) -> some View {
        BargainCard(item: item, name: store.engine?.bargainName(item) ?? "", line: item.closedCompany ?? item.sellerName ?? "",
                    price: store.unitPrice(item.unitPrice), usual: item.usual.map { (u: Double) -> String in store.unitPrice(u) })
    }
}

struct MarketBargainsPage: View {
    var openAuctions: () -> Void
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online: OnlineSession?
    @State private var read: CityBargainRead?
    @State private var loaded = false
    @State private var failure: String?
    @State private var problem: String?
    @State private var pending: PendingAction?
    @State private var picked: CityBargainRead.Item?
    @State private var units = 1.0
    @Environment(\.dynamicTypeSize) private var type

    private struct Seller: Identifiable {
        var id: String
        var title: String
        var ends: Double
        var items: [CityBargainRead.Item]
    }

    private var sellers: [Seller] {
        let items: [CityBargainRead.Item] = read?.items ?? []
        let groups = Dictionary(grouping: items) { (i: CityBargainRead.Item) -> String in i.closedCompany ?? i.sellerName ?? "A business" }
        return groups.map { name, list in Seller(id: name, title: name, ends: list.map(\.expiresAt).min() ?? 0, items: list) }
            .sorted { ($0.ends, $0.id) < ($1.ends, $1.id) }
    }

    private var country: String { store.engine?.state.homeCountryCode ?? "" }

    private var mineToClear: Bool {
        guard let e = store.engine else { return false }
        return !e.openClosingAuctions().isEmpty || !e.closingSaleMachines().isEmpty || !e.closingSaleStock().isEmpty
    }

    var body: some View {
        MBScroll {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                if mineToClear {
                    Button {
                        store.push(.cityLife(.closingSale), here: true)
                    } label: {
                        MBRow(title: "Your closing sale", subtitle: "What your closed business left", chevron: true) { EmptyView() }
                            .subtitleClock(.real)
                    }
                    .buttonStyle(MBRowButtonStyle())
                    .accessibilityIdentifier("bargains-mine")
                }
                if !sellers.isEmpty {
                    MarketPageTitle(title: BargainWords.closed(sellers.count), line: BargainWords.cheaper(sellers.flatMap { (s: Seller) -> [Int] in s.items.compactMap(\.percentBelow) }))
                }
                if let failure {
                    MBEmptyState.error(title: failure, retry: { Task { await load() } })
                } else if sellers.isEmpty {
                    if loaded {
                        MBEmptyState.nothingYet(title: read == nil ? "Bargains are not available yet." : "No business is clearing out right now.")
                    } else {
                        MBSkeletonCard(kind: .wide)
                    }
                }
                ForEach(sellers) { (seller: Seller) in section(seller) }
                ForEach(read?.places ?? []) { (place: CityBargainRead.Place) in
                    Button(action: openAuctions) {
                        MBRow(title: place.title ?? "A closed business's property", subtitle: "Goes to auction", chevron: true) {
                            Text(money(place.price)).mbText(.rowFigure, color: MB.ink)
                        }
                    }
                    .buttonStyle(MBRowButtonStyle())
                    .accessibilityIdentifier("bargain-place-\(place.id)")
                }
                if let problem { BuildNote(text: problem) }
            }
            .padding(.horizontal, MB.Space.page)
        }
        .mbConfirm($pending)
        .task { await load() }
        .accessibilityIdentifier("bargains-page")
    }

    private func load() async {
        if let online, online.isSignedIn {
            do {
                read = try await online.service.cityBargains(country: country)
                failure = nil
            } catch {
                failure = OnlineWords.friendly(error)
            }
        }
        loaded = true
    }

    private func money(_ value: Double) -> String { store.engine?.homeCurrency.amount(value) ?? "" }

    private func name(_ item: CityBargainRead.Item) -> String { store.engine?.bargainName(item) ?? "Item" }

    private func detail(_ item: CityBargainRead.Item) -> String {
        if item.kind == "equipmentOrVehicle" { return item.ageYears.map { TradeWords.age(Int($0)) } ?? "" }
        return "\(item.quantity) left"
    }

    private func left(_ epoch: Double) -> String { RealTimeWords.wait(max(0, epoch - Date().timeIntervalSince1970)) }

    private func section(_ seller: Seller) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(seller.title).marketSerif(19)
                RealTimeLabel("Everything must go in \(left(seller.ends))")
            }
            .accessibilityElement(children: .combine)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: MB.Space.m, alignment: .top), count: type.isAccessibilitySize ? 1 : 2), alignment: .leading, spacing: MB.Space.l) {
                ForEach(seller.items) { (item: CityBargainRead.Item) in tile(item) }
            }
            if let picked, seller.items.contains(where: { $0.id == picked.id }) { part(picked) }
        }
    }

    private func tile(_ item: CityBargainRead.Item) -> some View {
        Button {
            ask(item)
        } label: {
            BargainCard(item: item, name: name(item), line: detail(item), price: money(item.unitPrice), usual: item.usual.map { (u: Double) -> String in money(u) })
        }
        .buttonStyle(MBPressStyle())
        .disabled(item.mine)
        .accessibilityIdentifier("bargain-\(item.id)")
    }

    private func part(_ item: CityBargainRead.Item) -> some View {
        let count: Int = min(item.quantity, max(1, Int(units)))
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            Text(name(item)).mbFace(14, 800, MB.ink)
            HStack {
                Text("\(count) of \(item.quantity)").mbFace(13, 600, MB.inkSoft)
                Spacer(minLength: MB.Space.s)
                MBStepper(value: $units, range: 1...Double(item.quantity), label: "How many to buy")
                    .accessibilityIdentifier("bargain-quantity")
            }
            Button("Buy \(count) for \(money(item.unitPrice * Double(count)))") { confirm(item, count: count) }
                .buttonStyle(MBPrimaryButtonStyle())
                .accessibilityIdentifier("bargain-buy-part")
        }
        .padding(MB.Space.l)
        .mbCard(lift: .flat)
    }

    private func ask(_ item: CityBargainRead.Item) {
        guard item.quantity == 1 else {
            picked = item
            units = Double(item.quantity)
            return
        }
        confirm(item, count: 1)
    }

    private func confirm(_ item: CityBargainRead.Item, count: Int) {
        pending = PendingAction(title: "Buy for " + money(item.unitPrice * Double(count)), message: "\(name(item)). You pay the server now.", button: "Buy", alwaysAsk: true) {
            buy(item, count: count)
        }
    }

    private func buy(_ item: CityBargainRead.Item, count: Int) {
        guard let online else { return }
        let requestID: String = RequestKey.make()
        Task {
            do {
                _ = try await online.service.cityBargainBuy(listingID: item.id, quantity: count, requestID: requestID)
                picked = nil
                await online.bookSettlements(store: store)
                problem = nil
                MBHaptics.play(.outcomeGood)
                store.show("Bought")
                await load()
            } catch {
                problem = CityNeighbourWords.refusal(error)
                MBHaptics.play(.refuse)
            }
        }
    }
}
