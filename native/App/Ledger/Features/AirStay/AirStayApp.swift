import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

enum StayPhotos {
    static func name(category: PlaceMarket.Category, slot: Int) -> String {
        let n: Int = ((slot % 3) + 3) % 3 + 1
        switch category {
        case .offices: return "airstay-office-\(n)"
        case .shops: return "airstay-shop-\(n)"
        case .retail: return "airstay-store-\(n)"
        }
    }

    private static func kind(placeKind: String, category: PlaceMarket.Category) -> String {
        switch placeKind {
        case "office", "industrial", "warehouse", "clinic", "kitchen", "gym", "hotel", "yard": return placeKind
        case "retail", "shop": return "shop"
        default: return category == .offices ? "office" : "shop"
        }
    }

    private static func variant(_ seed: String, street: StayStreet) -> Int {
        let lane: Int
        switch street {
        case .busy: lane = 0
        case .normal: lane = 1
        case .quiet: lane = 2
        }
        return 1 + Int(ArtLibrary.stableHash(seed) % 4) * 3 + lane
    }

    private static func resolve(key: String, fallback: ArtSource?) -> ArtSource? {
        ArtLibrary.premisesSource(key) ?? fallback
    }

    static func source(_ o: PlaceMarket.Offer) -> ArtSource? {
        let street: StayStreet = StayStreet(location: o.listing.location)
        let key: String = ArtLibrary.premisesKey(kind: kind(placeKind: o.placeKind, category: o.category), squareMetres: o.listing.squareMetres, variant: variant(o.id, street: street))
        let items: String = ArtLibrary.itemKey(group: "premises", familyKey: o.placeKind, seed: o.id + "#" + String(o.photoSlot)) ?? ""
        return resolve(key: key, fallback: ArtLibrary.cellSource(.items, items) ?? ArtAsset.source(name(category: o.category, slot: o.photoSlot)))
    }

    static func source(_ r: PlaceMarket.Rented) -> ArtSource? {
        let key: String = ArtLibrary.premisesKey(kind: kind(placeKind: "", category: r.category), squareMetres: r.squareMetres, variant: variant(String(r.companyID) + r.placeName, street: .normal))
        return resolve(key: key, fallback: ArtAsset.source(name(category: r.category, slot: r.photoSlot)))
    }
}

enum StayStreet: Equatable, Sendable {
    case busy, normal, quiet

    init(location: Double) {
        if location > 1.03 { self = .busy } else if location < 0.97 { self = .quiet } else { self = .normal }
    }

    var phrase: String {
        switch self {
        case .busy: return "busy street"
        case .normal: return "some people walking by"
        case .quiet: return "quiet street"
        }
    }

    var word: String {
        switch self {
        case .busy: return "Busy"
        case .normal: return "Normal"
        case .quiet: return "Quiet"
        }
    }
}

struct StayCard: Equatable, Identifiable, Sendable {
    var id: String
    var title: String
    var line: String
    var amount: Double
    var isSale: Bool
    var currency: Currency
    var photo: ArtSource?
    var fits: String?
    var reason: String? = nil
    var tag: String? = nil
    var priceWord: String? = nil
}

enum StayWords {
    static func needsCompany(type: String, city: String) -> String {
        let plain: String = (type.components(separatedBy: "/").first ?? type).trimmingCharacters(in: .whitespaces).lowercased()
        let article: String = "aeiou".contains(plain.prefix(1)) ? "an" : "a"
        return "This is \(article) \(plain) in \(city). None of your companies can use it."
    }

    static func shortDay(_ day: Int) -> String {
        let date = GameCalendar.date(week: day / 7, dayOffset: day % 7)
        return "\(date.day) \(GameCalendar.monthNames[date.month])"
    }

    static func monthYear(_ day: Int) -> String { GameCalendar.monthString(week: day / 7) }

    static func leaseLabel(ends: Bool) -> String { ends ? "Lease ends" : "Lease renews" }

    static func rentHeadline(_ count: Int, company: String? = nil) -> String {
        let places: String = count == 1 ? "1 place" : "\(count) places"
        if let company { return places + " for " + company }
        return places + " to rent"
    }

    static func fitting(count: Int, fitting: Int) -> String {
        if fitting == 0 { return count == 1 ? "It does not fit you yet." : "None fits you yet." }
        if count == 1 { return "It fits you." }
        return fitting == 1 ? "1 fits you." : "\(fitting) fit you."
    }

    static func rentLine(cities: [String], from: String?) -> String {
        var line: String = ""
        if cities.count == 1 { line = "In " + cities[0] }
        else if cities.count == 2 { line = "In " + cities[0] + " and " + cities[1] }
        else if cities.count > 2 { line = "In \(cities.count) cities" }
        guard let from else { return line.isEmpty ? "" : line + "." }
        return (line.isEmpty ? "From " : line + ", from ") + from + " a month."
    }

    static func cardLine(kind: StayKind, squareMetres: Double, city: String, street: StayStreet) -> String {
        let road: String
        switch street {
        case .busy: road = "busy street"
        case .normal: road = "normal street"
        case .quiet: road = "quiet street"
        }
        return "\(kind.one.capitalized) in \(city), \(Int(squareMetres)) m\u{00B2}, \(road)"
    }

    static func apart(_ cards: [StayCard]) -> [StayCard] {
        var out: [StayCard] = cards
        for i in out.indices.dropFirst() where out[i].photo != nil && out[i].photo == out[i - 1].photo {
            if let j = out.indices.dropFirst(i + 1).first(where: { (j: Int) -> Bool in out[j].photo != out[i - 1].photo && (out[j].fits == nil) == (out[i].fits == nil) && out[j].isSale == out[i].isSale }) {
                out.swapAt(i, j)
            }
        }
        return out
    }

    static func placeLine(kind: String, building: String, squareMetres: Double, desks: Int?, street: StayStreet, city: String?) -> String {
        var parts: [String] = [kind == "shop" || kind == "retail" ? "Shop" : building, "\(Int(squareMetres)) m\u{00B2}"]
        if let desks { parts.append(desks == 1 ? "1 desk" : "\(desks) desks") }
        parts.append(street.phrase)
        if let city { parts.append(city) }
        return parts.joined(separator: ", ")
    }

    static func results(count: Int, cities: [String], lowestRent: (amount: Double, currency: Currency)?) -> String {
        var parts: [String] = [count == 1 ? "1 place" : "\(count) places"]
        if !cities.isEmpty { parts.append(cities.prefix(3).joined(separator: ", ") + (cities.count > 3 ? " and more" : "")) }
        if let low = lowestRent { parts.append("from " + low.currency.amount(low.amount) + " a month") }
        return parts.joined(separator: " \u{00B7} ")
    }

    static func shortOf(name: String, amount: String) -> String { "\(name) needs \(amount) more" }

    static func fittingFirst(_ cards: [StayCard]) -> [StayCard] {
        cards.filter { (c: StayCard) -> Bool in c.fits != nil } + cards.filter { (c: StayCard) -> Bool in c.fits == nil }
    }
    static func priceUnit(sale: Bool) -> String { sale ? "to buy" : "a month" }

    static func searchHint(cities: [String]) -> String {
        guard let first = cities.first else { return "City, street or type of place" }
        return cities.count == 1 ? first + ", any size, any rent" : first + " and \(cities.count - 1) more"
    }

    static func places(rented: Int, owned: Int, home: Int) -> String {
        var parts: [String] = [rented == 1 ? "1 place rented" : "\(rented) places rented"]
        if owned > 0 { parts.append("\(owned) owned") }
        if home > 0 { parts.append("\(home) working from home") }
        return parts.joined(separator: ", ")
    }

    static func lease(noticeGiven: Bool, endsInDays: Int?, missed: Int, nextRentInDays: Int, months: Int) -> String {
        if noticeGiven, let ends = endsInDays { return "Notice given, ends in \(Figures.counted(ends, "day", "days"))." }
        if missed > 0 { return "\(missed) missed \(missed == 1 ? "payment" : "payments")." }
        return "Next rent in \(Figures.counted(nextRentInDays, "day", "days")). Term \(TradeWords.months(months))."
    }
}

