import SwiftUI
import GameCore
import Businesses
import Countries
import Property
import Simulation

enum CityCardDetail: String, CaseIterable, Sendable, Identifiable {
    case contest, askContest, party, sealed, together, residents, changeUse, seePlace, records, prices, fits, safety

    var id: String { rawValue }

    var words: String {
        switch self {
        case .contest: return "your contest"
        case .askContest: return "ask for a contest"
        case .party: return "opening party"
        case .sealed: return "sealed bids"
        case .together: return "build together"
        case .residents: return "who lives here"
        case .changeUse: return "change use"
        case .seePlace: return "see the place"
        case .records: return "more records"
        case .prices: return "prices nearby"
        case .fits: return "what fits here"
        case .safety: return "report or block"
        }
    }

    static func line(_ rows: [CityCardDetail]) -> String { rows.prefix(3).map(\.words).joined(separator: ", ") }
}

enum CityCardKind: Equatable, Sendable {
    case free, home, building, business, rentedOut, yours, theirs

    static func of(free: Bool, mine: Bool, isHome: Bool, floors: Bool, business: Bool, lease: Bool, floorM2: Int) -> CityCardKind {
        if free { return .free }
        guard mine else { return .theirs }
        if isHome { return .home }
        if floors { return .building }
        if business { return .business }
        return !lease && floorM2 > 0 ? .rentedOut : .yours
    }
}

enum CityCardWords {
    static func kind(_ kind: CityPlaceKind, floorM2: Int) -> String {
        if floorM2 == 0 { return "Plot" }
        switch kind {
        case .shopBuilding: return "Shop"
        case .office: return "Office"
        case .warehouse: return "Workshop"
        case .farm: return "Farm"
        case .forest: return "Forest"
        case .house: return "House"
        case .emptyPlot: return "Plot"
        }
    }

    static func offered(_ kind: CityPlaceKind, floorM2: Int, buying: Bool, address: String) -> String {
        "\(self.kind(kind, floorM2: floorM2)) to \(buying ? "buy" : "rent"), \(address)"
    }

    static func offer(buying: Bool, hard: Bool) -> String {
        let city: String = buying ? "The city sells it." : "The city rents it out."
        return (hard ? "Hard to staff. " : "Empty now. ") + city
    }

    static func factLine(_ facts: [CityCardFact]) -> String {
        facts.map { fact in fact.value + " " + fact.words + (fact.verdict.isEmpty ? "" : ", " + fact.verdict) }.joined(separator: " \u{00B7} ")
    }

    static func homeLine(cars: Int, outside: Int) -> String {
        if cars == 0 { return "Your home" }
        let held: String = "Your home, " + (cars == 1 ? "1 car" : "\(cars) cars")
        return outside == 0 ? held : held + ", \(outside) parked outside"
    }

    static func floors(_ count: Int) -> String { count == 1 ? "1 floor" : "\(count) floors" }

    static func staffing(minutes: Int, askPercent: Int, hasStop: Bool) -> [CityReason] {
        var out: [CityReason] = []
        if !hasStop { out.append(CityReason(good: false, text: "No bus or tram nearby")) }
        out.append(CityReason(good: false, text: "Staff travel about \(minutes) minutes"))
        out.append(CityReason(good: false, text: "Staff ask about " + Figures.percentPoints(Double(askPercent), decimals: 0) + " more pay"))
        return out
    }
}

struct CityCardFact: Equatable, Identifiable {
    var value: String
    var words: String
    var verdict: String = ""
    var tone: Int? = nil

    var id: String { words + value }
}

struct CityPlaceCard: View {
    var summary: CityMapSummary
    var place: CityPlaceRead
    var close: () -> Void
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online: OnlineSession?
    @State private var details = false
    @State private var nearHomes = false
    @State private var garageShown = false
    @State private var shared: SharedBuildCity?
    @State private var problem: String?
    @State private var asking = false

    private var key: CityKey { CityKey(countryCode: summary.read?.countryCode ?? "", cityID: summary.read?.cityID ?? "") }
    private func held(_ name: String) -> String { "card.\(name).\(place.id).\(CityShared.shared.revision)" }

