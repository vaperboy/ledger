import SwiftUI
import GameCore
import Simulation

struct HomeCardGrid: View {
    let items: [MarketItem]
    let open: (String) -> Void
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: MB.Space.m, alignment: .top), count: type.isAccessibilitySize ? 1 : 2),
                  alignment: .leading, spacing: MB.Space.l) {
            ForEach(items) { (item: MarketItem) in
                Button { open(item.id) } label: { MarketCard(item: item) }
                    .buttonStyle(MBPressStyle())
                    .accessibilityIdentifier("home-listing-" + item.id)
            }
        }
    }
}

extension HomeListingRow {
    var card: MarketItem {
        MarketItem(id: id, source: .player(id), category: .homes, kind: "home", title: title, seller: seller ?? "A player", amount: price, stock: 1, inStock: false,
                   chip: city, mine: mine, online: nil, daysListed: 0, daysLeft: 0, photo: HomePictures.photo(design: package.design), groupIDs: [], listingKind: nil)
    }
}

extension PlaceSaleRow {
    var card: MarketItem {
        MarketItem(id: id, source: .player(id), category: .places, kind: saleKind, title: name, seller: sellerName ?? "A player", amount: unitPrice, stock: 1, inStock: false,
                   chip: kind == "plot" ? "Plot" : "Building", mine: mine ?? false, online: nil, daysListed: 0, daysLeft: 0, photo: nil, groupIDs: [], listingKind: nil)
    }
}

struct PlayerPlaceCards: View {
    let country: String
    let kind: String
    let title: String
    var query = ""
    let open: (HomesRoute) -> Void
    @Environment(OnlineSession.self) private var online
    @State private var rows: [PlaceSaleRow] = []
    @State private var failure: String?

    var body: some View {
        let found: [PlaceSaleRow] = rows.filter { query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) }
        VStack(alignment: .leading, spacing: MB.Space.s) {
            if let failure { MBEmptyState.error(title: failure, retry: { Task { await load() } }) }
            if !found.isEmpty {
                HomeHeading(text: title)
                HomeCardGrid(items: found.map(\.card)) { (id: String) in
                    if let row = found.first(where: { $0.id == id }) { open(.place(row)) }
                }
            }
        }
        .task(id: country) { await load() }
    }

    private func load() async {
        guard online.isSignedIn else { return }
        do {
            rows = try await online.service.placesForSale(country: country, kind: kind)
            failure = nil
        } catch {
            failure = OnlineWords.friendly(error)
        }
    }
}

struct PlaceSalePage: View {
    let row: PlaceSaleRow
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online
    @State private var problem: String?
    @State private var withdrawn = false

    var body: some View {
        MBScroll {
            MarketCard(item: row.card)
            HomeFigure(label: "Price", value: store.engine?.homeCurrency.compact(row.unitPrice) ?? "")
            HomeSaleSection(kind: row.saleKind, listingID: row.id)
            HomeNotice(text: problem)
            if row.mine == true && !withdrawn {
                Button("Take it off the market") { withdraw() }.buttonStyle(MBQuietButtonStyle())
            }
        }
        .mbScreen(title: row.name)
    }

    private func withdraw() {
        Task {
            do {
                try await online.service.withdrawPlace(row.id)
                withdrawn = true
                problem = nil
                if let local = store.engine?.localListingID(forServer: row.id) {
                    store.act { (e: inout GameEngine) in _ = e.withdrawMarketListing(local) }
                }
            } catch {
                problem = (error as? OnlineError)?.errorDescription
            }
        }
    }
}

struct StateLandList: View {
    let country: String
    let open: (HomesRoute) -> Void
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online
    @State private var rows: [StateLandRow] = []
    @State private var failure: String?

    var body: some View {
        VStack(spacing: MB.Space.s) {
            if let failure { MBEmptyState.error(title: failure, retry: { Task { await load() } }) }
            if !rows.isEmpty {
                HomeHeading(text: "State land, sealed bids")
                ForEach(rows) { (l: StateLandRow) in
                    Button { open(.landBid(l)) } label: {
                        MBRow(title: l.address, subtitle: l.myBid == nil ? l.city : "You have bid", chevron: true) {
                            Text(store.engine?.homeCurrency.compact(l.myBid ?? l.minimum) ?? "").mbText(.rowFigure, color: MB.ink)
                        }
                    }
                    .buttonStyle(MBRowButtonStyle())
                    .accessibilityIdentifier("state-land-" + l.placeID)
                }
            }
        }
        .task(id: country) { await load() }
    }

    private func load() async {
        guard online.isSignedIn else { return }
        do {
            rows = try await online.service.stateLand(country: country)
            failure = nil
        } catch {
            failure = OnlineWords.friendly(error)
        }
    }
}

struct StateLandBidPage: View {
    let land: StateLandRow
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online
    @State private var amount: Double = 0
    @State private var sent: Double?
    @State private var problem: String?
    @State private var pending: PendingAction?
    @State private var requestID = UUID().uuidString

    var body: some View {
        MBScroll {
            HomeFigure(label: "City", value: land.city)
            HomeFigure(label: "Land", value: "\(Int(land.landM2)) m2")
            HomeFigure(label: "Lowest bid", value: money(land.minimum))
            if let left = land.secondsLeft, left > 0 { HomeFigure(label: "Time left", value: HomeSaleState.timeLeft(left)) }
            if let mine = sent ?? land.myBid {
                HomeFigure(label: "Your sealed bid", value: money(mine))
            } else if land.maximum > land.minimum {
                MBSlider(value: Binding(get: { chosen }, set: { (v: Double) in amount = v.rounded() }), range: land.minimum...land.maximum,
                         step: max(1, ((land.maximum - land.minimum) / 100).rounded()), marks: [], label: "Your bid")
                Button("Bid " + money(chosen)) { ask(chosen) }
                    .buttonStyle(MBPrimaryButtonStyle())
                    .accessibilityIdentifier("state-land-bid")
            }
            HomeNotice(text: problem)
        }
        .mbConfirm($pending)
        .mbScreen(title: land.address)
    }

    private var chosen: Double { min(land.maximum, max(land.minimum, amount.rounded())) }

    private func money(_ v: Double) -> String { store.engine?.homeCurrency.compact(v) ?? "" }

    private func ask(_ value: Double) {
        pending = PendingAction(title: "Bid " + money(value), message: "You get one hidden bid. The money is held. The highest bid wins, everybody else gets it back.", button: "Bid", alwaysAsk: true) {
            Task {
                do {
                    try await online.service.sealedBid(land.placeID, amount: value, requestID: requestID)
                    sent = value
                    problem = nil
                } catch {
                    problem = (error as? OnlineError)?.errorDescription
                }
                await online.bookSettlements(store: store)
            }
        }
    }
}
