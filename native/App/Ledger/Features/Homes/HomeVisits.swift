import SwiftUI
import GameCore
import Simulation

@MainActor
enum HomeSales {
    static func recover(store: GameStore, service: any OnlineService) async {
        let rows: [HomeListingRow] = (try? await service.myHomeListings()) ?? []
        for row in rows where !row.mine && row.status == "sold" {
            _ = await receive(row, store: store, service: service)
        }
    }

    static func receive(_ row: HomeListingRow, store: GameStore, service: any OnlineService) async -> String? {
        let price: Double = row.price
        let made: String?? = store.act { (e: inout GameEngine) -> String? in e.receiveBoughtHome(row.package, saleID: row.id, price: price) }
        guard let key = made ?? nil, let building = HomeKey.buildingID(key) else { return nil }
        try? await service.confirmPlayerHome(row.id, buildingID: building)
        return key
    }
}

struct HomeListControl: View {
    let homeKey: String
    let value: Double
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online
    @State private var listing: HomeListingRow?
    @State private var message: String?
    @State private var pending: PendingAction?

    var body: some View {
        VStack(spacing: MB.Space.xs) {
            if listing != nil {
                Button("Take it off the market") { withdraw() }.buttonStyle(MBQuietButtonStyle())
            } else {
                Button("Offer to players") { confirm() }.buttonStyle(MBQuietButtonStyle())
            }
            HomeNotice(text: message)
        }
        .mbConfirm($pending)
        .task { await load() }
    }

    private func load() async {
        let id: Int = HomeKey.buildingID(homeKey) ?? 0
        listing = (try? await online.service.myHomeListings())?.first { $0.mine && $0.status == "open" && $0.buildingID == id }
    }

    private func confirm() {
        let text: String = store.engine?.homeCurrency.compact(value) ?? ""
        pending = PendingAction(title: "Offer to players", message: "Listed at its value, " + text, button: "List", alwaysAsk: true) {
            guard let package = store.engine?.homePackage(homeKey) else { return }
            Task {
                do {
                    try await online.service.listHome(requestID: UUID().uuidString, package: package, price: package.value)
                    message = nil
                    await load()
                } catch {
                    message = (error as? OnlineError)?.errorDescription
                }
            }
        }
    }

    private func withdraw() {
        guard let id = listing?.id else { return }
        Task {
            try? await online.service.withdrawHome(id)
            await load()
        }
    }
}

struct HomeListingPage: View {
    let listing: HomeListingRow?
    let bought: (String) -> Void
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online
    @State private var problem: String?
    @State private var pending: PendingAction?
    @State private var requestID = UUID().uuidString
    @State private var working = false

    var body: some View {
        let price: String = listing.flatMap { l in store.engine?.homeCurrency.compact(l.price) } ?? ""
        MBScroll {
            if let l = listing {
                HomePhoto(source: HomePictures.home(countryCode: l.countryCode, tier: HomeCatalog.homeClass(l.package.classID).tier))
                HomeFigure(label: "Price", value: price)
                HomeFigure(label: "Seller", value: l.seller ?? "")
                HomeFigure(label: "District", value: l.package.district)
                HomeNotice(text: problem)
                Button("Buy for " + price) { confirm(l, price: price) }
                    .buttonStyle(MBPrimaryButtonStyle())
                    .disabled(working)
            } else {
                MBEmptyState.nothingFound(title: HomeRefusal.gone.message)
            }
        }
        .mbScreen(title: listing?.title ?? "Home")
        .mbConfirm($pending)
    }

    private func confirm(_ l: HomeListingRow, price: String) {
        pending = PendingAction(title: "Buy for " + price, message: l.title, button: "Buy", alwaysAsk: true) {
            guard (store.engine?.state.cash ?? 0) >= l.price else {
                problem = HomeRefusal.notEnoughCash.message
                return
            }
            working = true
            Task {
                do {
                    let row: HomeListingRow = try await online.service.buyPlayerHome(l.id, requestID: requestID)
                    let key: String? = await HomeSales.receive(row, store: store, service: online.service)
                    await online.bookSettlements(store: store)
                    if let key { bought(key) }
                } catch {
                    problem = (error as? OnlineError)?.errorDescription
                }
                working = false
            }
        }
    }
}

