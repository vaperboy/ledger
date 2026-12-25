import SwiftUI
import GameCore
import Simulation

@MainActor
enum HomeSales {
    static func forSale(country: String, service: any HomesOnlineService) async -> [HomeListingRow] {
        (try? await read(country: country, service: service)) ?? []
    }

    static func read(country: String, service: any HomesOnlineService) async throws -> [HomeListingRow] {
        let open: [HomeListingRow] = try await service.browseHomes(country: country)
        let mine: [HomeListingRow] = try await service.myHomeListings()
        let bidding = mine.filter { row in !row.mine && row.status != "sold" && !open.contains { $0.id == row.id } }
        return bidding + open
    }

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

@MainActor
enum HomeRentals {
    static func sync(store: GameStore, service: any HomesOnlineService) async {
        if let leases = try? await service.homeLeases() { store.act { (e: inout GameEngine) in e.applyHomeLeases(leases) } }
        guard let mine = try? await service.myHomeRentals() else { return }
        let offers: [HomeRentOffer] = store.engine?.homeRentOffers() ?? []
        func same(_ row: HomeRentRow, _ offer: HomeRentOffer) -> Bool { row.buildingID == offer.buildingID && abs(row.unitPrice - offer.monthlyRent) < 0.01 }
        for row in mine where !offers.contains(where: { same(row, $0) }) { try? await service.withdrawHomeRental(row.id) }
        for offer in offers where !mine.contains(where: { same($0, offer) }) { try? await service.publishHomeRental(requestID: UUID().uuidString, offer: offer) }
    }
}

struct HomeListSummary: ScreenSummary {
    var classID: HomeClassID
    var average: AveragePriceRead?

    static func make(_ e: GameEngine, key: String) -> HomeListSummary {
        guard let h = e.home(key) else { return HomeListSummary(classID: .house, average: nil) }
        let average: AveragePriceRead? = e.homeDesignAverage(h.classID, countryCode: h.countryCode).map { AveragePriceRead(price: $0, estimated: false) }
        return HomeListSummary(classID: h.classID, average: average)
    }
}

@MainActor
enum HomeShowing {
    nonisolated static var today: Int { Int(Date().timeIntervalSince1970 / 86_400) }

    static func set(_ on: Bool, key: String, store: GameStore, service: any HomesOnlineService, today: Int = HomeShowing.today) async throws {
        guard on else {
            try await service.shareHome(key: key, visit: nil)
            store.act { (e: inout GameEngine) in e.noteHomeHidden(key) }
            return
        }
        guard let share = store.engine?.homeShare(key) else { return }
        try await service.shareHome(key: share.key, visit: share.visit)
        store.act { (e: inout GameEngine) in e.noteHomeShown(share.key, signature: share.signature, today: today) }
    }

    static func refresh(store: GameStore, service: any HomesOnlineService, leaving: Bool, today: Int = HomeShowing.today) async {
        for share in store.engine?.homeSharesDue(today: today, leaving: leaving) ?? [] {
            guard (try? await service.shareHome(key: share.key, visit: share.visit)) != nil else { continue }
            store.act { (e: inout GameEngine) in e.noteHomeShown(share.key, signature: share.signature, today: today) }
        }
    }
}

struct HomeShowControl: View {
    let homeKey: String
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online
    @State private var message: String?
    @State private var working = false

    var body: some View {
        let shown: Bool = store.engine?.isHomeShown(homeKey) ?? false
        VStack(spacing: MB.Space.xs) {
            MBRow(title: "Friends can visit", subtitle: shown ? "Shown" : "Hidden", trailing: {
                MBSwitch(isOn: Binding(get: { shown }, set: { (on: Bool) in set(on) }), label: "Friends can visit")
                    .disabled(working)
                    .accessibilityIdentifier("home-shown")
            })
            MBHairline()
            HomeNotice(text: message)
        }
    }

    private func set(_ on: Bool) {
        working = true
        Task {
            do {
                try await HomeShowing.set(on, key: homeKey, store: store, service: online.service)
                message = nil
            } catch {
                message = (error as? OnlineError)?.errorDescription
            }
            working = false
        }
    }
}

struct HomeListControl: View {
    let homeKey: String
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online
    @State private var listing: HomeListingRow?
    @State private var terms: HomeTerms?
    @State private var price: Double = 0
    @State private var message: String?
    @State private var pending: PendingAction?
    @State private var failure: String?

