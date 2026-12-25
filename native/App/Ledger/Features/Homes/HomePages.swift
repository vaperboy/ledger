import SwiftUI
import GameCore
import Countries
import Property
import Simulation

struct HomeFigure: View {
    let label: String
    let value: String

    var body: some View {
        VStack(spacing: 0) {
            MBRow(title: label) { Text(value).mbText(.rowFigure, color: MB.ink) }
            MBHairline()
        }
    }
}

struct HomeNotice: View {
    let text: String?

    var body: some View {
        if let text {
            Text(text).mbText(.caption, color: MB.loss).frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct HomePair<Content: View>: View {
    @ViewBuilder var content: () -> Content
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let layout: AnyLayout = type.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: MB.Space.xs)) : AnyLayout(HStackLayout(spacing: MB.Space.s))
        layout { content() }
    }
}

struct HomeHeading: View {
    let text: String

    var body: some View {
        Text(text).mbText(.overline, color: MB.inkSoft).frame(maxWidth: .infinity, alignment: .leading).accessibilityAddTraits(.isHeader)
    }
}

struct HomeOfferSummary: ScreenSummary {
    var offer: HomeOfferRead?
    var currencyCode: String

    static func make(_ e: GameEngine, id: String) -> HomeOfferSummary {
        let cur: Currency = e.homeCurrency
        guard let o = e.homeOffer(id) else { return HomeOfferSummary(offer: nil, currencyCode: cur.country.currencyCode) }
        let quote = e.quoteHomeContract(offerID: id)
        let design: HomeDesign = HomeCatalog.design(countryCode: o.countryCode, o.classID)
        let city: String = e.homeCities(countryCode: o.countryCode).first { $0.id == o.cityID }?.name ?? o.district
        let cars: Int = o.garageSpaces + o.driveSpaces
        let sell: Double? = e.homeAverages(classID: o.classID, countryCode: o.countryCode, cityID: o.cityID)?.sell
        var market: [[String]] = [[cur.compact(o.averageRent), "rent a month"], ["\(e.homeOffers(countryCode: o.countryCode, cityID: o.cityID).count)", "homes for sale"]]
        if let sell { market.append([cur.compact(sell), "selling, after fee"]) }
        let day: HomeOfferDaily? = quote.map { (q: ContractQuote) -> HomeOfferDaily in
            HomeOfferDaily(now: cur.compact(q.dueAtSigning) + " now", then: "then \(cur.compact(q.minimumDaily)) a day, \(q.termDays) days")
        }
        return HomeOfferSummary(offer: HomeOfferRead(title: o.title, district: o.district, city: city, countryCode: o.countryCode, tier: HomeCatalog.homeClass(o.classID).tier,
            facts: [["\(design.rooms.count)", design.rooms.count == 1 ? "room" : "rooms"], ["\(Int(o.area)) m\u{00B2}", "living space"],
                    [cars == 1 ? "1 car" : "\(cars) cars", "\(o.garageSpaces) inside, \(o.driveSpaces) out"]],
            average: cur.compact(o.averagePrice), market: market,
            figures: [["Home", design.title], ["Price", cur.compact(o.price)], ["Running costs a week", cur.compact(o.weeklyCost)], ["Floors", "\(design.floors)"],
                      ["Plot", "\(Int(o.plotArea)) m\u{00B2}"], ["Parking", "\(o.garageSpaces) garage, \(o.driveSpaces) drive"]],
            roomIDs: design.rooms, price: cur.compact(o.price), daily: day), currencyCode: cur.country.currencyCode)
    }
}

struct HomeOfferDaily: Equatable, Sendable {
    var now: String
    var then: String
}

struct HomeOfferRead: Equatable, Sendable {
    var title: String
    var district: String
    var city: String
    var countryCode: String
    var tier: Int
    var facts: [[String]]
    var average: String
    var market: [[String]]
    var figures: [[String]]
    var roomIDs: [HomeRoomID]
    var price: String
    var daily: HomeOfferDaily?
}

private enum HomeOfferPay: String, CaseIterable, Hashable {
    case daily = "Day by day"
    case cash = "Cash"
}

struct HomeOfferPage: View {
    let offerID: String
    let sign: () -> Void
    @Environment(GameStore.self) private var store
    @State private var pay: HomeOfferPay = .daily
    @State private var shown: HomeRoomID?