enum RentPlaceWords {
    static func headline(count: Int, fitting: Int) -> String {
        if count == 1 { return fitting == 1 ? "1 place, and it fits you." : "1 place, it does not fit you yet." }
        return fitting == 0 ? "\(count) places, none fits you yet." : "\(count) places, \(fitting) \(fitting == 1 ? "fits" : "fit") you."
    }
}

struct StayLine: Equatable, Identifiable, Sendable {
    var id: String
    var name: String
    var amount: Double
}

struct StayFigure: Equatable, Identifiable, Sendable {
    var id: String
    var label: String
    var value: String
}

enum StayKind: String, CaseIterable, Sendable {
    case shops = "Shops", offices = "Offices", kitchens = "Kitchens", storage = "Storage", hotels = "Hotels", homes = "Homes"

    static func of(_ placeKind: String) -> StayKind {
        switch placeKind {
        case "office", "clinic": return .offices
        case "kitchen": return .kitchens
        case "industrial", "warehouse", "yard": return .storage
        case "hotel": return .hotels
        default: return .shops
        }
    }

    var one: String {
        switch self {
        case .shops: return "shop"
        case .offices: return "office"
        case .kitchens: return "kitchen"
        case .storage: return "storage"
        case .hotels: return "hotel"
        case .homes: return "home"
        }
    }

    var icon: MBIcon {
        switch self {
        case .shops: return .storefront
        case .offices: return .laptop
        case .kitchens: return .flame
        case .storage: return .truck
        case .hotels: return .bed
        case .homes: return .home
        }
    }
}

struct AirStayDirectory: ScreenSummary {
    struct Row: Equatable, Sendable {
        var card: StayCard
        var kind: StayKind
        var city: String
        var hay: String
        var fromCity: Bool = false
    }

    struct Owner: Equatable, Sendable, Identifiable {
        var id: Int
        var name: String
    }

    var rows: [Row]
    var nothingListed: Bool
    var focusName: String?
    var companies: [Owner] = []
    var rented: Int = 0

    static func make(_ e: GameEngine, focus: Int, towns: [String: CityTownState] = [:]) -> AirStayDirectory {
        let all: [PlaceMarket.Offer] = e.placeDirectory(towns: towns)
        let visible: [PlaceMarket.Offer] = focus == 0 ? all : all.filter { (o: PlaceMarket.Offer) -> Bool in
            e.placeCandidates(for: o).contains { (c: PlaceMarket.Candidate) -> Bool in c.companyID == focus }
        }
        let manyCities: Bool = Set(visible.map { (o: PlaceMarket.Offer) -> String in o.cityName }).count > 1
        func perMetre(_ o: PlaceMarket.Offer) -> Double { o.listing.squareMetres > 0 ? o.price / o.listing.squareMetres : 0 }
        var market: [String: [Double]] = [:]
        for o in all where !o.isSale { market[o.cityName + "." + o.category.rawValue, default: []].append(perMetre(o)) }
        var kinds: Set<String> = []
        var owners: [Owner] = []
        for o in all where kinds.insert(o.placeKind).inserted {
            for c in e.placeCandidates(for: o) where !owners.contains(where: { $0.id == c.companyID }) { owners.append(Owner(id: c.companyID, name: c.name)) }
        }
        let rows: [Row] = visible.map { (o: PlaceMarket.Offer) -> Row in
            var card: StayCard = AirStayExploreSummary.card(e, o, focus: focus, showsCity: manyCities)
            if !o.isSale { card.priceWord = PlaceMarket.priceWord(perMetre: perMetre(o), among: market[o.cityName + "." + o.category.rawValue] ?? []) }
            return Row(card: card, kind: StayKind.of(o.placeKind), city: o.cityName,
                hay: (o.title + " " + o.listing.name + " " + o.cityName + " " + o.buildingType + " " + o.listing.landlord).lowercased(), fromCity: o.fromCity)
        }
        return AirStayDirectory(rows: rows, nothingListed: all.isEmpty, focusName: focus == 0 ? nil : e.state.company(focus)?.name,
                                companies: owners.sorted { $0.id < $1.id }, rented: e.rentedPlaces().filter { (r: PlaceMarket.Rented) -> Bool in !r.atHome }.count)
    }
}

struct AirStayExploreSummary: ScreenSummary {
    var offers: [StayCard]
    var chosen: StayKind?
    var resultsLine: String
    var emptyText: String
    var focusName: String?
    var cities: [String] = []
    var headline: String = ""
    var subline: String = ""
    var shownCount: Int = 0
    var rentCount: Int = 0

    static func make(_ e: GameEngine, category: StayKind?, query: String, focus: Int, towns: [String: CityTownState] = [:]) -> AirStayExploreSummary {
        make(AirStayDirectory.make(e, focus: focus, towns: towns), category: category, query: query)
    }

    static func make(_ directory: AirStayDirectory, category: StayKind?, query: String, city: String? = nil, fromCity: Bool = false) -> AirStayExploreSummary {
        let q: String = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let shown: [AirStayDirectory.Row] = directory.rows.filter { (r: AirStayDirectory.Row) -> Bool in
            if let category, r.kind != category { return false }
            if let city, r.city != city { return false }
            if fromCity && !r.fromCity { return false }
            if q.isEmpty { return true }
            return r.hay.contains(q)
        }
        let cards: [StayCard] = shown.map { (r: AirStayDirectory.Row) -> StayCard in r.card }
        let cities: [String] = Array(Set(shown.map { (r: AirStayDirectory.Row) -> String in r.city })).sorted()
        let rents: [StayCard] = cards.filter { (c: StayCard) -> Bool in !c.isSale }
        let low: StayCard? = rents.min(by: { (a: StayCard, b: StayCard) -> Bool in a.amount < b.amount })
        let line: String = StayWords.results(count: shown.count, cities: cities, lowestRent: low.map { (c: StayCard) -> (amount: Double, currency: Currency) in (c.amount, c.currency) })
        let empty: String = directory.rows.isEmpty && directory.nothingListed
            ? "No places are for rent right now. Players list buildings all the time."
            : "Nothing matches. Try another group or search."
        let forSale: [StayCard] = cards.filter { (c: StayCard) -> Bool in c.isSale }
        return AirStayExploreSummary(offers: StayWords.apart(StayWords.fittingFirst(rents) + forSale), chosen: category, resultsLine: line,
                                     emptyText: empty, focusName: directory.focusName,
                                     cities: Array(Set(directory.rows.map { (r: AirStayDirectory.Row) -> String in r.city })).sorted(),
                                      headline: directory.focusName == nil ? RentPlaceWords.headline(count: rents.count, fitting: rents.filter { (c: StayCard) -> Bool in c.fits != nil }.count) : StayWords.rentHeadline(rents.count, company: directory.focusName),
                                     subline: StayWords.rentLine(cities: cities, from: low.map { (c: StayCard) -> String in c.currency.amount(c.amount) }),
                                     shownCount: shown.count, rentCount: rents.count)
    }