    private var homeKey: String? { store.memo(held("home")) { $0.homeKey(cityPlaceID: place.id) } ?? nil }
    private var home: Home? { homeKey.flatMap { key in store.memo(held("homeRead")) { e in e.homes().first { $0.id == key } } ?? nil } }
    private var floorsRead: BuildingFloorsRead? { place.status == .mine ? store.memo(held("floors")) { $0.buildingFloors(placeID: place.id) } ?? nil : nil }
    private var company: Company? {
        guard place.status == .mine else { return nil }
        return store.engine?.state.companies.first { c in c.status.isLive && store.engine?.cityPlaceID(ofCompany: c.id) == place.id }
    }
    private var staffing: CityStaffingRead? {
        guard place.status == .free, place.place.floorM2 > 0, !place.forBuying else { return nil }
        let read: CityStaffingRead? = store.memo(held("staffing")) { $0.cityStaffing(placeID: place.id) } ?? nil
        return read?.hard == true ? read : nil
    }
    private var noise: CityNoiseNote? { summary.read.flatMap { read in store.memo(held("noise")) { $0.cityNoise(place.id, in: read) } ?? nil } }

    private var kind: CityCardKind {
        CityCardKind.of(free: place.status == .free, mine: place.status == .mine, isHome: homeKey != nil, floors: floorsRead != nil,
                        business: company != nil, lease: place.holder?.tenure == .lease, floorM2: place.place.floorM2)
    }

    private var wanted: Bool {
        place.status == .free && place.place.floorM2 == 0 && !store.citySeekers(placeID: place.id).isEmpty
    }

    private var records: [String] {
        guard let read = summary.read else { return [] }
        let records: CityRecordsRead? = CityShared.shared.town(key)?.records
        return CityPlaceFacts.lines(place, records: records, places: read.places, city: read.cityName) { (id: String) -> String in
            store.engine?.data.catalog[id]?.name ?? id
        }
    }

    private var rival: String? {
        guard place.status == .taken, let trade = place.holder?.trade, let engine = store.engine else { return nil }
        return engine.state.companies.filter { $0.status.isLive && $0.type == trade && $0.cityID == key.cityID }
            .compactMap { engine.cityPlaceID(ofCompany: $0.id) }.first
    }

    private var contest: CityRivalry? { CityNeighbours.shared.contests.first { $0.mine == place.id && $0.status == .running } }
    private var party: Bool { CityNeighbours.shared.party(key, placeID: place.id) != nil }
    private var sealed: Bool { CityNeighbours.shared.rare[key]?.contains { $0.placeID == place.id && !$0.taken } == true }

    private var canChangeUse: Bool {
        guard place.status == .mine, place.holder?.tenure != .lease, let record = store.engine?.state.cityRecord(placeID: place.id) else { return false }
        return record.ref.kind == .building
    }