    var body: some View {
        let id: String = offerID
        let s = store.summary("homes.offer.\(id)") { HomeOfferSummary.make($0, id: id) }
        MBScroll {
            if let o = s?.offer {
                pictures(o)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(o.title).mbText(.screenTitle, color: MB.ink).accessibilityAddTraits(.isHeader)
                    Text("\(o.district). Ready built, sold by \(o.city) Homes").mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                columns(o.facts)
                VStack(alignment: .leading, spacing: MB.Space.s) {
                    Text("Average for this size, \(o.city)").mbText(.caption, color: MB.inkSoft)
                    Text(o.average).mbText(.screenTitle, color: MB.ink)
                    MBHairline()
                    columns(o.market)
                }
                .mbWell()
                payment(o)
                VStack(spacing: 0) {
                    ForEach(o.figures, id: \.self) { (f: [String]) in HomeFigure(label: f[0], value: f[1]) }
                }
                Text(o.roomIDs.map(\.title).joined(separator: ", ")).mbText(.caption, color: MB.inkSoft).frame(maxWidth: .infinity, alignment: .leading)
            } else {
                MBEmptyState.nothingFound(title: HomeRefusal.gone.message)
            }
        }
        .mbScreen(title: "Home for sale", subtitle: s?.offer?.city ?? "")
    }

    private func pictures(_ o: HomeOfferRead) -> some View {
        VStack(spacing: MB.Space.xs) {
            if let room = shown {
                HomeRoomPicture(room: room, furniture: HomeCatalog.styles(.furniture)[0].id)
            } else {
                HomePhoto(source: HomePictures.photo(countryCode: o.countryCode, tier: o.tier), ratio: 4.0 / 3.0, fills: true)
            }
            MBHScroll {
                thumbnail(nil, o)
                ForEach(o.roomIDs, id: \.self) { (room: HomeRoomID) in thumbnail(room, o) }
            }
        }
    }

    private func thumbnail(_ room: HomeRoomID?, _ o: HomeOfferRead) -> some View {
        Button { shown = room } label: {
            Group {
                if let room {
                    HomeRoomPicture(room: room, furniture: HomeCatalog.styles(.furniture)[0].id)
                } else {
                    HomePhoto(source: HomePictures.photo(countryCode: o.countryCode, tier: o.tier), ratio: 4.0 / 3.0, fills: true)
                }
            }
            .frame(width: 64, height: 48)
            .clipShape(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).strokeBorder(MB.brass, lineWidth: shown == room ? MB.Stroke.rim : 0))
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityLabel(room?.title ?? "Outside")
        .accessibilityAddTraits(shown == room ? .isSelected : [])
    }

    private func columns(_ items: [[String]]) -> some View {
        HStack(alignment: .top, spacing: MB.Space.s) {
            ForEach(items, id: \.self) { (item: [String]) in
                VStack(alignment: .leading, spacing: 0) {
                    Text(item[0]).mbText(.rowFigure, color: MB.ink).lineLimit(1).minimumScaleFactor(0.7)
                    Text(item[1]).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
            }
        }
    }

    @ViewBuilder private func payment(_ o: HomeOfferRead) -> some View {
        if let daily = o.daily {
            MBSegmented(selection: $pay, items: HomeOfferPay.allCases, title: { (p: HomeOfferPay) -> String in p.rawValue }, label: "How you pay",
                        identifier: { (p: HomeOfferPay) -> String in p == .daily ? "home-pay-daily" : "home-pay-cash" })
            if pay == .daily {
                HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                    Text(daily.now).mbText(.rowFigure, color: MB.ink)
                    Spacer(minLength: MB.Space.s)
                    Text(daily.then).mbText(.caption, color: MB.inkSoft).multilineTextAlignment(.trailing)
                }
                .accessibilityElement(children: .combine)
            }
        }
        if o.daily != nil && pay == .daily {
            Button("Pay day by day") { open() }
                .buttonStyle(MBPrimaryButtonStyle())
                .accessibilityIdentifier("home-contract")
        } else {
            Button("Buy for " + o.price) { open() }
                .buttonStyle(MBPrimaryButtonStyle())
                .accessibilityIdentifier("home-buy")
        }
    }

    private func open() {
        MBHaptics.play(.pressMain)
        sign()
    }
}