    fileprivate static func card(_ e: GameEngine, _ o: PlaceMarket.Offer, focus: Int, showsCity: Bool) -> StayCard {
        let all: [PlaceMarket.Candidate] = e.placeCandidates(for: o)
        let refusal: String? = e.offerRefusal(o)
        let able: [PlaceMarket.Candidate] = refusal != nil ? [] : all.filter { (c: PlaceMarket.Candidate) -> Bool in o.isSale ? c.canBuy : c.canRent }
        let fits: PlaceMarket.Candidate? = able.first { (c: PlaceMarket.Candidate) -> Bool in c.companyID == focus } ?? able.first
        let cur: Currency = e.state.company(o.originCompanyID).map { (co: Company) -> Currency in e.currency(for: co) } ?? e.homeCurrency
        let rent: Double = o.fromCity ? o.price : (e.premisesTerms(companyID: o.originCompanyID, listing: o.listing)?.monthlyRent ?? o.price)
        let line: String = StayWords.cardLine(kind: StayKind.of(o.placeKind), squareMetres: o.listing.squareMetres, city: o.cityName,
                                              street: StayStreet(location: o.listing.location))
        return StayCard(id: o.id, title: o.title, line: line, amount: o.isSale ? o.price : rent, isSale: o.isSale,
                        currency: cur, photo: StayPhotos.source(o), fits: fits.map { (c: PlaceMarket.Candidate) -> String in "Fits " + c.name },
                        reason: fits == nil ? refusal ?? reason(o, all, cur) : nil,
                        tag: o.isSale ? "For sale" : "Empty " + StayKind.of(o.placeKind).one)
    }

    private static func reason(_ o: PlaceMarket.Offer, _ all: [PlaceMarket.Candidate], _ cur: Currency) -> String {
        guard let first = all.first else { return StayWords.needsCompany(type: o.buildingType, city: o.cityName) }
        let up: Double = o.isSale ? first.upfrontBuy : first.upfrontRent
        return StayWords.shortOf(name: first.name, amount: cur.compact(max(0, up - first.cash)))
    }
}

struct AirStayListingSummary: ScreenSummary {
    var currency: Currency
    var available = true
    var id = ""
    var title = ""
    var subtitle = ""
    var figures: [StayFigure] = []
    var isSale = false
    var sellerContract = false
    var lines: [StayLine] = []
    var upfront: Double = 0
    var monthly: Double = 0
    var rentCaption = ""
    var saleCaption = ""
    var ownSpaceNote: String?
    var offersAnother = false
    var another = false
    var about = ""
    var payers: [BrandPayer] = []
    var payerID = 0
    var blockedReason: String?
    var photo: ArtSource?
    var dateText = ""

    var cityID = ""
    var countryCode = ""
    var cityPlaceID = ""
    var rentAsked: Double = 0

    static func make(_ e: GameEngine, offerID: String, payerID: Int, focus: Int, another wanted: Bool = false, towns: [String: CityTownState] = [:]) -> AirStayListingSummary {
        guard let o = e.placeOffer(id: offerID, towns: towns) else {
            return AirStayListingSummary(currency: e.homeCurrency, available: false)
        }
        let cur: Currency = e.state.company(o.originCompanyID).map { (co: Company) -> Currency in e.currency(for: co) } ?? e.homeCurrency
        let buy: Bool = o.isSale
        let desks: Int? = e.officeCapacity(forListing: o.listing, companyID: o.originCompanyID)
        var figures: [StayFigure] = [StayFigure(id: "price", label: buy ? "Price" : "Rent a month", value: cur.compact(o.price)),
                                     StayFigure(id: "area", label: "Size", value: "\(Int(o.listing.squareMetres)) m\u{00B2}")]
        if let desks { figures.append(StayFigure(id: "desks", label: "Desks", value: "\(desks)")) }
        figures.append(StayFigure(id: "trade", label: "Passing trade", value: StayStreet(location: o.listing.location).word))
        let extra: [PlaceMarket.Candidate] = e.canOpenLocations ? e.placeCandidates(for: o, another: true) : []
        let moving: [PlaceMarket.Candidate] = e.placeCandidates(for: o)
        let keeps: Bool = o.fromCity && moving.contains { (c: PlaceMarket.Candidate) -> Bool in e.state.premises(ofBusiness: c.companyID).hasPlace }
        let another: Bool = wanted && (!extra.isEmpty || keeps)
        let cands: [PlaceMarket.Candidate] = another && !extra.isEmpty ? extra : moving
        let ok: [PlaceMarket.Candidate] = cands.filter { (c: PlaceMarket.Candidate) -> Bool in buy ? c.canBuy : c.canRent }
        let preferred: PlaceMarket.Candidate? = ok.first { (c: PlaceMarket.Candidate) -> Bool in c.companyID == focus } ?? ok.first ?? cands.first
        let chosenID: Int = cands.contains { (c: PlaceMarket.Candidate) -> Bool in c.companyID == payerID } ? payerID : (preferred?.companyID ?? 0)
        let shared: Bool = o.fromCity && towns[o.countryCode + "." + o.cityID] != nil
        let payers: [BrandPayer] = cands.map { (c: PlaceMarket.Candidate) -> BrandPayer in
            let up: Double = shared ? o.price * 4 : buy ? c.upfrontBuy : c.upfrontRent
            let can: Bool = shared ? c.cash >= o.price * 4 : buy ? c.canBuy : c.canRent
            let pc: Currency = e.state.company(c.companyID).map { (co: Company) -> Currency in e.currency(for: co) } ?? cur
            return BrandPayer(id: c.companyID, name: c.name, cash: c.cash, after: c.cash - up, currencyCode: pc.country.currencyCode,
                              shortBy: can ? 0 : max(0, up - c.cash))
        }
        let chosen: PlaceMarket.Candidate? = cands.first { (c: PlaceMarket.Candidate) -> Bool in c.companyID == chosenID }
        let lines: [StayLine] = signingLines(o, upfront: chosen?.upfrontRent, shared: shared, another: another, fitOut: another && !o.fromCity ? (chosen.map { (c: PlaceMarket.Candidate) -> Double in (buy ? c.upfrontBuy : c.upfrontRent) - o.price } ?? 0) : 0)
        let listed: Double = lines.reduce(0) { (s: Double, l: StayLine) -> Double in s + l.amount }
        let upfront: Double = shared ? listed : chosen.map { (c: PlaceMarket.Candidate) -> Double in buy ? c.upfrontBuy : c.upfrontRent } ?? listed
        var blocked: String?
        if let p = payers.first(where: { (x: BrandPayer) -> Bool in x.id == chosenID }), p.shortBy > 0 {
            blocked = "\(p.name) needs " + cur.compact(p.shortBy) + " more"
        }
        if cands.isEmpty { blocked = StayWords.needsCompany(type: o.buildingType, city: o.cityName) }
        if let refusal = e.offerRefusal(o) { blocked = refusal }
        let rent: Double = buy ? 0 : o.price
        var own: String?
        if let f = e.freeSpaceInYourBuildings(cityID: o.cityID, squareMetres: o.listing.squareMetres).first {
            let free: String = "\(f.name) has \(Int(f.freeSquareMetres)) m\u{00B2} free."
            own = LaterFeatures.offers(.franchise) ? free + " A franchise unit can start there, and the rent stays in your group." : free
        }
        let note: String = e.data.catalog.tables.premises[o.placeKind]?.note ?? ""
        let seller: String = o.fromCity ? "" : " Offered by another player."
        let cityRule: String = o.fromCity ? " Rent is paid when your game reaches month end. Left unused for 30 real days, the place goes back to the city." : ""
        let about: String = (note.isEmpty ? "Central places cost more and draw more passing trade; quiet ones are cheap." : note) + seller + cityRule
        return AirStayListingSummary(currency: cur, available: true, id: o.id, title: o.title,
                                     subtitle: "\(o.buildingType) in \(o.cityName) \u{00B7} \(o.listing.landlord)", figures: figures, isSale: buy,
                                     sellerContract: o.contractAvailable && !another,
                                     lines: lines, upfront: upfront, monthly: buy ? 0 : rent,
                                     rentCaption: "Then " + cur.compact(rent) + " a month",
                                     saleCaption: "One payment from your account", ownSpaceNote: own, offersAnother: !extra.isEmpty || keeps, another: another, about: about, payers: payers,
                                     payerID: chosenID, blockedReason: blocked,
                                     photo: StayPhotos.source(o),
                                     dateText: BrandMoney.dateText(week: e.state.week, day: 0),
                                     cityID: o.cityID, countryCode: o.countryCode, cityPlaceID: o.cityPlaceID, rentAsked: o.price)
    }