    var body: some View {
        let key: String = homeKey
        let s = store.summary("homes.list.\(key)") { HomeListSummary.make($0, key: key) }
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HomeHeading(text: "Sell to a player")
            if let l = listing {
                NavigationLink {
                    SaleListingPage(subject: SaleSubject(kind: "home", listingID: l.id, title: l.title, picture: .photo(HomePictures.photo(design: l.package.design)),
                                                         seller: l.seller ?? "A player", mine: true, asking: l.price, package: l.package),
                                    changed: { await load() }, withdraw: { try await online.service.withdrawHome(l.id) })
                } label: {
                    PlotMoreRow(icon: .tag, title: "Your sale", detail: "Offers, bids and how it is sold, asking \(money(l.price))")
                }
                .buttonStyle(MBPressStyle())
                .accessibilityIdentifier("home-sale-open")
            } else if let terms, let range = HomePriceRange(low: terms.low, high: terms.high) {
                HomeFigure(label: "Asking", value: money(range.clamp(price)))
                AveragePriceLine(read: s?.average, money: { (v: Double) -> String in money(v) })
                Text("You can ask \(money(range.low)) to \(money(range.high)).").mbText(.caption, color: MB.inkSoft)
                MBSlider(value: Binding(get: { range.clamp(price) }, set: { (v: Double) in price = range.clamp(v) }), range: range.low...max(range.high, range.low + 1),
                         step: range.step, marks: [], label: "Asking price")
                    .accessibilityIdentifier("home-price")
                Button("Offer to players") { confirm(range.clamp(price)) }.buttonStyle(MBSecondaryButtonStyle())
            }
            HomeNotice(text: message)
            if let failure { MBEmptyState.error(title: failure, retry: { Task { await load() } }) }
        }
        .mbConfirm($pending)
        .task { await load() }
    }

    private func money(_ v: Double) -> String { store.engine?.homeCurrency.compact(v) ?? "" }

    private func load() async {
        let id: Int = HomeKey.buildingID(homeKey) ?? 0
        do {
            listing = try await online.service.myHomeListings().first { $0.mine && ($0.status == "open" || $0.status == "agreed") && $0.buildingID == id }
            failure = nil
            guard listing == nil, let home = store.engine?.home(homeKey) else { return }
            terms = try await online.service.homeTerms(buildingID: id, design: home.designID, country: home.countryCode)
            if price == 0 { price = terms?.value ?? 0 }
        } catch {
            failure = OnlineWords.friendly(error)
        }
    }

    private func confirm(_ asked: Double) {
        pending = PendingAction(title: "Offer to players", message: "Asking " + money(asked), button: "List", alwaysAsk: true) {
            guard let package = store.engine?.homePackage(homeKey) else { return }
            Task {
                do {
                    try await online.service.listHome(requestID: UUID().uuidString, package: package, price: asked)
                    message = nil
                    await load()
                    store.openApp(.marketplace, tab: .buy, request: .marketMode(.mine))
                } catch {
                    message = (error as? OnlineError)?.errorDescription
                }
            }
        }
    }

}

struct HomeListingPage: View {
    let listingID: String
    let country: String
    let bought: (String) -> Void
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online
    @State private var listing: HomeListingRow?
    @State private var loaded = false
    @State private var failure: String?

    var body: some View {
        Group {
            if let l = listing {
                SaleListingPage(subject: subject(l), bought: bought, changed: { await load() }, withdraw: { try await online.service.withdrawHome(l.id) })
            } else {
                MBScroll {
                    if let failure {
                        MBEmptyState.error(title: failure, retry: { Task { await load() } })
                    } else if loaded {
                        MBEmptyState.nothingFound(title: HomeRefusal.gone.message)
                    }
                }
                .mbScreen(title: "Home")
            }
        }
        .task { await load() }
    }

    private func subject(_ l: HomeListingRow) -> SaleSubject {
        SaleSubject(kind: "home", listingID: l.id, title: l.title, picture: .photo(HomePictures.photo(design: l.package.design)),
                    facts: [(l.package.district, "in \(l.city)")], seller: l.seller ?? "A player", mine: l.mine, asking: l.price, package: l.package)
    }

    private func load() async {
        do {
            let mine: [HomeListingRow] = try await online.service.myHomeListings()
            if let found = mine.first(where: { $0.id == listingID }) {
                listing = found
            } else {
                listing = try await HomeSales.read(country: country, service: online.service).first { $0.id == listingID }
            }
            failure = nil
        } catch {
            failure = OnlineWords.friendly(error)
        }
        loaded = true
    }
}