struct HomeRead: Equatable, Sendable {
    var home: HomeSummaryHome
    var cars: [HomeCar]
    var figures: [[String]]
    var rooms: [HomeRoomLine]
    var rent: Double
    var rentText: String
    var saleText: String
    var saleBlocked: String?
    var sellMessage: String
    var evictLeaseID: String?
    var endLeaseID: String?
    var noticeGiven: Bool
    var playerLet: Bool
    var tags: [HomeTag]
    var garageLook: GarageLook
}

struct HomeSummaryHome: Equatable, Sendable {
    var title: String
    var line: String
    var countryCode: String
    var tier: Int
    var luxuryItemID: String
    var isMain: Bool
    var isLet: Bool
    var isLuxury: Bool
    var value: Double
    var isRented: Bool
    var design: String
}

struct HomeRoomLine: Equatable, Sendable, Identifiable {
    var room: HomeRoomID
    var detail: String
    var style: String
    var id: HomeRoomID { room }
}

struct HomeReadSummary: ScreenSummary {
    var read: HomeRead?

    static func make(_ e: GameEngine, key: String) -> HomeReadSummary {
        guard let h = e.home(key), let quote = e.homeSaleQuote(key) else { return HomeReadSummary(read: nil) }
        let cur: Currency = e.homeCurrency
        var figures: [[String]] = h.isRented ? [] : [["Worth today", cur.compact(h.value)], ["Paid", cur.compact(h.paid)]]
        if let lease = h.tenancy?.lease {
            figures.append([lease.tenant ? "Landlord" : "Tenant", lease.otherName])
            figures.append(["Rent a month", cur.compact(lease.monthlyRent)])
            figures.append(["Months paid", "\(lease.periodsPaid) of \(lease.termMonths)"])
            if lease.arrears > 0 { figures.append(["Rent owed", cur.compact(lease.arrears)]) }
        }
        var rent: Double = 0
        if !h.isLuxury, let averages = e.homeAverages(classID: h.classID, countryCode: h.countryCode, cityID: h.cityID) {
            figures.append(["Average for this size", cur.compact(averages.buy)])
            figures.append(["Average rent a month", cur.compact(averages.rent)])
            rent = averages.rent
        }
        if h.isRented { figures = figures.filter { $0[0] != "Average for this size" } }
        figures.append(["Running costs a week", cur.compact(e.homeWeeklyCost(key))])
        figures.append(["Parking", "\(h.garageSpaces) garage, \(h.driveSpaces) drive"])
        figures.append(["Kind of home", h.className])
        let street: String = h.buildingRef.flatMap { e.cityPlace(of: $0)?.address } ?? h.district
        let address: String = [street, h.cityName].filter { !$0.isEmpty }.joined(separator: ", ")
        let things: [HomeThing] = e.homeThings().filter { $0.homeID == key }
        let rooms: [HomeRoomLine] = h.rooms.map { (room: HomeRoomID) -> HomeRoomLine in
            let n: Int = things.filter { $0.room == room }.count
            let word: String = room == .cellar ? "bottle" : "piece"
            return HomeRoomLine(room: room, detail: n == 0 ? "" : (n == 1 ? "1 \(word)" : "\(n) \(word)s"), style: e.homeRoom(key, room)?.chosen[.furniture] ?? "simple")
        }
        let marks: [String: [Double]] = HomeArt.data.tags["home." + h.designID] ?? [:]
        let tags: [HomeTag] = marks.keys.sorted().compactMap { (name: String) -> HomeTag? in
            let point: [Double] = marks[name] ?? []
            let room: HomeRoomID? = HomeRoomID(rawValue: name)
            guard point.count == 2, name == "garage" ? h.garageSpaces > 0 : h.rooms.contains(where: { $0 == room }) else { return nil }
            return HomeTag(id: name, title: name == "garage" ? "Garage" : (room?.title ?? name), x: point[0], y: point[1])
        }
        var message: String = "You get " + cur.compact(quote.price - quote.fee) + " after the fee."
        if quote.cars > 0 {
            message += " " + (quote.carsThatMove >= quote.cars ? "The cars move to your other homes." : "\(quote.cars - quote.carsThatMove) of \(quote.cars) cars lose their parking.")
        }
        if quote.things > 0 { message += " What stands in the rooms goes back to your collection." }
        return HomeReadSummary(read: HomeRead(
            home: HomeSummaryHome(title: h.title, line: [address, HomeWords.state(h)].filter { !$0.isEmpty }.joined(separator: " \u{00B7} "),
                                  countryCode: h.countryCode, tier: h.tier, luxuryItemID: h.luxuryItemID, isMain: h.isMain, isLet: h.isLet, isLuxury: h.isLuxury, value: h.value, isRented: h.isRented, design: h.designID),
            cars: e.parkedCars(in: key), figures: figures, rooms: rooms, rent: rent, rentText: "Let for " + cur.compact(rent) + " a month",
            saleText: "Sell for " + cur.compact(quote.price), saleBlocked: quote.refusal?.message, sellMessage: message,
            evictLeaseID: h.tenancy?.lease.evictable == true ? h.tenancy?.lease.id : nil,
            endLeaseID: h.isRented && h.tenancy?.lease.active == true && h.tenancy?.lease.noticeGiven != true ? h.tenancy?.lease.id : nil,
            noticeGiven: h.isRented && h.tenancy?.lease.noticeGiven == true, playerLet: h.tenancy != nil, tags: tags, garageLook: e.garageLook(key)))
    }
}