    private static func signingLines(_ o: PlaceMarket.Offer, upfront: Double?, shared: Bool, another: Bool, fitOut: Double) -> [StayLine] {
        if another && !o.fromCity {
            return [StayLine(id: "rent", name: o.isSale ? "Purchase price" : "First month's rent, paid when you sign", amount: o.price), StayLine(id: "fit", name: "Fit-out", amount: fitOut)]
        }
        if o.isSale { return [StayLine(id: "price", name: "Purchase price", amount: o.price)] }
        let first = StayLine(id: "rent", name: "First month's rent, paid when you sign", amount: o.price)
        if !o.fromCity { return [first] }
        let deposit: Double = o.price * 3
        var lines: [StayLine] = [StayLine(id: "deposit", name: "Deposit, three months' rent", amount: deposit)]
        if shared { return lines + [first] }
        if let upfront, upfront > deposit + 0.5 { lines.append(StayLine(id: "fit", name: "Fit-out", amount: upfront - deposit)) }
        return lines
    }
}

struct StayRented: Equatable, Identifiable, Sendable {
    var id: Int
    var company: String
    var place: String
    var line: String
    var statusText: String
    var statusState: MBStatusPill.State
    var rent: Double
    var showsRent: Bool
    var currency: Currency
    var photo: ArtSource?
    var owned: Bool
    var atHome: Bool
    var nextPayment: String
    var leaseLabel: String
    var leaseDate: String
    var canMove: Bool
    var canGoHome: Bool
}

struct AirStayRentedSummary: ScreenSummary {
    var monthly: Double
    var currency: Currency
    var placesLine: String
    var rows: [StayRented]

    static func make(_ e: GameEngine) -> AirStayRentedSummary {
        let list: [PlaceMarket.Rented] = e.rentedPlaces()
        let monthly: Double = list.filter { (r: PlaceMarket.Rented) -> Bool in !r.atHome && !r.owned }.reduce(0) { (s: Double, r: PlaceMarket.Rented) -> Double in s + r.monthlyRent }
        let line: String = StayWords.places(rented: list.filter { (r: PlaceMarket.Rented) -> Bool in !r.atHome && !r.owned }.count,
                                            owned: list.filter { (r: PlaceMarket.Rented) -> Bool in !r.atHome && r.owned }.count,
                                            home: list.filter { (r: PlaceMarket.Rented) -> Bool in r.atHome }.count)
        let rows: [StayRented] = list.map { (r: PlaceMarket.Rented) -> StayRented in
            let cur: Currency = e.state.company(r.companyID).map { (co: Company) -> Currency in e.currency(for: co) } ?? e.homeCurrency
            let state: MBStatusPill.State = r.owned ? .ok : (r.atHome ? .closed : .live)
            let text: String = r.owned ? "Owned" : (r.atHome ? "At home" : "Rented")
            let lease = PremisesLease.lease(e.state, businessID: r.companyID)
            return StayRented(id: r.companyID, company: r.companyName, place: r.atHome ? "Working from home" : r.placeName,
                              line: r.atHome ? r.companyName : "\(r.companyName), \(Int(r.squareMetres)) m\u{00B2}, \(r.cityName)",
                              statusText: text, statusState: state, rent: r.monthlyRent, showsRent: !r.atHome && !r.owned, currency: cur,
                              photo: r.atHome ? nil : StayPhotos.source(r), owned: r.owned, atHome: r.atHome,
                              nextPayment: Payday.nextRentDay(e.state, companyID: r.companyID).map { (d: Int) -> String in StayWords.shortDay(d) } ?? "",
                              leaseLabel: StayWords.leaseLabel(ends: lease?.endsOnDay != nil),
                              leaseDate: lease.map { StayWords.monthYear($0.endsOnDay ?? $0.termEndDay) } ?? "",
                              canMove: !r.atHome && !r.owned && !e.placeTargets(from: r.companyID).isEmpty,
                              canGoHome: !r.atHome && r.isHomeTrade)
        }
        return AirStayRentedSummary(monthly: monthly, currency: e.homeCurrency, placesLine: line, rows: rows)
    }
}

struct StayMoveTarget: Equatable, Identifiable, Sendable {
    var id: Int
    var name: String
    var upfrontRent: Double
    var monthlyRent: Double
    var canRent: Bool
    var currency: Currency
}

struct AirStayMoveSummary: ScreenSummary {
    var fromID: Int
    var fromName: String
    var targets: [StayMoveTarget]
    var payers: [BrandPayer]
    var defaultID: Int

    static func make(_ e: GameEngine, from: Int) -> AirStayMoveSummary {
        let cands: [PlaceMarket.Candidate] = e.placeTargets(from: from)
        let targets: [StayMoveTarget] = cands.map { (c: PlaceMarket.Candidate) -> StayMoveTarget in
            let cur: Currency = e.state.company(c.companyID).map { (co: Company) -> Currency in e.currency(for: co) } ?? e.homeCurrency
            return StayMoveTarget(id: c.companyID, name: c.name, upfrontRent: c.upfrontRent, monthlyRent: c.monthlyRent, canRent: c.canRent, currency: cur)
        }
        let payers: [BrandPayer] = cands.map { (c: PlaceMarket.Candidate) -> BrandPayer in
            let cur: Currency = e.state.company(c.companyID).map { (co: Company) -> Currency in e.currency(for: co) } ?? e.homeCurrency
            return BrandPayer(id: c.companyID, name: c.name, cash: c.cash, after: c.cash - c.upfrontRent, currencyCode: cur.country.currencyCode,
                              shortBy: c.canRent ? 0 : max(0, c.upfrontRent - c.cash))
        }
        let first: Int = (cands.first { (c: PlaceMarket.Candidate) -> Bool in c.canRent } ?? cands.first)?.companyID ?? 0
        return AirStayMoveSummary(fromID: from, fromName: e.state.company(from)?.name ?? "this company", targets: targets, payers: payers, defaultID: first)
    }
}

enum StayBar {
    static func hidden(_ was: Bool, from old: CGFloat, to new: CGFloat) -> Bool {
        if new <= 0 { return false }
        if new > old + 3 { return true }
        if new < old - 3 { return false }
        return was
    }
}

struct AirStayApp: View {
    @Environment(GameStore.self) var store
    @State private var searching = false
    @State private var city: String?
    @State private var fromCity = false
    @Environment(OnlineSession.self) private var online

    @State private var homeRentals: [HomeRentRow] = []
    @State private var rentalsFailure: String?
    @State private var openedRental: String?

    private enum StayTab: String, CaseIterable, Hashable { case explore = "Explore", rented = "Rented", lettings = "Let out" }
    private struct StayPick: Identifiable, Hashable { let id: Int }

    @State private var opened: String?
    @State private var deal: ContractPurchase?
    @DayKept("airStay") private var tab: StayTab = .explore
    @State private var category: StayKind?
    @State private var query = ""
    @State private var focusCompany = 0
    @State private var focusLetting = 0
    @State private var payerID = 0
    @State private var another = false
    @State private var moving: StayPick?
    @State private var acting: StayPick?
    @State private var letting: StayLettingPick?
    @State private var afterSheet: (() -> Void)?
    @State private var pending: PendingAction?
    @State private var landing = false
    @State private var taken: String?

    private let single: String?

    init(single: String? = nil) { self.single = single }

    var body: some View {
        if let single {
            alone(single)
        } else {
            browser
        }
    }

    private func alone(_ id: String) -> some View {
        listingScreen(id)
            .mbConfirm($pending)
            .task { await store.loadPlayerTowns() }
            .onChange(of: MBReceiptCenter.shared.current) { old, new in
                guard old != nil, new == nil, landing else { return }
                landing = false
                leaveListing()
            }
    }

    private func leaveListing() {
        if single == nil { opened = nil } else { store.replaceTop(with: .app(.airStay)) }
    }