    private var rows: [CityCardDetail] {
        var out: [CityCardDetail] = []
        if contest != nil { out.append(.contest) }
        if party { out.append(.party) }
        if sealed { out.append(.sealed) }
        if let shared, !SharedPlaceOption.make(place, city: shared).isEmpty { out.append(.together) }
        if place.place.residents() > 0 && place.status != .free { out.append(.residents) }
        if canChangeUse { out.append(.changeUse) }
        if kind == .home || kind == .building { out.append(.seePlace) }
        if kind == .theirs && records.count > 1 { out.append(.records) }
        if kind == .free { out.append(contentsOf: [.prices, .fits]) }
        if let holder = place.holder, !holder.mine, online?.isSignedIn == true { out.append(.safety) }
        return out
    }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            if details { opened } else { front }
        }
        .navigationDestination(isPresented: $garageShown) { if let homeKey { HomeGarageScenePage(homeKey: homeKey) } }
        .closesOnRetap(of: .build) { garageShown = false }
        .task(id: place.id) {
            details = false
            nearHomes = false
            if case .loaded(let found) = await store.sharedBuildCity(key, cached: true) { shared = found }
            guard let online, online.isSignedIn else { return }
            await CityNeighbours.shared.load(key, service: online.service)
        }
    }

    @ViewBuilder private var front: some View {
        header(title, line)
        if kind != .home && kind != .building {
            let words: String = CityCardWords.factLine(facts)
            if !words.isEmpty { Text(words).mbFace(14, 700).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("city-stats") }
        }
        if let record = records.first, kind == .theirs { banner(record, icon: .trophy) }
        if place.place.starter && place.status != .taken { banner(CityPlaceWords.reserved, icon: .lock).accessibilityIdentifier("city-reserved") }
        if place.status == .mine { CityEmptyNote(placeID: place.id) }
        lines
        if wanted { CitySeekerList(place: place, seekers: store.citySeekers(placeID: place.id)) }
        if nearHomes { CityStaffingCard(placeID: place.id, town: summary.read?.cityName ?? "") }
        if let problem { Text(problem).mbFace(12, 600, MB.loss) }
        buttons
        let rows: [CityCardDetail] = self.rows
        if !rows.isEmpty {
            MBHairline()
            Button {
                MBHaptics.play(.tick)
                details = true
            } label: {
                HStack(spacing: MB.Space.s) {
                    Text("Details").mbFace(15, 800)
                    Text(CityCardDetail.line(rows)).mbFace(12, 500, MB.inkSoft).lineLimit(1)
                    Spacer(minLength: MB.Space.xs)
                    MBIconView(.chevron, size: MB.Icon.s, color: MB.inkSoft)
                }
                .frame(minHeight: MB.Space.touch)
                .contentShape(Rectangle())
            }
            .buttonStyle(MBPressStyle())
            .accessibilityIdentifier("city-details")
        }
    }

    private func header(_ title: String, _ line: String) -> some View {
        HStack(alignment: .top, spacing: MB.Space.m) {
            CityPlaceThumb(place: place, mark: company.flatMap { c in store.engine.flatMap { CityVanTrips.marks($0)[place.id] } })
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(title).mbFace(19, 800, MB.ink, .title).lineLimit(3).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                Text(line).mbFace(13, 500, MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: MB.Space.xs)
            CityMapCross(identifier: "city-place-close", action: close)
        }
    }

    private var title: String {
        let p = place.place
        switch kind {
        case .free: return CityCardWords.offered(p.kind, floorM2: p.floorM2, buying: place.forBuying, address: p.address)
        case .home: return home?.title ?? "Your home, \(p.address)"
        case .building: return "\(p.address), yours"
        case .business: return company?.name ?? "Your business"
        case .rentedOut, .yours: return "Your " + CityCardWords.kind(p.kind, floorM2: p.floorM2).lowercased()
        case .theirs: return place.holder?.company ?? "\(CityCardWords.kind(p.kind, floorM2: p.floorM2)), \(p.address)"
        }
    }

    private var line: String {
        let p = place.place
        let trade: String = (company?.type ?? place.holder?.trade).flatMap { store.engine?.data.catalog[$0]?.name.lowercased() } ?? CityCardWords.kind(p.kind, floorM2: p.floorM2).lowercased()
        switch kind {
        case .free: return CityCardWords.offer(buying: place.forBuying, hard: staffing != nil)
        case .home:
            let cars: [HomeCar] = homeKey.flatMap { key in store.memo(held("cars")) { e in e.parkedCars(in: key) } } ?? []
            return CityCardWords.homeLine(cars: cars.count, outside: cars.filter(\.onDrive).count)
        case .building:
            let area: String = place.zoneName.isEmpty ? p.area.name() : place.zoneName
            guard let read = floorsRead else { return area }
            return "\(area), \(CityCardWords.floors(read.floors)), \(store.buildingMoney(read.monthlyIncome)) a month in rent"
        case .business: return (place.holder?.tenure == .lease ? "Your rented \(trade)" : "Your \(trade)") + ", \(p.address)"
        case .rentedOut: return "\(p.address), yours"
        case .yours: return "\(p.address), " + (place.holder?.tenure == .lease ? "you rent it" : "you own it")
        case .theirs:
            if let offer = place.offer { return (offer.isSale ? "For sale by " : "For rent from ") + offer.landlord }
            let owner: String = place.holder?.name ?? "A player"
            if place.forSaleByPlayer { return "For sale by \(owner)" }
            return "\(owner)\u{2019}s \(trade), \(p.address)"
        }
    }

    private var priceWord: (text: String, tone: Int?) {
        let value: Double? = summary.read.flatMap { read in
            store.memo(held("cheap")) { (e: GameEngine) -> Double? in CityInsight.heat(.prices, places: read.places, money: .greatestFiniteMagnitude)[place.id] } ?? nil
        }
        guard let value else { return ("", nil) }
        let tone: Int = CityMapHeat.tone(value)
        return (["cheap", "usual", "expensive"][tone], tone)
    }

    private var facts: [CityCardFact] {
        let p = place.place
        let money: Currency = summary.currency
        let price = priceWord
        let worth: String = money.compact(Double(place.landValue + place.buildingValue))
        let floor: String = p.floorM2 > 0 ? "\(p.floorM2) m\u{00B2}" : "\(p.landM2) m\u{00B2}"
        let onPlot: String = p.floorM2 > 0 ? "\(CityCardWords.floors(p.floors)), on a \(p.landM2) m\u{00B2} plot" : "of land"
        let fit = CityCardFact(value: "\(place.customerCapacity)", words: "customers fit")
        switch kind {
        case .free:
            let cost = CityCardFact(value: money.compact(Double(place.asked)), words: place.forBuying ? "to buy" : "rent a month", verdict: price.text, tone: price.tone)
            if p.floorM2 == 0 { return [cost, CityCardFact(value: floor, words: "of land")] }
            if place.forBuying { return [cost, CityCardFact(value: floor, words: onPlot)] }
            return [cost, CityCardFact(value: floor, words: p.floors == 1 ? "street floor" : CityCardWords.floors(p.floors)), fit]
        case .home:
            var out = [CityCardFact(value: worth, words: "worth about", verdict: price.text, tone: price.tone), CityCardFact(value: floor, words: onPlot)]
            if let spaces = home?.garageSpaces, spaces > 0 { out.append(CityCardFact(value: spaces == 1 ? "1 car" : "\(spaces) cars", words: "fit in the garage")) }
            return out
        case .building:
            guard let read = floorsRead else { return [] }
            let earning: Int = read.units.filter { $0.holder != nil }.count
            return [CityCardFact(value: store.buildingMoney(read.monthlyIncome), words: "rent to you a month"),
                    CityCardFact(value: "\(read.floorM2 * read.floors) m\u{00B2}", words: CityCardWords.floors(read.floors)),
                    CityCardFact(value: "\(earning) of \(read.units.count)", words: "floors are earning")]
        case .business:
            var out: [CityCardFact] = []
            if place.holder?.tenure == .lease { out.append(CityCardFact(value: money.compact(Double(place.monthlyRent)), words: "rent a month", verdict: price.text, tone: price.tone)) }
            else { out.append(CityCardFact(value: worth, words: "worth about", verdict: price.text, tone: price.tone)) }
            out.append(CityCardFact(value: floor, words: "floor space"))
            out.append(fit)
            return out
        case .rentedOut, .yours:
            return [CityCardFact(value: worth, words: "worth about", verdict: price.text, tone: price.tone), CityCardFact(value: floor, words: p.floorM2 > 0 ? CityCardWords.floors(p.floors) : "of land")]
        case .theirs:
            if place.offer != nil || place.forSaleByPlayer {
                let rent: Bool = place.offer.map { !$0.isSale } ?? false
                return [CityCardFact(value: money.compact(Double(place.asked)), words: rent ? "rent a month" : "the asking price", verdict: price.text, tone: price.tone),
                        CityCardFact(value: worth, words: "worth about"), CityCardFact(value: floor, words: onPlot)]
            }
            return [CityCardFact(value: worth, words: "worth about", verdict: price.text, tone: price.tone), CityCardFact(value: floor, words: onPlot), fit]
        }
    }

    private func banner(_ text: String, icon: MBIcon) -> some View {
        HStack(spacing: MB.Space.s) {
            MBIconView(icon, size: MB.Icon.m, color: MB.caution)
            Text(text).mbFace(13, 700).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(MB.Space.m)
        .background(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).fill(CityMapGlass.gold.opacity(0.18)))
        .accessibilityElement(children: .combine)
    }

    private var reasons: [CityReason] {
        if let staffing { return CityCardWords.staffing(minutes: staffing.minutes, askPercent: staffing.askPercent, hasStop: staffing.hasStop) }
        if kind == .building, let read = floorsRead {
            var out: [CityReason] = []
            let room: Int = read.rebuild.last.map { $0.floors - read.floors } ?? 0
            if room > 0 { out.append(CityReason(good: true, text: room == 1 ? "Room for 1 more floor" : "Room for \(room) more floors")) }
            for empty in read.units.filter({ $0.holder == nil }).prefix(2) {
                out.append(CityReason(good: false, text: empty.emptyWeeks.map { "\(OwnBuildingWords.floor(empty.level)) has been empty \($0 * 7) days" } ?? "\(OwnBuildingWords.floor(empty.level)) is empty"))
            }
            return out
        }
        return summary.read.map { Array(store.cityWhy($0, placeID: place.id).prefix(3)) } ?? []
    }

    @ViewBuilder private var lines: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let noise, kind != .building {
                reason(.close, MB.loss, "It is loud. Homes next door are worth " + Figures.percentPoints(Double(noise.homeDropPercent), decimals: 0) + " less")
                if noise.filterPercent > 0 { reason(.filter, MB.gain, "A filter would take away " + Figures.percentPoints(Double(noise.filterPercent), decimals: 0) + " of the noise and smoke") }
            } else if kind != .home {
                ForEach(Array(reasons.enumerated()), id: \.offset) { (_: Int, one: CityReason) in
                    reason(one.good ? .check : .close, one.good ? MB.gain : MB.loss, one.text)
                }
            }
        }
        .accessibilityIdentifier("city-reasons")
    }

    private func reason(_ icon: MBIcon, _ tint: Color, _ text: String) -> some View {
        VStack(spacing: 0) {
            MBHairline()
            HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                MBIconView(icon, size: MB.Icon.s, color: tint)
                Text(text).mbFace(14, 600).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(.vertical, MB.Space.s)
        }
        .accessibilityElement(children: .combine)
    }

    private func open() {
        store.push(.cityPlace(countryCode: key.countryCode, cityID: key.cityID, placeID: place.id))
    }

    @ViewBuilder private var buttons: some View {
        HStack(spacing: MB.Space.s) {
            if let request = store.cityListingRequest(place) {
                if place.status == .mine { second("See the place", "city-see", open) }
                main("See it in AirStay", "city-offer-open") { store.openApp(.airStay, request: request) }
            } else {
                switch kind {
                case .home:
                    second("Garage", "city-garage") { garageShown = true }
                    main("Go inside", "city-home-inside") { if let homeKey { store.openHouse(homeKey) } }
                case .building:
                    main("Open the building", "city-open-building") { store.push(.ownBuilding(place.id, .floors)) }
                case .free where staffing != nil:
                    second("Places near homes", "city-near-homes-open") { nearHomes.toggle() }
                    main("See the place", "city-see", open)
                case .free:
                    main(CityPlaceWords.cardButton(place.place.kind, free: true, residents: place.place.residents()), "city-see", open)
                case .theirs:
                    FriendHomeDoor(placeID: place.id, pale: true)
                    if rival != nil { second(asking ? "Asking" : "Ask for a contest", "city-contest-ask", ask) }
                    main("See the place", "city-see", open)
                case .business, .rentedOut, .yours:
                    if noise != nil { second("Price of a filter", "city-filter") { store.push(.cityMeasures(placeID: place.id)) } }
                    main("See the place", "city-see", open)
                }
            }
        }
    }

    private func main(_ title: String, _ identifier: String, _ action: @escaping () -> Void) -> some View {
        CityMapWideButton(title: title, identifier: identifier, action: action)
    }

    private func second(_ title: String, _ identifier: String, _ action: @escaping () -> Void) -> some View {
        CityMapWideButton(title: title, main: false, pale: true, identifier: identifier, action: action)
    }

    private func ask() {
        guard let online, let mine = rival, !asking else { return }
        asking = true
        Task {
            do {
                let made = try await online.service.cityContestAsk(mine: mine, theirs: place.id)
                _ = await CityNeighbours.shared.loadContests(service: online.service)
                problem = nil
                store.push(.cityLife(.contest(id: made.id)))
            } catch {
                problem = CityNeighbourWords.refusal(error)
            }
            asking = false
        }
    }

    @ViewBuilder private var opened: some View {
        header("Details, \(title)", "Only what is going on right now")
        CityMapCardFit(most: 0.4) {
            VStack(spacing: 0) {
                ForEach(rows) { (row: CityCardDetail) in detail(row) }
            }
        }
        CityMapWideButton(title: "Back", main: false, identifier: "city-details-back") { details = false }
    }

    @ViewBuilder private func detail(_ row: CityCardDetail) -> some View {
        switch row {
        case .contest:
            if let contest {
                let gap: Int = contest.myGuests - contest.theirGuests
                detailRow("Your contest with \(contest.them ?? "a neighbour")", gap == 0 ? "You are level." : gap > 0 ? "You lead by \(gap) guests." : "You are \(-gap) guests behind.", row) {
                    store.push(.cityLife(.contest(id: contest.id)))
                }
            }
        case .askContest: detailRow("Ask for a contest", "Against your own shop", row, ask)
        case .party: detailRow("Opening party", "Happening now", row) { store.push(.cityLife(.party(key, placeID: place.id))) }
        case .sealed: detailRow("Sealed bids", "Open for this place", row) { store.push(.cityLife(.sealed(key, placeID: place.id))) }
        case .together:
            SharedPlacePanel(key: key, place: place, currency: summary.currency, close: close) { EmptyView() }
        case .residents: detailRow("Who lives here", CityPlaceWords.homes(residents: place.place.residents()), row) { store.push(.cityResidents(placeID: place.id)) }
        case .changeUse: detailRow("Change use", "Turn it into something else", row) { store.push(.cityLife(.useChange(key, placeID: place.id))) }
        case .seePlace: detailRow("See the place", place.place.address, row, open)
        case .records: detailRow("Records", records.dropFirst().joined(separator: " "), row, open)
        case .prices: detailRow("Prices nearby", "What others pay here", row, open)
        case .fits: detailRow("What fits here", "Which businesses can use it", row, open)
        case .safety:
            if let holder = place.holder { AuthorSafetyButton(author: ContentAuthor(kind: .place, ref: place.id, name: holder.name)) }
        }
    }

    private func detailRow(_ title: String, _ line: String, _ row: CityCardDetail, _ action: @escaping () -> Void) -> some View {
        VStack(spacing: 0) {
            MBHairline()
            Button {
                MBHaptics.play(.tick)
                action()
            } label: {
                HStack(spacing: MB.Space.s) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(title).mbFace(15, 800).lineLimit(2)
                        Text(line).mbFace(12, 500, MB.inkSoft).lineLimit(3)
                    }
                    Spacer(minLength: MB.Space.s)
                    MBIconView(.chevron, size: MB.Icon.s, color: MB.inkSoft)
                }
                .padding(.vertical, MB.Space.s)
                .frame(minHeight: MB.Space.touch)
                .contentShape(Rectangle())
            }
            .buttonStyle(MBPressStyle())
            .accessibilityIdentifier(identifier(row))
        }
    }

    private func identifier(_ row: CityCardDetail) -> String {
        switch row {
        case .party: return "city-party-open"
        case .sealed: return "city-sealed-open"
        case .residents: return "city-residents"
        case .changeUse: return "city-use-open"
        case .seePlace: return "city-see"
        default: return "city-detail-" + row.rawValue
        }
    }
}