enum HousePart: String, Hashable, Identifiable {
    case garage, visitors
    var id: String { rawValue }
}

struct HomePage: View {
    let homeKey: String
    let gone: () -> Void
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online
    @State private var problem: String?
    @State private var pending: PendingAction?
    @State private var room: HomeRoomID?
    @State private var part: HousePart?
    @State private var unreachedRent: Double?
    @State private var bare = false

    var body: some View {
        let key: String = homeKey
        let s = store.summary("homes.home.\(key)") { HomeReadSummary.make($0, key: key) }
        MBScroll {
            if let read = s?.read {
                content(read)
            } else {
                MBEmptyState.nothingFound(title: HomeRefusal.notOwned.message)
            }
        }
        .mbScreen(title: s?.read?.home.title ?? "Home", subtitle: s?.read?.home.line ?? "", trailing: {
            Button { bare.toggle() } label: {
                MBIconView(.eye, size: 20, color: MB.ink).frame(width: MB.Space.touch, height: MB.Space.touch)
            }
            .accessibilityLabel(bare ? "Show the rooms" : "Show only the house")
            .accessibilityIdentifier("home-eye")
        })
        .mbConfirm($pending)
        .navigationDestination(item: $room) { (r: HomeRoomID) in HomeRoomPage(homeKey: homeKey, room: r) }
        .navigationDestination(item: $part) { (p: HousePart) in destination(p) }
        .onDisappear {
            if room == nil, part == nil, online.isSignedIn { Task { await HomeShowing.refresh(store: store, service: online.service, leaving: true) } }
        }
    }

    @ViewBuilder private func content(_ read: HomeRead) -> some View {
        let h: HomeSummaryHome = read.home
        let driven: [HomeCar] = read.cars.filter(\.onDrive)
        let onPhoto: Bool = h.luxuryItemID.isEmpty && HomeArt.photoAspect(design: h.design) != nil
        if h.luxuryItemID.isEmpty {
            HomeTaggedPhoto(design: h.design, tags: bare ? [] : read.tags, cars: driven) { (id: String) in
                if id == "garage" { part = .garage } else { room = HomeRoomID(rawValue: id) }
            }
        } else {
            HomePhoto(source: HomePictures.home(countryCode: h.countryCode, tier: h.tier, luxuryItemID: h.luxuryItemID))
        }
        if !onPhoto { HomePlotPicture(countryCode: h.countryCode, tier: h.tier, cars: driven) }
        if !bare { details(read) }
    }