    private var browser: some View {
        content
            .airStayScreen(title: "AirStay", headed: false)
            .navigationDestination(item: $opened) { (id: String) in listingScreen(id) }
            .navigationDestination(item: $openedRental) { (id: String) in
                HomeRentalPage(rental: homeRentals.first { $0.id == id }) { (key: String) in
                    openedRental = nil
                    Task { @MainActor in
                        await MBMotion.sleep(MBMotion.medium)
                        store.openRentedHome(key)
                    }
                }
            }
            .task(id: store.engine?.state.week ?? 0) {
                guard online.isSignedIn, let country = store.engine?.homeCountry.code else { return }
                await HomeUpkeep.run(store: store, online: online)
                await loadRentals(country)
            }
            .mbConfirm($pending)
            .navigationDestination(item: $moving) { (m: StayPick) in
                AirStayMovePage(from: m.id, onMoved: { moving = nil })
                    .environment(store)
                    .mbPhoneStyle(PhoneApp.airStay.look)
            }
            .navigationDestination(item: $letting) { (pick: StayLettingPick) in
                MBTaskPage(title: "Let it out", subtitle: "AirStay") {
                    TradeListingEditor(target: .place(pick.ref), listed: {})
                }
                .environment(store)
                .environment(\.popupClose, { letting = nil })
                .mbPhoneStyle(PhoneApp.airStay.look)
            }
            .navigationDestination(item: $acting) { (a: StayPick) in
                MBTaskPage(title: "This rent", subtitle: "AirStay") { actionsSheet(a.id) }
                    .environment(store)
                    .mbPhoneStyle(PhoneApp.airStay.look)
            }
            .onAppear { take() }
            .task { await store.loadPlayerTowns() }
            .onChange(of: store.appRequest) { _, _ in take() }
            .onChange(of: MBReceiptCenter.shared.current) { old, new in
                guard old != nil, new == nil, landing else { return }
                landing = false
                leaveListing()
            }
    }

    private func take() {
        if let listing = store.takeAirStayLettingRequest() {
            opened = nil
            focusLetting = listing
            tab = .lettings
            return
        }
        guard let id = store.takeAirStayRequest() else { return }
        focusCompany = id
        opened = nil
        var hasPlace = false
        if id != 0, let e = store.engine, let r = e.rentedPlaces().first(where: { (p: PlaceMarket.Rented) -> Bool in p.companyID == id }) { hasPlace = !r.atHome }
        tab = hasPlace ? .rented : .explore
    }