struct HomeRentalPage: View {
    let rental: HomeRentRow?
    let signed: (String) -> Void
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online
    @State private var problem: String?
    @State private var paper: SalePaper?
    @State private var requestID = UUID().uuidString
    @State private var working = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let design: HomeDesign? = HomeCatalog.designs.first { $0.id == rental?.design }
        MBScroll {
            if let l = rental, let design {
                let rent: String = store.engine?.homeCurrency.compact(l.unitPrice) ?? ""
                HomePhoto(source: HomePictures.photo(design: design.id), ratio: 1.6, fills: true)
                VStack(alignment: .leading, spacing: MB.Space.xs) {
                    Text(rent + " a month").mbText(.screenTitle, color: MB.ink).accessibilityAddTraits(.isHeader)
                    if let average = store.engine?.homeRentAverage(design.classID, countryCode: l.countryCode) {
                        Text("Homes like it rent for about \(store.engine?.homeCurrency.compact(average) ?? "").").mbText(.body, color: MB.inkSoft)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                HomeFigure(label: "District", value: l.home?.district ?? "")
                HomeFigure(label: "Length", value: "12 game months")
                HomeNotice(text: problem)
                Button("Rent for " + rent + " a month") { confirm(l, rent: rent) }
                    .buttonStyle(MBPrimaryButtonStyle())
                    .disabled(working)
                    .accessibilityIdentifier("home-rent-sign")
                HomeFigure(label: "You pay now", value: rent + ", no deposit")
                HomeFigure(label: "Drive", value: "\(design.driveSpaces) cars")
                HomeFigure(label: "Garage", value: design.garageSpaces == 0 ? "None" : "\(design.garageSpaces) cars")
                HomeFigure(label: "Kind of home", value: design.title)
                HomeFigure(label: "Landlord", value: l.sellerName ?? "")
                if l.mine != true { AuthorSafetyButton(author: ContentAuthor(kind: .home, ref: l.id, name: l.sellerName ?? "the landlord")) }
            } else {
                Text("Somebody was faster").mbText(.screenTitle, color: MB.ink).frame(maxWidth: .infinity, alignment: .leading)
                Text("That home is no longer to rent.").mbText(.body, color: MB.inkSoft).frame(maxWidth: .infinity, alignment: .leading)
                Button("See other homes to rent") { dismiss() }.buttonStyle(MBPrimaryButtonStyle())
            }
        }
        .mbScreen(title: rental?.home?.title ?? "Home", subtitle: design?.title ?? "")
        .fullScreenCover(item: $paper) { (p: SalePaper) in
            SalePaperPage(paper: p) { paper = nil }
                .environment(store)
                .environment(online)
        }
    }

    private func confirm(_ l: HomeRentRow, rent: String) {
        paper = SalePaper(title: "Lease", heading: "You rent " + (l.home?.title ?? "this home"),
                          message: rent + " a game month for 12 game months. The first month is paid now, the next ones when your game reaches month end.",
                          button: "Sign and rent", amount: rent, document: "Lease") { (_: String) in
            working = true
            Task {
                do {
                    try await online.service.signHomeLease(l.id, requestID: requestID)
                    MBHaptics.play(.sealThud)
                    await online.bookSettlements(store: store)
                    await HomeRentals.sync(store: store, service: online.service)
                    let key: String? = store.engine?.state.homesRecord.tenancies.first { $0.lease.tenant && $0.lease.buildingID == l.buildingID }?.key
                    if let key { signed(key) }
                } catch {
                    problem = (error as? OnlineError)?.errorDescription
                }
                working = false
            }
        }
    }
}

struct HomeListingRooms: View {
    let package: HomePackage

    var body: some View {
        LazyVStack(spacing: MB.Space.m) {
            ForEach(HomeCatalog.design(countryCode: package.countryCode, package.classID).rooms, id: \.self) { (room: HomeRoomID) in
                HomeHeading(text: room.title)
                HomeRoomPicture(room: room, furniture: package.rooms[room.rawValue]?.styles[HomeStyleSlot.furniture.rawValue] ?? HomeCatalog.styles(.furniture)[0].id,
                                styles: package.rooms[room.rawValue]?.styles ?? [:])
            }
        }
    }
}

struct FriendHomeDoor: View {
    let placeID: String
    var pale = false
    @Environment(OnlineSession.self) private var online: OnlineSession?
    @State private var home: HomeAtPlace?
    @State private var shown = false
    @State private var hasMuseum = false
    @State private var museumShown = false

    @ViewBuilder private func door(_ title: String, identifier: String = "city-visit-home", action: @escaping () -> Void) -> some View {
        if pale {
            CityMapWideButton(title: title, main: false, pale: true, identifier: identifier, action: action)
        } else {
            Button(title, action: action)
                .buttonStyle(BuildButtonStyle())
                .accessibilityIdentifier(identifier)
        }
    }