    @ViewBuilder private func details(_ read: HomeRead) -> some View {
        let h: HomeSummaryHome = read.home
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text("Rooms").mbText(.screenTitle, color: MB.ink).accessibilityAddTraits(.isHeader)
            Text("Tap a room to change it").mbText(.caption, color: MB.inkSoft)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        MBHScroll {
            ForEach(read.rooms) { (line: HomeRoomLine) in
                HomeChoiceCard(title: line.room.title, detail: line.detail.isEmpty ? line.style.capitalized : line.detail) { room = line.room } picture: {
                    HomePhoto(source: HomePictures.room(line.room, furniture: line.style), scene: .room, ratio: 112.0 / 92.0)
                }
                .accessibilityIdentifier("home-room-" + line.room.rawValue)
            }
        }
        VStack(spacing: 0) {
            MBHairline()
            let outside: Int = read.cars.filter(\.onDrive).count
            Button { part = .garage } label: {
                MBRow(title: "Garage", subtitle: "\(read.cars.count - outside) inside, \(outside) on the drive") {
                    HomeGaragePicture(look: read.garageLook, styles: read.cars.filter { !$0.onDrive }.map(\.style)).frame(width: MB.Space.touch * 1.4)
                } trailing: {
                    Text("Open").mbText(.caption, color: MB.gain)
                }
            }
            .buttonStyle(MBRowButtonStyle())
            .accessibilityIdentifier("home-garage")
            MBHairline()
            if museumHere { MuseumEntryRow() }
        }
        HomeNotice(text: problem)
        actions(read)
        if !h.isMain && !h.isLet {
            Button("Move in") { run { $0.moveIntoHome(homeKey) } }
                .buttonStyle(MBPrimaryButtonStyle())
                .accessibilityIdentifier("home-move-in")
        }
        if h.isMain {
            Button("Move out") { run { $0.moveOutOfHome() } }.buttonStyle(MBSecondaryButtonStyle())
        }
        if let leaseID = read.evictLeaseID {
            Button("End the lease for unpaid rent") { evict(leaseID) }
                .buttonStyle(MBNegativeButtonStyle())
                .accessibilityIdentifier("home-evict")
        }
        if let leaseID = read.endLeaseID {
            Button("End the lease") { endLease(leaseID) }
                .buttonStyle(MBNegativeButtonStyle())
                .accessibilityIdentifier("home-end-lease")
        }
        if read.noticeGiven { Text("Notice given. The lease ends after next month.").mbText(.caption, color: MB.inkSoft) }
        if h.isLet && !read.playerLet, let building = store.engine?.home(homeKey)?.buildingRef?.id {
            HomeLetAgentRow(buildingID: building)
        }
        if online.isSignedIn {
            HomeShowControl(homeKey: homeKey)
            if !h.isLuxury && !h.isRented { HomeListControl(homeKey: homeKey) }
        }
        if !read.cars.isEmpty { HomeCarRow(cars: read.cars) }
        VStack(spacing: 0) {
            ForEach(read.figures, id: \.self) { (f: [String]) in HomeFigure(label: f[0], value: f[1]) }
        }
        VStack(spacing: 0) {
            Button { store.openAllHomes() } label: { MBRow(title: "All homes, renovations and new builds", chevron: true) }
                .buttonStyle(MBRowButtonStyle())
                .accessibilityIdentifier("home-all")
            MBHairline()
            if online.isSignedIn && store.engine?.isHomeShown(homeKey) == true { link("Visitors and guest book", id: "home-visitors", to: .visitors) }
            if let building = HomeKey.buildingID(homeKey), !h.isRented {
                Button { store.push(.building(building)) } label: { MBRow(title: "Building, repairs and extensions", chevron: true) }
                    .buttonStyle(MBRowButtonStyle())
                    .accessibilityIdentifier("home-building")
                MBHairline()
            }
        }
        SignedDeedList(key: homeKey)
        if let s = store.summary("homes.yours", HomesYoursSummary.make) { HomeCollections(plaques: s.plaques) }
    }

    private var museumHere: Bool {
        guard let engine = store.engine, let home = engine.home(homeKey), !home.isLet, home.rooms.contains(.gallery) else { return false }
        return engine.museumHome == nil || engine.museumHome == homeKey
    }