    private func after(_ seconds: Double, _ body: @escaping @MainActor () -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds / MBMotion.speed) { MainActor.assumeIsolated { body() } }
    }

    private func open(_ id: String) {
        MBHaptics.play(.tick)
        payerID = 0
        another = false
        opened = id
        after(0.38) { MBHaptics.play(.open) }
    }

    private func runAfterSheet() {
        let next = afterSheet
        afterSheet = nil
        next?()
    }

    @ViewBuilder private var content: some View {
        if store.engine != nil {
            feed
        } else {
            skeleton
        }
    }

    private var skeleton: some View {
        MBScroll {
            ForEach(0..<3, id: \.self) { (_: Int) in MBSkeletonCard(kind: .wide) }
        }
    }

    private var directory: AirStayDirectory? {
        let focus: Int = focusCompany
        return store.summary("stay.directory.\(focus)", stamp: "\(CityShared.shared.revision)") { AirStayDirectory.make($0, focus: focus, towns: CityShared.shared.states) }
    }

    private var feed: some View {
        let d: AirStayDirectory? = directory
        let s: AirStayExploreSummary? = d.map { (d: AirStayDirectory) -> AirStayExploreSummary in AirStayExploreSummary.make(d, category: category, query: query, city: city, fromCity: fromCity) }
        return Group {
            if searching {
                searchPage(d, count: (s?.shownCount ?? 0) + shownRentals.count)
            } else {
                browse(d, s)
            }
        }
    }

    private func browse(_ d: AirStayDirectory?, _ s: AirStayExploreSummary?) -> some View {
        VStack(spacing: 0) {
            AirStayHeader(title: "AirStay")
            if tab == .explore, let s { headline(s) }
            sections(rented: d?.rented ?? 0)
            MBPager(items: StayTab.allCases, selection: $tab) { (t: StayTab) in
                switch t {
                case .explore: explorePage(s)
                case .rented: rentedPage
                case .lettings:
                    AirStayLettingsPage(focus: focusLetting, letPlace: { (pick: StayLettingPick) in letting = pick }, placeOpened: { focusLetting = 0 })
                }
            }
        }
    }

    private func searchPage(_ d: AirStayDirectory?, count: Int) -> some View {
        VStack(spacing: 0) {
            AirStayHeader(title: "Search")
                .mbBack { searching = false }
            ScrollView {
                searchForm(d).padding(MB.Space.page)
            }
            Button(count == 1 ? "Show 1 place" : "Show \(count) places") { searching = false }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .accessibilityIdentifier("stay-search-show")
                .padding(.horizontal, MB.Space.page)
                .padding(.vertical, MB.Space.s)
        }
    }

    private func headline(_ s: AirStayExploreSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(StayWords.rentHeadline(s.rentCount + shownRentals.count, company: s.focusName)).mbText(.pageTitle).fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text(s.rentCount == 0 ? homeSubline ?? s.subline : s.subline).stayType(15, 400, MB.inkSoft).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, MB.Space.page)
        .padding(.bottom, MB.Space.m)
    }

    private var homeSubline: String? {
        guard let cur = store.engine?.homeCurrency, let low = shownRentals.map(\.unitPrice).min() else { return nil }
        return StayWords.rentLine(cities: [], from: cur.amount(low))
    }

    private func sections(rented: Int) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: MB.Space.s) {
                tabs(rented: rented)
                searchButton
            }
            VStack(alignment: .trailing, spacing: MB.Space.s) {
                tabs(rented: rented)
                searchButton
            }
        }
        .padding(.horizontal, MB.Space.page)
        .padding(.bottom, MB.Space.s)
    }

    private var searchButton: some View {
        Button {
            MBHaptics.play(.tick)
            tab = .explore
            searching = true
        } label: {
            HStack(spacing: MB.Space.s) {
                MBIconView(.magnifier, size: MB.Icon.m, color: MB.ink)
                Text("Search").stayType(14, 700).fixedSize()
            }
            .padding(.horizontal, MB.Space.l)
            .frame(minHeight: MB.Space.touch + MB.Space.s)
            .background(Capsule().fill(MB.ink.opacity(0.06)))
            .contentShape(Capsule())
        }
        .buttonStyle(MBScalePressStyle())
        .accessibilityIdentifier("stay-search-button")
    }

    private func searchForm(_ d: AirStayDirectory?) -> some View {
        let cities: [String] = Array(Set((d?.rows ?? []).map { (r: AirStayDirectory.Row) -> String in r.city })).sorted()
        let companies: [AirStayDirectory.Owner] = d?.companies ?? []
        return VStack(alignment: .leading, spacing: MB.Space.l) {
            Text("Where should you open?").mbText(.pageTitle).fixedSize(horizontal: false, vertical: true)
            AirStaySearchPill(query: $query, hint: "Street, city or size")
            if cities.count > 1 {
                group("City") {
                    WrapRow(spacing: MB.Space.s) {
                        choice(cities.count == 2 ? "Both" : "All", on: city == nil, id: "stay-city-every") { city = nil }
                        ForEach(cities, id: \.self) { (name: String) in
                            choice(name, on: city == name, id: "stay-city-\(name)") { city = name }
                        }
                    }
                }
            }
            group("Kind of place") { AirStayCategoryTabs(items: categoryTabs) }
            group("Who from") {
                WrapRow(spacing: MB.Space.s) {
                    choice("Anyone", on: !fromCity, id: "stay-from-any") { fromCity = false }
                    choice("From the city", on: fromCity, id: "stay-from-city") { fromCity = true }
                }
            }
            if companies.count > 0 {
                group("For which company?") {
                    WrapRow(spacing: MB.Space.s) {
                        choice("Any", on: focusCompany == 0, id: "stay-company-any") { focusCompany = 0 }
                        ForEach(companies) { (c: AirStayDirectory.Owner) in
                            choice(c.name, on: focusCompany == c.id, id: "stay-company-\(c.id)", logo: logo(c.id)) { focusCompany = c.id }
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func logo(_ id: Int) -> MBArtKey? {
        guard let e = store.engine else { return nil }
        let cell: String = e.companyLogoID(companyID: id)
        return cell.isEmpty ? nil : .cell(sheet: "logos", cell: cell)
    }

    private func group<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text(title).stayType(15, 700, MB.inkSoft)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func choice(_ title: String, on: Bool, id: String, logo: MBArtKey? = nil, action: @escaping () -> Void) -> some View {
        InboxChip(title: title, isOn: on, identifier: id, logo: logo, action: action)
    }

    private func loadRentals(_ country: String) async {
        do {
            homeRentals = try await online.service.browseHomeRentals(country: country)
            rentalsFailure = nil
        } catch {
            rentalsFailure = OnlineWords.friendly(error)
        }
    }

    private func tabs(rented: Int) -> some View {
        AirStayTabCapsule(selection: $tab, items: StayTab.allCases,
                          title: { (t: StayTab) -> String in t == .rented && rented > 0 ? "\(t.rawValue) \(rented)" : t.rawValue },
                          receipt: { (t: StayTab) -> String? in t == .rented ? "stay-tab-rented" : nil })
    }

    @ViewBuilder private func explorePage(_ s: AirStayExploreSummary?) -> some View {
        VStack(spacing: 0) {
            if let rentalsFailure, let country = store.engine?.homeCountry.code {
                MBEmptyState.error(title: rentalsFailure, retry: { Task { await loadRentals(country) } })
            }
            if let s {
                exploreList(s)
            } else {
                skeleton
            }
        }
    }

    private var categoryTabs: [AirStayCategory] {
        StayKind.allCases.map { (k: StayKind) -> AirStayCategory in
            AirStayCategory(id: k.rawValue.lowercased(), title: k.rawValue, icon: k.icon, selected: category == k, pick: { category = category == k ? nil : k })
        }
    }

    private var shownRentals: [HomeRentRow] {
        guard focusCompany == 0, city == nil, !fromCity, category == nil || category == .homes else { return [] }
        let q: String = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return q.isEmpty ? homeRentals : homeRentals.filter { rentalTitle($0).lowercased().contains(q) }
    }

    private func rentalTitle(_ l: HomeRentRow) -> String { HomeCatalog.designs.first { $0.id == l.design }?.title ?? "Home" }

    private func rentalCard(_ l: HomeRentRow) -> some View {
        Button { openedRental = l.id } label: {
            rentalFace(l)
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier("stay-rental-\(l.id)")
    }

    private func rentalFace(_ l: HomeRentRow) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            AirStayPhoto(source: HomePictures.photo(design: l.design ?? ""))
                .padding(.bottom, MB.Space.s)
            Text(rentalTitle(l)).stayType(16, 700).multilineTextAlignment(.leading)
            Text("Let by \(l.sellerName ?? "a player")").stayType(14, 400, MB.inkSoft)
            HStack(alignment: .firstTextBaseline, spacing: MB.Space.xs) {
                Text(store.engine?.homeCurrency.compact(l.unitPrice) ?? "").stayType(15, 700)
                Text(StayWords.priceUnit(sale: false)).stayType(15, 400)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private func exploreList(_ s: AirStayExploreSummary) -> some View {
        MBScroll {
            if s.offers.isEmpty && shownRentals.isEmpty {
                let narrowed: Bool = !query.isEmpty || category != nil || city != nil || fromCity || focusCompany != 0
                MBEmptyState.nothingFound(title: s.emptyText, actionTitle: narrowed ? "Show all places" : nil,
                             action: narrowed ? {
                                 query = ""
                                 category = nil
                                 city = nil
                                 fromCity = false
                                 focusCompany = 0
                             } : nil)
            } else {
                LazyVStack(spacing: MB.Space.l) {
                    ForEach(s.offers) { (c: StayCard) in stayCard(c) }
                    ForEach(shownRentals) { (l: HomeRentRow) in rentalCard(l) }
                }
            }
            if category == nil && city == nil && query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { AirStayCentres(companyID: focusCompany) }
        }
        .accessibilityIdentifier("stay-explore")
    }

    private func stayCard(_ c: StayCard) -> some View {
        Button { open(c.id) } label: {
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                AirStayPhoto(source: c.photo, badge: c.fits, place: .offer(c.id), tag: c.tag)
                    .padding(.bottom, MB.Space.s)
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                        Text(c.title).stayType(17, 700).lineLimit(1)
                        Spacer(minLength: MB.Space.s)
                        price(c)
                    }
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text(c.title).stayType(17, 700).fixedSize(horizontal: false, vertical: true)
                        price(c)
                    }
                }
                HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                    Text(c.line).stayType(14, 400, MB.inkSoft).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: MB.Space.s)
                    if let word = c.priceWord { Text(word).stayType(14, 400, MB.inkSoft).fixedSize() }
                }
                if let reason = c.reason {
                    Text(reason).stayType(13, 500, MB.inkSoft).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier("stay-listing-\(c.id)")
    }

    private func price(_ c: StayCard) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: MB.Space.xs) {
            Text(c.currency.amount(c.amount)).stayType(17, 700)
            Text(StayWords.priceUnit(sale: c.isSale)).stayType(14, 400)
        }
        .fixedSize()
    }

    private func listingSummary(_ id: String) -> AirStayListingSummary? {
        let p: Int = payerID != 0 || single == nil ? payerID : store.stayPayer(id)
        let f: Int = focusCompany
        let a: Bool = another
        return store.summary("stay.listing.\(id)", stamp: "\(p).\(f).\(a).\(CityShared.shared.revision)") { AirStayListingSummary.make($0, offerID: id, payerID: p, focus: f, another: a, towns: CityShared.shared.states) }
    }

    private func listingScreen(_ id: String) -> some View {
        listingPage(id)
            .navigationDestination(item: $deal) { (purchase: ContractPurchase) in
                ContractDealPush(purchase: purchase) { (made: NavRoute) in closeListing(thenShow: made) }
                    .environment(store)
            }
            .airStayScreen(title: listingSummary(id).map { (s: AirStayListingSummary) -> String in String(s.title.split(separator: ",").first ?? "") } ?? "Listing",
                           subtitle: "AirStay")
            .mbPhoneStyle(PhoneApp.airStay.look)
    }

    @ViewBuilder private func listingPage(_ id: String) -> some View {
        if let s = listingSummary(id) {
            if s.available { listingBody(s) } else if taken == id {
                MBEmptyState(drawing: .emptyRentals, title: "This place is yours now.", actionTitle: "See your places", action: { leaveListing() })
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .accessibilityIdentifier("stay-taken")
            } else {
                MBEmptyState.nothingFound(title: "This place is no longer offered.", actionTitle: "Back to Explore", action: { leaveListing() })
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        } else {
            skeleton
        }
    }

    private func listingBody(_ s: AirStayListingSummary) -> some View {
        MBScroll {
            AirStayPhoto(source: s.photo)
            listingLines(s)
            Button("Show on map") {
                MBHaptics.play(.tick)
                store.showOnMap(offerID: s.id)
            }
            .buttonStyle(MBQuietButtonStyle())
            .accessibilityIdentifier("stay-show-on-map")
            Color.clear.frame(height: MB.Space.xl)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            BrandPayBar(total: s.upfront, currencyCode: s.currency.country.currencyCode, caption: s.isSale ? s.saleCaption : s.rentCaption,
                        holdTitle: s.isSale ? "Buy" : "Rent", blockedReason: s.blockedReason,
                        identifier: "stay-rent", pay: { await place(s) })
        }
        .onChange(of: s.payerID, initial: true) { _, new in
            if payerID != new { payerID = new }
        }
    }

    private func listingLines(_ s: AirStayListingSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                Text(s.title).stayType(22, 800).fixedSize(horizontal: false, vertical: true)
                Text(s.subtitle).stayType(14, 400, MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
            .mbStagger(0)
            MBFigureGrid(items: s.figures.map { (f: StayFigure) -> MBFigureItem in MBFigureItem(label: f.label, value: f.value, tint: MB.ink) })
                .mbCard()
                .mbStagger(2)
            if !s.cityPlaceID.isEmpty {
                PlaceMarketStrip(placeID: s.cityPlaceID, countryCode: s.countryCode, rent: !s.isSale, land: false,
                                 yours: s.isSale ? nil : s.rentAsked, yoursWhat: "This rent", sales: true)
            }
            VStack(spacing: MB.Space.xs) {
                ForEach(s.lines) { (l: StayLine) in
                    MBRow(title: l.name) { MBMoney(amount: l.amount, currency: s.currency, role: .rowFigure, kind: .cost) }
                }
                MBHairline()
                HStack {
                    Text("Due today").mbText(.name)
                    Spacer(minLength: MB.Space.s)
                    MBMoney(amount: s.upfront, currency: s.currency, role: .rowFigure, kind: .cost)
                }
                .padding(.vertical, MB.Space.s)
            }
            .mbCard()
            .mbStagger(4)
            if s.isSale {
                if s.sellerContract {
                    Button("Pay over time with a contract") { openContract(s) }
                        .buttonStyle(MBQuietButtonStyle())
                        .accessibilityIdentifier("stay-contract")
                } else {
                    Text("From another player: paid in full today.").mbText(.caption, color: MB.inkSoft)
                }
            }
            if s.offersAnother {
                MBSegmented(selection: $another, items: [false, true], title: { (b: Bool) -> String in b ? "Another store" : "Move here" }, style: .range, label: "Move here or open another store")
            }
            if !s.cityPlaceID.isEmpty {
                PlaceWalkingCircle(placeID: s.cityPlaceID, companyID: s.payerID)
                    .mbCard()
            }
            if !s.payers.isEmpty {
                BrandPayerChips(choices: s.payers, selected: s.payerID) { (id: Int) in payerID = id }
                    .mbStagger(5)
            }
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text("About this place").mbText(.cardTitle)
                Text(s.about).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                if let own = s.ownSpaceNote {
                    MBRow(title: "Space in your own building", subtitle: own, leading: { MBIconWell(icon: .building) })
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
            .mbStagger(6)
        }
    }

    private func openContract(_ s: AirStayListingSummary) {
        deal = .listing(company: s.payerID, offer: s.id)
    }

    private func closeListing(thenShow made: NavRoute) {
        deal = nil
        opened = nil
        after(MBMotion.medium) { store.replaceFlow(with: made) }
    }

    private func rentFromCity(_ s: AirStayListingSummary) async -> BrandPayResult {
        let towns: [String: CityTownState] = CityShared.shared.states
        guard let offer = store.engine?.placeOffer(id: s.id, towns: towns) else {
            return .refused("This place has just been taken.")
        }
        let choice = CityPlaceChoice(placeID: s.cityPlaceID, countryCode: s.countryCode, cityID: s.cityID, address: s.title,
                                     monthlyRent: Int(s.rentAsked), price: 0)
        switch await store.cityDeal(.rent(company: s.payerID, replacing: !s.another), at: choice, online: online) {
        case .refused(let why):
            return .refused(why)
        case .done(let building):
            var reference = ""
            if let building {
                reference = store.act { (e: inout GameEngine) -> String in
                    e.recordPlaceLease(companyID: s.payerID, offer: offer, building: building, receiptCompanyID: s.payerID, amount: s.upfront)
                } ?? ""
            }
            return paid(s, reference: reference)
        }
    }

    private func paid(_ s: AirStayListingSummary, reference: String) -> BrandPayResult {
        tab = .rented
        landing = true
        taken = s.id
        let lines: [MBReceiptLine] = s.lines.map { (l: StayLine) -> MBReceiptLine in MBReceiptLine(id: l.id, name: l.name, amount: l.amount) }
        return .paid(MBReceiptSummary(id: reference + s.dateText, app: .airStay, brand: "AirStay", lines: lines, total: s.upfront, totalCaption: "Paid now",
                                      currencyCode: s.currency.country.currencyCode, dateText: s.dateText, reference: reference, targetID: "stay-tab-rented"))
    }

    private func place(_ s: AirStayListingSummary) async -> BrandPayResult {
        if !s.cityPlaceID.isEmpty { return await rentFromCity(s) }
        let offerID: String = s.id
        let payer: Int = s.payerID
        let isBuy: Bool = s.isSale
        let second: Bool = s.another
        let outcome: PlaceMarket.RentOutcome? = store.act { (e: inout GameEngine) -> PlaceMarket.RentOutcome? in
            guard let o = e.placeDirectory().first(where: { (x: PlaceMarket.Offer) -> Bool in x.id == offerID }) else { return nil }
            return e.takePlace(companyID: payer, offer: o, buy: isBuy, receiptCompanyID: payer, another: second)
        } ?? nil
        switch outcome?.result {
        case .ok?:
            return paid(s, reference: outcome?.reference ?? "")
        case .notEnoughCash?:
            return .refused("You do not have enough cash for that.")
        default:
            return .refused("Not possible.")
        }
    }

    @ViewBuilder private var rentedPage: some View {
        let s = store.summary("stay.rented") { AirStayRentedSummary.make($0) }
        let letting: AirStayLettingsSummary? = store.summary("stay.lettings") { AirStayLettingsSummary.make($0) }
        let lets: [MarketLeaseRow] = (letting?.leases ?? []).filter { (l: MarketLeaseRow) -> Bool in !l.iAmTenant }
        let offers: [MarketListingRow] = letting?.listings ?? []
        if let s {
            MBScroll {
                if s.rows.isEmpty {
                    MBEmptyState(drawing: .emptyRentals, title: "You rent no places yet.", actionTitle: "Explore places", action: { tab = .explore })
                        .frame(maxWidth: .infinity, minHeight: 360)
                        .padding(.top, MB.Space.xxl)
                        .accessibilityIdentifier("empty-rentals")
                } else {
                    rentHeadline(s)
                    let featured: StayRented? = s.rows.first { (r: StayRented) -> Bool in r.showsRent }
                    if let featured { featuredCard(featured) }
                    let others: [StayRented] = s.rows.filter { (r: StayRented) -> Bool in r.id != featured?.id }
                    if !others.isEmpty {
                        MBCardSection(featured == nil ? "Your places" : "Other places") {
                            MBRowStack {
                                ForEach(others) { (r: StayRented) in rentedRow(r) }
                            }
                        }
                    }
                }
                if !lets.isEmpty || !offers.isEmpty { letOutCard(lets, offers) }
            }
            .accessibilityIdentifier("stay-rented")
        } else {
            skeleton
        }
    }

    private func rentHeadline(_ s: AirStayRentedSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            MBHeadline(label: "Rent you pay") {
                HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                    MBMoney(amount: s.monthly, currency: s.currency, role: .dashFigure)
                    Text("a month").mbText(.caption, color: MB.ink)
                }
            }
            Text(s.placesLine).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func isNew(_ id: Int) -> Bool { !store.messageItemIDs(.airStay, companyID: id).isEmpty }

    private func actionsButton(_ r: StayRented) -> some View {
        MBRoundButton(icon: .more, label: "Actions for \(r.company)") { acting = StayPick(id: r.id) }
            .accessibilityIdentifier("stay-actions-\(r.id)")
    }

    private func featuredCard(_ r: StayRented) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            AirStayPhoto(source: r.photo, ratio: MBPhoneGlass.widePhotoRatio, place: r.atHome ? nil : .premises(r.id))
            HStack(alignment: .center, spacing: MB.Space.s) {
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(r.place).mbText(.cardTitle).fixedSize(horizontal: false, vertical: true)
                    Text(r.line + " \u{00B7} " + r.statusText).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
                if isNew(r.id) { MBNewDot() }
                actionsButton(r)
            }
            MBFigureGrid(items: [MBFigureItem(label: "Rent a month", value: r.currency.compact(r.rent)),
                                 MBFigureItem(label: "Next payment", value: r.nextPayment),
                                 MBFigureItem(label: r.leaseLabel, value: r.leaseDate)].filter { (item: MBFigureItem) -> Bool in !item.value.isEmpty })
        }
        .mbCard()
        .animation(MBMotion.fade, value: r)
    }

    private func rentedRow(_ r: StayRented) -> some View {
        HStack(spacing: MB.Space.m) {
            ArtImage(source: r.photo, size: CGSize(width: 56, height: 56), shape: .rounded(0.22)) {
                MBIconWell(icon: r.atHome ? .home : .building)
            }
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(r.place).mbText(.name).fixedSize(horizontal: false, vertical: true)
                Text(r.line + " \u{00B7} " + r.statusText).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                if r.showsRent { MBMoney(amount: r.rent, currency: r.currency, role: .rowFigure, kind: .cost) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            if isNew(r.id) { MBNewDot() }
            actionsButton(r)
        }
        .padding(.vertical, MB.Space.s)
        .animation(MBMotion.fade, value: r)
    }

    private func offerRow(_ row: MarketListingRow) -> some View {
        Button {
            MBHaptics.play(.tick)
            tab = .lettings
        } label: {
            MBRow(title: row.title, subtitle: "Waiting for a tenant", chevron: true, leading: { MBIconWell(icon: .building) }) {
                Text(store.unitPrice(row.unitPrice)).mbText(.rowFigure, color: MB.inkSoft)
            }
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityIdentifier("stay-offer-\(row.id)")
    }

    private func letOutCard(_ lets: [MarketLeaseRow], _ offers: [MarketListingRow]) -> some View {
        MBCardSection(title: "You let out", trailing: {
            Text("\(lets.count + offers.count)").mbText(.caption, color: MB.inkSoft)
        }) {
            MBRowStack {
                ForEach(lets) { (l: MarketLeaseRow) in
                    Button {
                        MBHaptics.play(.tick)
                        tab = .lettings
                    } label: {
                        MBRow(title: l.title, subtitle: "Tenant: " + (l.counterpartKind == .government ? "the government" : l.counterpartName), chevron: true,
                              leading: { MBIconWell(icon: .person) }) {
                            Text("+" + store.unitPrice(l.monthlyRent)).mbText(.rowFigure, color: MB.gain)
                        }
                    }
                    .buttonStyle(MBRowButtonStyle())
                    .accessibilityIdentifier("stay-letout-\(l.id)")
                }
                ForEach(offers) { (row: MarketListingRow) in offerRow(row) }
            }
        }
    }

    @ViewBuilder private func actionsSheet(_ id: Int) -> some View {
        let s = store.summary("stay.rented") { AirStayRentedSummary.make($0) }
        if let r = s?.rows.first(where: { (x: StayRented) -> Bool in x.id == id }) {
            VStack(spacing: 0) {
                if r.atHome {
                    actionRow("Find a place", id: "stay-find-\(id)") {
                        focusCompany = id
                        tab = .explore
                    }
                }
                if r.canMove {
                    actionRow("Move to another company", id: "stay-reassign-\(id)") {
                        moving = StayPick(id: id)
                    }
                }
                if r.canGoHome {
                    actionRow("Work from home", id: "stay-home-\(id)") { askHome(id) }
                }
            }
        }
    }

    private func actionRow(_ title: String, id: String, run: @escaping () -> Void) -> some View {
        Button {
            afterSheet = run
            acting = nil
            after(0.4) { runAfterSheet() }
        } label: {
            MBRow(title: title, chevron: true)
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityIdentifier(id)
    }

    private func askHome(_ id: Int) {
        guard let e = store.engine, let co = e.state.company(id), let q = e.moveHomeQuote(companyID: id) else { return }
        let cur: Currency = e.currency(for: co)
        var msg: String
        if q.isOwned {
            msg = "The building is sold at today's value and the mortgage is paid off: \(cur.compact(q.proceeds)) comes back to the company"
            msg += q.shortfall > 0 ? ", but the mortgage is more than the building is worth, so the company pays the \(cur.compact(q.shortfall)) difference." : "."
        } else {
            msg = "The lease ends and the deposit of \(cur.compact(q.proceeds)) comes back to you. The fit-out you paid for is not refunded."
        }
        pending = PendingAction(title: "Work from home again?", message: msg + " Everyone works from home; a team of four or more loses morale and quality every week.",
                                button: "Move home", destructive: true, tone: .warning, icon: "house") {
            Task { @MainActor in
                if await store.cityGiveUp(companyID: id, online: online) {
                    store.show("Everyone works from home again.", tone: "n")
                } else {
                    MBHaptics.play(.refuse)
                    store.show("It could not be given up.", tone: "bad")
                }
            }
        }
    }
}

struct AirStayMovePage: View {
    var from: Int
    var onMoved: () -> Void
    @Environment(GameStore.self) private var store
    @State private var moveTarget = 0
    @State private var pending: PendingAction?

    var body: some View {
        MBTaskPage(title: "Move this rent", subtitle: "AirStay") { form }
            .mbConfirm($pending)
    }

    @ViewBuilder private var form: some View {
        let s = store.summary("stay.move.\(from)") { AirStayMoveSummary.make($0, from: from) }
        if let s {
            let chosen: Int = s.targets.contains { (t: StayMoveTarget) -> Bool in t.id == moveTarget } ? moveTarget : s.defaultID
            let canRent: Bool = s.targets.first { (t: StayMoveTarget) -> Bool in t.id == chosen }?.canRent ?? false
            let blocked: String? = canRent ? nil : "You do not have the cash for the deposit."
            VStack(alignment: .leading, spacing: MB.Space.l) {
                Text("Who takes over the lease from \(s.fromName)? The deposit and the fit-out go with it.").mbText(.body, color: MB.inkSoft)
                BrandPayerChips(choices: s.payers, selected: chosen) { (id: Int) in moveTarget = id }
                Button("Move the lease") { askMove(s, chosen) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                    .disabled(!canRent)
                    .mbBlockedReason(blocked)
                    .accessibilityIdentifier("stay-move")
            }
        }
    }

    private func askMove(_ s: AirStayMoveSummary, _ chosen: Int) {
        guard let t = s.targets.first(where: { (x: StayMoveTarget) -> Bool in x.id == chosen }) else { return }
        let a: Int = s.fromID
        let b: Int = chosen
        let toName: String = t.name
        let fromName: String = s.fromName
        pending = PendingAction(title: "Move the lease to \(toName)?",
                                message: "\(toName) pays the \(t.currency.compact(t.upfrontRent)) deposit and takes over the rent of \(t.currency.compact(t.monthlyRent)) a month; \(fromName) gets its deposit back and is left without a place.",
                                button: "Move it", alwaysAsk: true, amount: t.upfrontRent, currency: t.currency,
                                risk: "\(fromName) has no place to work in until you rent another one.", tone: .investment, icon: "arrow.left.arrow.right") {
            var result: PlaceMarket.MoveResult?
            withAnimation(MBMotion.fade) { result = store.act({ $0.reassignPlace(from: a, to: b) }) }
            switch result {
            case .ok?:
                onMoved()
                store.show("\(toName) took over the lease.", tone: "good")
            case .notEnoughCash?:
                MBHaptics.play(.refuse)
                store.show("\(toName) does not have enough cash for the deposit.", tone: "bad")
            default:
                MBHaptics.play(.refuse)
                store.show("The lease could not be moved.", tone: "bad")
            }
        }
    }
}