    var body: some View {
        VStack(spacing: MB.Space.s) {
            if let home {
                door("Visit " + (home.name ?? "their") + (home.name == nil ? " home" : " at home")) { shown = true }
                    .navigationDestination(isPresented: $shown) { HomeEntry.screen(home.key, visit: HouseVisit(ownerID: home.ownerID, name: home.name ?? "A friend")) }
                if hasMuseum {
                    door("Visit " + (home.name.map { $0 + "'s" } ?? "their") + " museum", identifier: "city-visit-museum") { museumShown = true }
                        .navigationDestination(isPresented: $museumShown) { MuseumVisitPage(owner: home.ownerID) }
                }
            }
        }
        .task(id: placeID) {
            home = nil
            hasMuseum = false
            guard let online, online.isSignedIn else { return }
            home = try? await online.service.homeAtPlace(placeID)
            guard let found = home, let homes = try? await online.service.friendHomes(ownerID: found.ownerID) else { return }
            hasMuseum = homes.contains { $0.key == found.key && $0.visit.museum == true }
        }
    }
}

struct FriendHomesPage: View {
    let ownerID: String
    let name: String
    var only = ""
    var mine = false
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
            ForEach(homes.filter { only.isEmpty || $0.key == only }) { (home: FriendHome) in section(home) }
            HomeNotice(text: problem)
        }
        .mbScreen(title: mine ? "Visitors" : name + " at home")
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
            HomePhoto(source: HomePictures.photo(countryCode: visit.countryCode, tier: visit.tier), ratio: 1.6, fills: true)
            HomePlotPicture(countryCode: visit.countryCode, tier: visit.tier,
                             cars: visit.cars.enumerated().compactMap { (i: Int, c: HomeVisit.Car) -> HomeCar? in
                                 c.onDrive ? HomeCar(id: "\(i)", title: c.title, value: 0, style: CarStyle(rawValue: c.style) ?? .saloon, artItemID: c.artItemID, homeID: home.key, onDrive: true) : nil
                             })
            let inside: [HomeVisit.Car] = visit.cars.filter { !$0.onDrive }
            if !inside.isEmpty || visit.garageLook != nil {
                HomeGaragePicture(look: GarageLook(rawValue: visit.garageLook ?? "") ?? .simple, styles: inside.map { CarStyle(rawValue: $0.style) ?? .saloon }, names: inside.map(\.title))
            }
            ForEach(Array(visit.cars.filter { !$0.onDrive }.enumerated()), id: \.offset) { (_, car: HomeVisit.Car) in
                HStack(spacing: MB.Space.s) {
                    HomeCarPicture(style: CarStyle(rawValue: car.style) ?? .saloon, onDrive: false)
                    MBRow(title: car.title, subtitle: "In the garage")
                }
                MBHairline()
            }
            ForEach(visit.rooms.keys.sorted(), id: \.self) { (key: String) in
                let liked: Bool = home.liked.contains(key)
                let here: [HomeVisit.Thing] = visit.things.filter { $0.room == key }
                let pieces: String = here.map(\.title).joined(separator: ", ")
                if let room = HomeRoomID(rawValue: key) {
                    HomeRoomPicture(room: room, furniture: visit.rooms[key]?[HomeStyleSlot.furniture.rawValue] ?? HomeCatalog.styles(.furniture)[0].id,
                                    styles: visit.rooms[key] ?? [:], art: here.filter { $0.kind == HomeItemKind.art.rawValue }.map(\.artItemID),
                                    wines: room == .cellar ? here.filter { $0.kind == HomeItemKind.wine.rawValue }.map(\.artItemID) : [])
                }
                HStack(spacing: MB.Space.s) {
                    MBRow(title: HomeRoomID(rawValue: key)?.title ?? key, subtitle: pieces.isEmpty ? nil : pieces)
                    if mine {
                        Text("\(home.likes[key] ?? 0) likes").mbText(.caption, color: MB.inkSoft)
                    } else {
                        Button(liked ? "Liked \(home.likes[key] ?? 1)" : "Like") {
                            attempt { try await online.service.likeHomeRoom(ownerID: ownerID, key: home.key, room: key) }
                        }
                        .buttonStyle(MBQuietButtonStyle(textOnly: true))
                        .disabled(liked)
                        .frame(minWidth: MB.Space.touch, minHeight: MB.Space.touch)
                    }
                }
                MBHairline()
            }
            if !visit.plaques.isEmpty {
                HomeHeading(text: "Collections")
                VStack(spacing: 0) {
                    ForEach(visit.plaques.compactMap(HomeCollectionID.init(rawValue:)), id: \.self) { (id: HomeCollectionID) in
                        MBRow(title: id.title) { Text("Plaque").mbText(.rowFigure, color: MB.gain) }
                        MBHairline()
                    }
                }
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
            if !mine { guestField(home) }
        }
    }

    @ViewBuilder private func guestField(_ home: FriendHome) -> some View {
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