    @ViewBuilder private func actions(_ read: HomeRead) -> some View {
        let h: HomeSummaryHome = read.home
        let building: Int? = h.isRented || h.isLuxury ? nil : HomeKey.buildingID(homeKey)
        let canEndLetting: Bool = h.isLet && !read.playerLet
        let canLet: Bool = !h.isMain && !h.isLet && !h.isRented
        HomePair {
            if let building {
                Button("Renovate") { renovate(building) }
                    .buttonStyle(MBSecondaryButtonStyle(size: .large))
                    .disabled(store.engine?.frozenReason(AssetRef(kind: .building, id: building)) != nil)
                    .accessibilityIdentifier("home-renovate")
            }
            if canEndLetting {
                Button("End the letting") { run { $0.stopLettingHome(homeKey) } }
                    .buttonStyle(MBSecondaryButtonStyle(size: .large))
            } else if canLet {
                Button("Let") { letOut(rent: read.rent) }
                    .buttonStyle(MBSecondaryButtonStyle(size: .large))
                    .accessibilityLabel(h.isLuxury ? "Let it on AirStay" : read.rentText)
                    .accessibilityIdentifier("home-let")
            }
            if !h.isRented {
                Button("Sell") { confirmSale(read) }
                    .buttonStyle(MBSecondaryButtonStyle(size: .large))
                    .disabled(read.saleBlocked != nil)
                    .accessibilityLabel(read.saleText)
                    .accessibilityIdentifier("home-sell")
            }
        }
        let offers: [String] = [canLet ? (h.isLuxury ? "Let it on AirStay" : read.rentText) : "", h.isRented ? "" : read.saleText].filter { !$0.isEmpty }
        if !offers.isEmpty { Text(offers.joined(separator: " \u{00B7} ")).mbText(.caption, color: MB.inkSoft) }
        if canLet && unreachedRent != nil { MBEmptyState.error(title: CityWords.unreachable, retry: { letOut(rent: read.rent) }) }
        if !h.isRented, let why = read.saleBlocked {
            Text(why).mbText(.caption, color: MB.inkSoft)
        }
    }

    private func renovate(_ building: Int) {
        if let projectID = store.buildBuildingNow(building)?.upgradeProjectID {
            store.push(.buildProject(projectID))
        } else {
            store.push(.extendBuilding(building))
        }
    }

    @ViewBuilder private func link(_ title: String, id: String, to target: HousePart) -> some View {
        Button { part = target } label: { MBRow(title: title, chevron: true) }
            .buttonStyle(MBRowButtonStyle())
            .accessibilityIdentifier(id)
        MBHairline()
    }

    @ViewBuilder private func destination(_ target: HousePart) -> some View {
        switch target {
        case .garage: HomeGarageScenePage(homeKey: homeKey)
        case .visitors: FriendHomesPage(ownerID: online.profile?.id ?? "", name: "", only: homeKey, mine: true)
        }
    }

    private func letOut(rent: Double) {
        unreachedRent = nil
        Task { @MainActor in
            if let ref = store.engine?.home(homeKey)?.buildingRef, await !store.cityReachable(for: ref) {
                unreachedRent = rent
                return
            }
            run { $0.letHome(homeKey, monthlyRent: rent) }
        }
    }

    private func run(_ body: (inout GameEngine) -> Result<Void, HomeRefusal>) {
        switch store.act(body) {
        case .success?:
            problem = nil
            MBHaptics.play(.outcomeGood)
            if online.isSignedIn { Task { await HomeRentals.sync(store: store, service: online.service) } }
        case .failure(let refusal)?:
            problem = refusal.message
        case nil:
            break
        }
    }

    private func evict(_ leaseID: String) {
        pending = PendingAction(title: "End the lease", message: "The tenant loses the home for unpaid rent.", button: "End it", destructive: true, alwaysAsk: true) {
            Task {
                do {
                    try await online.service.evictHomeTenant(leaseID)
                    await HomeRentals.sync(store: store, service: online.service)
                } catch {
                    problem = (error as? OnlineError)?.errorDescription
                }
            }
        }
    }

    private func endLease(_ leaseID: String) {
        pending = PendingAction(title: "End the lease", message: "One game month of notice. You pay that month and then move out.", button: "End it", destructive: true, alwaysAsk: true) {
            Task {
                do {
                    try await online.service.endHomeLease(leaseID)
                    await HomeRentals.sync(store: store, service: online.service)
                } catch {
                    problem = (error as? OnlineError)?.errorDescription
                }
            }
        }
    }

    private func confirmSale(_ read: HomeRead) {
        pending = PendingAction(title: read.saleText, message: read.sellMessage, button: "Sell", destructive: true, alwaysAsk: true) {
            switch store.act({ (e: inout GameEngine) -> Result<Double, HomeRefusal> in e.sellHome(homeKey) }) {
            case .success?:
                MBHaptics.play(.sealThud)
                if online.isSignedIn { Task { try? await online.service.shareHome(key: homeKey, visit: nil) } }
                gone()
            case .failure(let refusal)?:
                problem = refusal.message
            case nil:
                break
            }
        }
    }
}

struct HomeRoomSummary: ScreenSummary {
    var read: HomeRoomRead?
    var home: String
    var chosen: [String: String]
    var wines: [HomeWineLine]
    var prices: [String: String]
    var values: [String: String]
    var frameArt: [String]
    var shelfWines: [String]