struct FriendHomesPage: View {
    let ownerID: String
    let name: String
    @Environment(OnlineSession.self) private var online
    @State private var homes: [FriendHome] = []
    @State private var loaded = false
    @State private var note = ""
    @State private var problem: String?

    var body: some View {
        MBScroll {
            if loaded && homes.isEmpty {
                MBEmptyState.nothingYet(title: "No homes to visit")
            }
            ForEach(homes) { (home: FriendHome) in section(home) }
            HomeNotice(text: problem)
        }
        .mbScreen(title: name + " at home")
        .task { await load() }
    }

    private func load() async {
        do { homes = try await online.service.friendHomes(ownerID: ownerID) } catch { problem = (error as? OnlineError)?.errorDescription }
        loaded = true
    }

    private func attempt(_ work: @escaping @MainActor () async throws -> Void) {
        Task {
            do {
                try await work()
                problem = nil
                await load()
            } catch {
                problem = (error as? OnlineError)?.errorDescription
            }
        }
    }

    private func quiet(_ title: String, _ action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .buttonStyle(MBQuietButtonStyle(textOnly: true))
            .frame(minWidth: MB.Space.touch, minHeight: MB.Space.touch)
    }

    private func section(_ home: FriendHome) -> some View {
        let visit: HomeVisit = home.visit
        return VStack(spacing: MB.Space.s) {
            HomeHeading(text: visit.title + " \u{00B7} " + visit.cityName)
            HomeDrivePicture(countryCode: visit.countryCode, tier: visit.tier, luxuryItemID: "",
                             cars: visit.cars.enumerated().compactMap { (i: Int, c: HomeVisit.Car) -> HomeCar? in
                                 c.onDrive ? HomeCar(id: "\(i)", title: c.title, value: 0, style: CarStyle(rawValue: c.style) ?? .saloon, artItemID: c.artItemID, homeID: home.key, onDrive: true) : nil
                             })
            ForEach(visit.rooms.keys.sorted(), id: \.self) { (key: String) in
                let liked: Bool = home.liked.contains(key)
                let pieces: String = visit.things.filter { $0.room == key }.map(\.title).joined(separator: ", ")
                HStack(spacing: MB.Space.s) {
                    MBRow(title: HomeRoomID(rawValue: key)?.title ?? key, subtitle: pieces.isEmpty ? nil : pieces)
                    Button(liked ? "Liked \(home.likes[key] ?? 1)" : "Like") {
                        attempt { try await online.service.likeHomeRoom(ownerID: ownerID, key: home.key, room: key) }
                    }
                    .buttonStyle(MBQuietButtonStyle(textOnly: true))
                    .disabled(liked)
                    .frame(minWidth: MB.Space.touch, minHeight: MB.Space.touch)
                }
                MBHairline()
            }
            HomeHeading(text: "Guest book")
            ForEach(home.notes) { (n: HomeGuestNote) in
                HStack(spacing: MB.Space.s) {
                    MBRow(title: n.body, subtitle: n.author)
                    if n.mine {
                        quiet("Remove") { attempt { try await online.service.removeHomeNote(n.id) } }
                    } else {
                        quiet("Report") { attempt { try await online.service.reportHomeNote(n.id) } }
                        quiet("Block") { attempt { try await online.service.blockPlayer(n.authorID) } }
                    }
                }
                MBHairline()
            }
            MBField(text: $note, placeholder: "Write in the guest book", limit: 120)
            Button("Sign the book") {
                let body: String = note
                note = ""
                attempt { try await online.service.writeHomeNote(requestID: UUID().uuidString, ownerID: ownerID, key: home.key, body: body) }
            }
            .buttonStyle(MBSecondaryButtonStyle())
            .disabled(note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
    }
}