    static func make(_ e: GameEngine, key: String, room: HomeRoomID) -> HomeRoomSummary {
        let cur: Currency = e.homeCurrency
        var read: HomeRoomRead? = e.homeRoom(key, room)
        for (slot, list) in read?.choices ?? [:] {
            read?.choices[slot] = list.filter { (c: HomeStyleChoice) -> Bool in
                HomeArt.offered(c.style, in: room, has: { (key: String) -> Bool in HomePictures.art(key) != nil })
            }
        }
        var chosen: [String: String] = [:]
        for (slot, style) in read?.chosen ?? [:] { chosen[slot.rawValue] = style }
        var prices: [String: String] = [:]
        for list in (read?.choices ?? [:]).values {
            for c in list where !c.owned { prices[c.id] = cur.compact(c.price) }
        }
        var values: [String: String] = [:]
        for t in (read?.things ?? []) + (read?.spare ?? []) { values[t.id] = cur.compact(t.value) }
        let wines: [HomeWineLine] = read?.capacity[.wine] == nil ? [] : e.wineOffers().map { HomeWineLine(id: $0.id, name: $0.wine.name, price: cur.compact($0.price)) }
        return HomeRoomSummary(read: read, home: e.home(key)?.title ?? "", chosen: chosen, wines: wines, prices: prices, values: values, frameArt: e.homeFrameArt(key, room: room),
                               shelfWines: room == .cellar ? e.homeShelfWines(key) : [])
    }
}

struct HomeWineLine: Equatable, Sendable, Identifiable {
    var id: String
    var name: String
    var price: String
}

struct HomeRoomPage: View {
    let homeKey: String
    let room: HomeRoomID
    @Environment(GameStore.self) private var store
    @State private var problem: String?
    @State private var pending: PendingAction?
    @State private var tab = ""
    @State private var preview: HomeStyleChoice?
    @State private var bare = false
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let key: String = homeKey
        let id: HomeRoomID = room
        let s = store.summary("homes.room.\(key).\(id.rawValue)") { HomeRoomSummary.make($0, key: key, room: id) }
        MBScroll {
            if let s, let read = s.read {
                let furniture: String = preview?.style.slot == .furniture ? (preview?.style.id ?? "") : (read.chosen[.furniture] ?? "")
                HomeRoomPicture(room: room, furniture: furniture, styles: preview.map { s.chosen.merging([$0.style.slot.rawValue: $0.style.id]) { $1 } } ?? s.chosen,
                                art: s.frameArt, wines: s.shelfWines)
                HomeNotice(text: problem)
                if !bare {
                let open: [HomeStyleSlot] = HomeCatalog.slots(for: room).filter { (read.choices[$0]?.count ?? 0) > 1 }
                let slots: [HomeStyleSlot] = open.filter { $0 == .furniture } + open.filter { $0 != .furniture }
                let names: [String] = slots.map(\.title) + [room == .cellar ? "Wine" : (room == .dock ? "Boat" : "Art")]
                let shown: String = names.contains(tab) ? tab : (names.first ?? "")
                MBSegmented(selection: Binding(get: { shown }, set: { (v: String) in tab = v; preview = nil }), items: names, title: { $0 }, label: room.title)
                if let slot = slots.first(where: { $0.title == shown }) {
                    MBHScroll {
                        ForEach(read.choices[slot] ?? []) { (c: HomeStyleChoice) in
                            HomeChoiceCard(title: c.style.title, detail: c.selected ? "Yours" : (c.owned ? "Owned" : (s.prices[c.id] ?? "Free")), selected: preview.map { $0.id == c.id } ?? c.selected) {
                                preview = c.selected ? nil : c
                            } picture: {
                                if slot == .furniture {
                                    HomePhoto(source: HomePictures.room(room, furniture: c.style.id), scene: .room, ratio: 112.0 / 92.0)
                                } else {
                                    HomeRoomPicture(room: room, furniture: furniture, styles: [slot.rawValue: c.style.id])
                                }
                            }
                        }
                    }
                    if let picked = preview, picked.style.slot == slot {
                        HomePair {
                            Button("Undo") { preview = nil }.buttonStyle(MBSecondaryButtonStyle())
                            Button(picked.owned ? "Use this" : "Buy for " + (s.prices[picked.id] ?? "")) { choose(picked) }
                                .buttonStyle(MBPrimaryButtonStyle())
                                .accessibilityIdentifier("home-style-buy")
                        }
                    }
                } else {
                if !read.things.isEmpty {
                    HomeHeading(text: "In this room")
                    things(read.things, values: s.values, placed: true)
                }
                if !read.spare.isEmpty {
                    HomeHeading(text: "Yours to place")
                    things(read.spare, values: s.values, placed: false)
                }
                if read.things.isEmpty && read.spare.isEmpty && s.wines.isEmpty {
                    Text("Nothing to put up here yet.").mbText(.caption, color: MB.inkSoft)
                }
                if !s.wines.isEmpty {
                    HomeHeading(text: "Buy wine")
                    VStack(spacing: 0) {
                        ForEach(s.wines) { (w: HomeWineLine) in
                            Button { buy(w) } label: {
                                MBRow(title: w.name) { Text(w.price).mbText(.rowFigure, color: MB.ink) }
                            }
                            .buttonStyle(MBRowButtonStyle())
                            MBHairline()
                        }
                    }
                }
                }
                }
            } else {
                MBEmptyState.nothingFound(title: HomeRefusal.noRoom.message)
            }
        }
        .mbScreen(title: room.title, subtitle: s?.home ?? "", trailing: {
            Button { bare.toggle() } label: {
                MBIconView(.eye, size: 20, color: MB.ink).frame(width: MB.Space.touch, height: MB.Space.touch)
            }
            .accessibilityLabel(bare ? "Show the choices" : "Show only the room")
        })
        .mbConfirm($pending)
    }

    private func things(_ list: [HomeThing], values: [String: String], placed: Bool) -> some View {
        let layout: AnyLayout = type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: MB.Space.xs)) : AnyLayout(HStackLayout(spacing: MB.Space.s))
        return VStack(spacing: 0) {
            ForEach(list) { (t: HomeThing) in
                layout {
                    MBRow(title: t.title, subtitle: values[t.id] ?? "") {
                        ArtImage(source: HomePictures.thing(t), size: CGSize(width: MBRowMetrics.slot, height: MBRowMetrics.slot), shape: .rounded(0.2)) {
                            MBIconView(.building, size: 16, color: MB.inkSoft)
                        }
                    } trailing: {
                        EmptyView()
                    }
                    if placed && t.kind == .wine {
                        Button("Sell") { sell(t, value: values[t.id] ?? "") }.buttonStyle(MBQuietButtonStyle(textOnly: true)).frame(minWidth: MB.Space.touch, minHeight: MB.Space.touch)
                    }
                    Button(placed ? "Remove" : "Place") {
                        run { (e: inout GameEngine) -> Result<Void, HomeRefusal> in placed ? e.removeHomeThing(t.id) : e.placeHomeThing(t.id, home: homeKey, room: room) }
                    }
                    .buttonStyle(MBQuietButtonStyle(textOnly: true))
                    .frame(minWidth: MB.Space.touch, minHeight: MB.Space.touch)
                }
                MBHairline()
            }
        }
    }

    private func run(_ body: (inout GameEngine) -> Result<Void, HomeRefusal>) {
        switch store.act(body) {
        case .success?:
            problem = nil
            MBHaptics.play(.tick)
        case .failure(let refusal)?:
            problem = refusal.message
        case nil:
            break
        }
    }

    private func choose(_ c: HomeStyleChoice) {
        run { $0.chooseHomeStyle(homeKey, room: room, slot: c.style.slot, style: c.style.id) }
        preview = nil
    }

    private func buy(_ w: HomeWineLine) {
        pending = PendingAction(title: w.name, message: w.price, button: "Buy", alwaysAsk: true) {
            run { (e: inout GameEngine) -> Result<Void, HomeRefusal> in
                switch e.buyWine(w.id) {
                case .success(let id):
                    _ = e.placeHomeThing(id, home: homeKey, room: room)
                    return .success(())
                case .failure(let why):
                    return .failure(why)
                }
            }
        }
    }

    private func sell(_ t: HomeThing, value: String) {
        pending = PendingAction(title: "Sell " + t.title, message: "Worth " + value, button: "Sell", destructive: true, alwaysAsk: true) {
            run { (e: inout GameEngine) -> Result<Void, HomeRefusal> in e.sellWine(t.id).map { _ in () } }
        }
    }
}
