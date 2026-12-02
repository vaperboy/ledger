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

    var word: String {
        switch self {
        case .busy: return "Busy"
        case .normal: return "Normal"
        case .quiet: return "Quiet"
        }
    }

    var pill: (text: String, state: MBStatusPill.State) {
        switch self {
        case .busy: return (text: "Busy street", state: .live)
        case .normal: return (text: "Normal street", state: .ok)
        case .quiet: return (text: "Quiet street", state: .closed)
        }
    }
}

struct StayCard: Equatable, Identifiable, Sendable {
    var id: String
    var title: String
    var kindLine: String
    var detailLine: String
    var rent: Double
    var currency: Currency
    var street: StayStreet
    var photo: ArtSource?
    var photoID: String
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

struct AirStayExploreSummary: ScreenSummary {
    var offers: [StayCard]
    var categories: [PlaceMarket.Category]
    var chosen: PlaceMarket.Category
    var resultsLine: String
    var citiesLine: String
    var emptyText: String
    var focusName: String?

    static func make(_ e: GameEngine, category: PlaceMarket.Category, query: String, focus: Int) -> AirStayExploreSummary {
        let all: [PlaceMarket.Offer] = e.placeOffers()
        let visible: [PlaceMarket.Offer] = focus == 0 ? all : all.filter { (o: PlaceMarket.Offer) -> Bool in
            e.placeCandidates(for: o).contains { (c: PlaceMarket.Candidate) -> Bool in c.companyID == focus }
        }
        let present: [PlaceMarket.Category] = PlaceMarket.Category.allCases.filter { (c: PlaceMarket.Category) -> Bool in
            visible.contains { (o: PlaceMarket.Offer) -> Bool in o.category == c }
        }
        let chosen: PlaceMarket.Category = present.contains(category) ? category : (present.first ?? category)
        let q: String = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let shown: [PlaceMarket.Offer] = visible.filter { (o: PlaceMarket.Offer) -> Bool in
            guard o.category == chosen else { return false }
            if q.isEmpty { return true }
            let hay: String = (o.title + " " + o.listing.name + " " + o.cityName + " " + o.buildingType + " " + o.listing.landlord).lowercased()
            return hay.contains(q)
        }
        let cards: [StayCard] = shown.map { (o: PlaceMarket.Offer) -> StayCard in card(e, o) }
        let cities: [String] = Array(Set(shown.map { (o: PlaceMarket.Offer) -> String in o.cityName })).sorted()
        var from: String = ""
        if let low = cards.map({ (c: StayCard) -> Double in c.rent }).min(), let first = cards.first {
            from = " \u{00B7} from " + first.currency.short(low).tidyMoney + " a month"
        }
        let results: String = shown.count == 1 ? "1 place" : "\(shown.count) places"
        let cityText: String = cities.prefix(3).joined(separator: ", ") + (cities.count > 3 ? " and more" : "") + from
        let empty: String = all.isEmpty
            ? "None of your companies needs a place to rent. Home-based trades look here when they outgrow the kitchen table."
            : "Nothing in this group matches. The list changes every half year."
        return AirStayExploreSummary(offers: cards, categories: present, chosen: chosen, resultsLine: results, citiesLine: cityText,
                                     emptyText: empty, focusName: focus == 0 ? nil : e.state.company(focus)?.name)
    }

    private static func card(_ e: GameEngine, _ o: PlaceMarket.Offer) -> StayCard {
        let cur: Currency = e.state.company(o.originCompanyID).map { (co: Company) -> Currency in e.currency(for: co) } ?? e.homeCurrency
        let rent: Double = e.premisesTerms(companyID: o.originCompanyID, listing: o.listing)?.monthlyRent ?? 0
        var detail: String = "\(Int(o.listing.squareMetres)) m\u{00B2}"
        if let n = e.officeCapacity(forListing: o.listing, companyID: o.originCompanyID) { detail += n == 1 ? " \u{00B7} 1 desk" : " \u{00B7} \(n) desks" }
        return StayCard(id: o.id, title: o.title, kindLine: "\(o.buildingType) \u{00B7} \(o.cityName)", detailLine: detail, rent: rent, currency: cur,
                        street: StayStreet(location: o.listing.location), photo: StayPhotos.source(o), photoID: "stay-photo-" + o.id)
    }
}

struct AirStayListingSummary: ScreenSummary {
    var currency: Currency
    var available = true
    var id = ""
    var title = ""
    var subtitle = ""
    var figures: [StayFigure] = []
    var canBuy = false
    var lines: [StayLine] = []
    var upfront: Double = 0
    var monthly: Double = 0
    var rentCaption = ""
    var mortgageNote = ""
    var ownSpaceNote: String?
    var about = ""
    var payers: [BrandPayer] = []
    var payerID = 0
    var blockedReason: String?
    var askBelow: Double = 0
    var photo: ArtSource?
    var photoID = ""
    var dateText = ""

    static func make(_ e: GameEngine, offerID: String, buy: Bool, payerID: Int, focus: Int) -> AirStayListingSummary {
        guard let o = e.placeOffers().first(where: { (x: PlaceMarket.Offer) -> Bool in x.id == offerID }) else {
            return AirStayListingSummary(currency: e.homeCurrency, available: false)
        }
        let cur: Currency = e.state.company(o.originCompanyID).map { (co: Company) -> Currency in e.currency(for: co) } ?? e.homeCurrency
        let t: CompanySetup.PremisesTerms? = e.premisesTerms(companyID: o.originCompanyID, listing: o.listing)
        let desks: Int? = e.officeCapacity(forListing: o.listing, companyID: o.originCompanyID)
        var figures: [StayFigure] = [StayFigure(id: "area", label: "Floor area", value: "\(Int(o.listing.squareMetres)) m\u{00B2}")]
        if let desks { figures.append(StayFigure(id: "desks", label: "Desks", value: "\(desks)")) }
        figures.append(StayFigure(id: "trade", label: "Passing trade", value: StayStreet(location: o.listing.location).word))
        let lines: [StayLine] = buy
            ? [StayLine(id: "down", name: "Down payment", amount: t?.downPayment ?? 0), StayLine(id: "fit", name: "Fit-out", amount: t?.fitOut ?? 0)]
            : [StayLine(id: "deposit", name: "Deposit, returned when you leave", amount: t?.deposit ?? 0), StayLine(id: "fit", name: "Fit-out, paid once", amount: t?.fitOut ?? 0)]
        let cands: [PlaceMarket.Candidate] = e.placeCandidates(for: o)
        let ok: [PlaceMarket.Candidate] = cands.filter { (c: PlaceMarket.Candidate) -> Bool in buy ? c.canBuy : c.canRent }
        let preferred: PlaceMarket.Candidate? = ok.first { (c: PlaceMarket.Candidate) -> Bool in c.companyID == focus } ?? ok.first ?? cands.first
        let chosenID: Int = cands.contains { (c: PlaceMarket.Candidate) -> Bool in c.companyID == payerID } ? payerID : (preferred?.companyID ?? 0)
        let payers: [BrandPayer] = cands.map { (c: PlaceMarket.Candidate) -> BrandPayer in
            let up: Double = buy ? c.upfrontBuy : c.upfrontRent
            let can: Bool = buy ? c.canBuy : c.canRent
            let pc: Currency = e.state.company(c.companyID).map { (co: Company) -> Currency in e.currency(for: co) } ?? cur
            return BrandPayer(id: c.companyID, name: c.name, cash: c.cash, after: c.cash - up, currencyCode: pc.country.currencyCode,
                              shortBy: can ? 0 : max(0, up - c.cash), note: can && c.hasPlace ? "its present place is given up" : "")
        }
        let chosen: PlaceMarket.Candidate? = cands.first { (c: PlaceMarket.Candidate) -> Bool in c.companyID == chosenID }
        let upfront: Double = chosen.map { (c: PlaceMarket.Candidate) -> Double in buy ? c.upfrontBuy : c.upfrontRent } ?? lines.reduce(0) { (s: Double, l: StayLine) -> Double in s + l.amount }
        var blocked: String?
        if let p = payers.first(where: { (x: BrandPayer) -> Bool in x.id == chosenID }), p.shortBy > 0 {
            blocked = "\(p.name) needs " + cur.short(p.shortBy).tidyMoney + " more"
        }
        let rent: Double = t?.monthlyRent ?? 0
        var own: String?
        if let f = e.freeSpaceInYourBuildings(cityID: o.cityID, squareMetres: o.listing.squareMetres).first {
            own = "\(f.name) has \(Int(f.freeSquareMetres)) m\u{00B2} free. A franchise unit can start there, and the rent stays in your group."
        }
        let note: String = e.data.catalog.tables.premises[o.placeKind]?.note ?? ""
        let about: String = note.isEmpty
            ? "Central places cost more and draw more passing trade; quiet ones are cheap. Moving gives the old deposit back."
            : note + " Moving gives the old deposit back."
        return AirStayListingSummary(currency: cur, available: true, id: o.id, title: o.title,
                                     subtitle: "\(o.buildingType) in \(o.cityName) \u{00B7} \(o.listing.landlord)", figures: figures, canBuy: o.canBuy,
                                     lines: lines, upfront: upfront, monthly: buy ? 0 : rent,
                                     rentCaption: "Then " + cur.short(rent).tidyMoney + " a month",
                                     mortgageNote: "Then a 15-year mortgage on the rest", ownSpaceNote: own, about: about, payers: payers,
                                     payerID: chosenID, blockedReason: blocked,
                                     askBelow: ConfirmThreshold.limit(step: ConfirmThreshold.step, currency: cur),
                                     photo: StayPhotos.source(o), photoID: "stay-photo-" + o.id,
                                     dateText: BrandMoney.dateText(week: e.state.week, day: 0))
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
    var atHome: Bool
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
        let places: Int = list.filter { (r: PlaceMarket.Rented) -> Bool in !r.atHome }.count
        let home: Int = list.count - places
        let line: String = (places == 1 ? "1 place" : "\(places) places") + (home > 0 ? " \u{00B7} \(home) working from home" : "")
        let rows: [StayRented] = list.map { (r: PlaceMarket.Rented) -> StayRented in
            let cur: Currency = e.state.company(r.companyID).map { (co: Company) -> Currency in e.currency(for: co) } ?? e.homeCurrency
            let state: MBStatusPill.State = r.owned ? .ok : (r.atHome ? .closed : .live)
            let text: String = r.owned ? "Owned" : (r.atHome ? "At home" : "Rented")
            return StayRented(id: r.companyID, company: r.companyName, place: r.atHome ? "Working from home" : r.placeName,
                              line: r.atHome ? r.companyName : "\(r.companyName) \u{00B7} \(Int(r.squareMetres)) m\u{00B2} \u{00B7} \(r.cityName)",
                              statusText: text, statusState: state, rent: r.monthlyRent, showsRent: !r.atHome && !r.owned, currency: cur,
                              photo: r.atHome ? nil : StayPhotos.source(r), atHome: r.atHome,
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
                              shortBy: c.canRent ? 0 : max(0, c.upfrontRent - c.cash), note: "deposit moves")
        }
        let first: Int = (cands.first { (c: PlaceMarket.Candidate) -> Bool in c.canRent } ?? cands.first)?.companyID ?? 0
        return AirStayMoveSummary(fromID: from, fromName: e.state.company(from)?.name ?? "this company", targets: targets, payers: payers, defaultID: first)
    }
}

struct AirStayCashSummary: ScreenSummary {
    var name: String
    var cash: Double
    var currency: Currency

    static func make(_ e: GameEngine, preferred: Int) -> AirStayCashSummary {
        let live: [Company] = e.state.companies.filter { (c: Company) -> Bool in c.status.isLive }
        guard let co = live.first(where: { (c: Company) -> Bool in c.id == preferred }) ?? live.first else {
            return AirStayCashSummary(name: "", cash: 0, currency: e.homeCurrency)
        }
        return AirStayCashSummary(name: co.name, cash: co.cash, currency: e.currency(for: co))
    }
}

struct AirStayApp: View {
    @Environment(GameStore.self) var store
    @Environment(\.mbMotion) private var motion

    private enum Step: Equatable { case explore, listing(String) }
    private enum StayTab: String, CaseIterable, Hashable { case explore = "Explore", rented = "Rented" }
    private struct StayPick: Identifiable, Equatable { let id: Int }

    @State private var step: Step = .explore
    @State private var tab: StayTab = .explore
    @State private var category: PlaceMarket.Category = .offices
    @State private var query = ""
    @State private var focusCompany = 0
    @State private var buy = false
    @State private var payerID = 0
    @State private var moving: StayPick?
    @State private var acting: StayPick?
    @State private var moveTarget = 0
    @State private var afterSheet: (() -> Void)?
    @State private var pending: PendingAction?
    @State private var linesIn = false
    @State private var landing = false
    @Namespace private var photos

    var body: some View {
        content
            .mbScreen(title: "AirStay", accent: PhoneApp.airStay.mbAccent, showsBack: step == .explore) { cashPill }
            .mbConfirm($pending)
            .mbSheet(item: $moving, title: { _ in "Move this rent" }, detent: .fit) { (m: StayPick) in moveSheet(m.id) }
            .mbSheet(item: $acting, detent: .fit, onDismiss: { runAfterSheet() }) { (a: StayPick) in actionsSheet(a.id) }
            .swipeBackEnabled(canStep: { step != .explore }, step: { back() })
            .onAppear { take() }
            .onChange(of: store.appRequest) { _, _ in take() }
            .onChange(of: MBReceiptCenter.shared.current) { old, new in
                guard old != nil, new == nil, landing else { return }
                landing = false
                withAnimation(MBMotion.zoom) { step = .explore }
            }
    }

    private func take() {
        guard let id = store.takeAirStayRequest() else { return }
        focusCompany = id
        step = .explore
        var hasPlace = false
        if id != 0, let e = store.engine, let r = e.rentedPlaces().first(where: { (p: PlaceMarket.Rented) -> Bool in p.companyID == id }) { hasPlace = !r.atHome }
        tab = hasPlace ? .rented : .explore
    }

    private func after(_ seconds: Double, _ body: @escaping @MainActor () -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds / MBMotion.speed) { MainActor.assumeIsolated { body() } }
    }

    private func open(_ id: String) {
        MBHaptics.play(.tick)
        buy = false
        payerID = 0
        linesIn = motion.reduceMotion
        withAnimation(MBMotion.zoom) { step = .listing(id) }
        after(0.12) { linesIn = true }
        after(0.38) { MBHaptics.play(.open) }
    }

    private func back() {
        guard step != .explore else { return }
        withAnimation(MBMotion.zoom) { step = .explore }
        after(0.42) { MBHaptics.play(.close) }
    }

    private func runAfterSheet() {
        let next = afterSheet
        afterSheet = nil
        next?()
    }

    @ViewBuilder private var content: some View {
        if store.engine != nil {
            ZStack {
                feed
                    .opacity(step == .explore ? 1 : 0)
                    .allowsHitTesting(step == .explore)
                    .accessibilityHidden(step != .explore)
                    .animation(MBMotion.exit, value: step)
                if case .listing(let id) = step {
                    listingPage(id).transition(.opacity)
                }
            }
        } else {
            skeleton
        }
    }

    private var skeleton: some View {
        MBScroll {
            ForEach(0..<3, id: \.self) { (_: Int) in MBSkeletonCard(kind: .wide) }
        }
    }

    @ViewBuilder private var cashPill: some View {
        let pid: Int = payerID != 0 ? payerID : focusCompany
        let c = store.summary("stay.cash.\(pid)") { AirStayCashSummary.make($0, preferred: pid) }
        if let c {
            MBCashPill(label: "Cash", amount: c.cash, currencyCode: c.currency.country.currencyCode, spokenOwner: c.name)
        }
    }

    private var feed: some View {
        VStack(spacing: 0) {
            tabs
            ZStack {
                explorePage
                    .opacity(tab == .explore ? 1 : 0)
                    .allowsHitTesting(tab == .explore)
                    .accessibilityHidden(tab != .explore)
                if tab == .rented { rentedPage.transition(.opacity) }
            }
            .animation(MBMotion.tabContent, value: tab)
        }
    }

    private var tabs: some View {
        MBSegmented(selection: $tab, items: StayTab.allCases, title: { (t: StayTab) -> String in t.rawValue }, style: .tabs, label: "AirStay sections")
            .overlay {
                HStack(spacing: 0) {
                    Color.clear.accessibilityIdentifier("stay-tab-explore")
                    Color.clear.mbReceiptTarget("stay-tab-rented").accessibilityIdentifier("stay-tab-rented")
                }
                .allowsHitTesting(false)
            }
            .padding(.horizontal, MB.Space.page)
            .padding(.top, MB.Space.s)
    }

    private func chipTitle(_ c: PlaceMarket.Category) -> String {
        switch c {
        case .offices: return "Offices"
        case .shops: return "Shops"
        case .retail: return "Retail"
        }
    }

    private func chipIcon(_ c: PlaceMarket.Category) -> MBIcon {
        switch c {
        case .offices: return .building
        case .shops: return .storefront
        case .retail: return .store
        }
    }

    @ViewBuilder private var explorePage: some View {
        let cat: PlaceMarket.Category = category
        let q: String = query
        let focus: Int = focusCompany
        let s = store.summary("stay.explore.\(cat.rawValue).\(focus).\(q)") { AirStayExploreSummary.make($0, category: cat, query: q, focus: focus) }
        if let s {
            MBScroll {
                searchField
                if s.categories.count > 1 || s.focusName != nil { chipRow(s) }
                if !s.offers.isEmpty {
                    PhoneMasthead(app: .airStay, kicker: chipTitle(s.chosen), title: s.resultsLine, detail: s.citiesLine) {
                        MBIconTile(icon: chipIcon(s.chosen), accent: PhoneApp.airStay.mbAccent, size: 44)
                    }
                }
                if s.offers.isEmpty {
                    MBEmptyState.nothingFound(title: s.emptyText, actionTitle: query.isEmpty ? nil : "Clear search",
                                 action: query.isEmpty ? nil : { query = "" })
                } else {
                    LazyVStack(spacing: MB.Space.gutter) {
                        ForEach(s.offers) { (c: StayCard) in stayCard(c) }
                    }
                }
            }
            .accessibilityIdentifier("stay-explore")
        } else {
            skeleton
        }
    }

    private var searchField: some View {
        HStack(spacing: MB.Space.s) {
            MBIconView(.magnifier, size: 18, color: MB.inkSoft)
            MBField(text: $query)
                .overlay(alignment: .leading) {
                    if query.isEmpty {
                        Text("Search offices, shops or spaces").mbText(.body, color: MB.inkFaint).padding(.leading, MB.Space.fieldInset).allowsHitTesting(false)
                    }
                }
                .accessibilityIdentifier("stay-search")
        }
    }

    private func chipRow(_ s: AirStayExploreSummary) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: MB.Space.s) {
                if let name = s.focusName {
                    MBChip(title: "Places for " + name, icon: .close, isSelected: true) { focusCompany = 0 }
                }
                if s.categories.count > 1 {
                    ForEach(s.categories, id: \.self) { (c: PlaceMarket.Category) in
                        MBChip(title: chipTitle(c), icon: chipIcon(c), isSelected: s.chosen == c) {
                            MBHaptics.play(.select)
                            category = c
                        }
                        .accessibilityIdentifier("stay-chip-\(c.rawValue)")
                    }
                }
            }
        }
        .scrollIndicators(.hidden)
    }

    private func stayCard(_ c: StayCard) -> some View {
        Button { open(c.id) } label: {
            BrandPhotoCard(source: c.photo, kindLine: c.kindLine, status: c.street.pill, fallbackIcon: .building, photoID: c.photoID, namespace: photos) {
                VStack(alignment: .leading, spacing: MB.Space.xs) {
                    Text(c.title).mbText(.name).lineLimit(2)
                    Text(c.detailLine).mbText(.caption)
                    HStack(alignment: .firstTextBaseline, spacing: MB.Space.xs) {
                        MBMoney(amount: c.rent, currency: c.currency, role: .cardFigure, kind: .cost)
                        Text("a month").mbText(.caption)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier("stay-listing-\(c.id)")
    }

    @ViewBuilder private func listingPage(_ id: String) -> some View {
        let b: Bool = buy
        let p: Int = payerID
        let f: Int = focusCompany
        let s = store.summary("stay.listing.\(id).\(b).\(p).\(f)") { AirStayListingSummary.make($0, offerID: id, buy: b, payerID: p, focus: f) }
        if let s {
            if s.available { listingBody(s) } else {
                MBEmptyState.nothingFound(title: "This place is no longer offered.", actionTitle: "Back to Explore", action: { back() })
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        } else {
            skeleton
        }
    }

    private func listingBody(_ s: AirStayListingSummary) -> some View {
        MBScroll {
            ZStack(alignment: .topLeading) {
                BrandHero(source: s.photo, photoID: s.photoID, namespace: photos, fallbackIcon: .building)
                MBRoundButton(icon: .back, label: "Back", size: 32) { back() }.padding(MB.Space.m)
            }
            if linesIn { listingLines(s) }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            BrandPayBar(total: s.upfront, currencyCode: s.currency.country.currencyCode, caption: buy ? s.mortgageNote : s.rentCaption,
                        holdTitle: buy ? "Hold to buy" : "Hold to rent", blockedReason: s.blockedReason, askBelow: s.askBelow,
                        identifier: "stay-rent", pay: { place(s) })
        }
        .onChange(of: s.payerID, initial: true) { _, new in
            if payerID != new { payerID = new }
        }
    }

    private func listingLines(_ s: AirStayListingSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            Text(s.title).mbText(.screenTitle).mbStagger(0)
            Text(s.subtitle).mbText(.caption).mbStagger(1)
            HStack(spacing: MB.Space.gutter) {
                ForEach(s.figures) { (f: StayFigure) in
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text(f.label).mbText(.micro)
                        Text(f.value).mbText(.cardFigure)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(MB.Space.m)
                    .mbWell()
                }
            }
            .mbStagger(2)
            if s.canBuy {
                MBSegmented(selection: $buy, items: [false, true], title: { (b: Bool) -> String in b ? "Buy" : "Rent" }, style: .tabs, label: "Rent or buy")
                    .accessibilityIdentifier("stay-mode")
                    .mbStagger(3)
            }
            VStack(spacing: MB.Space.xs) {
                ForEach(s.lines) { (l: StayLine) in
                    MBRow(title: l.name) { MBMoney(amount: l.amount, currency: s.currency, role: .rowFigure, kind: .cost) }
                }
                MBHairline()
                HStack {
                    Text("Due now").mbText(.name)
                    Spacer(minLength: MB.Space.s)
                    MBMoney(amount: s.upfront, currency: s.currency, role: .rowFigure, kind: .cost)
                }
                .padding(.horizontal, MB.Space.m)
            }
            .padding(.vertical, MB.Space.s)
            .mbCard()
            .mbStagger(4)
            if !s.payers.isEmpty {
                BrandPayerChips(choices: s.payers, selected: s.payerID) { (id: Int) in payerID = id }
                    .mbStagger(5)
            }
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text("About this place").mbText(.name)
                Text(s.about).mbText(.body).fixedSize(horizontal: false, vertical: true)
                if let own = s.ownSpaceNote {
                    MBRow(title: "Space in your own building", subtitle: own, leading: { MBIconView(.building, size: 20, color: MB.inkSoft) })
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(MB.Space.l)
            .mbCard()
            .mbStagger(6)
        }
    }

    private func place(_ s: AirStayListingSummary) -> BrandPayResult {
        let offerID: String = s.id
        let payer: Int = s.payerID
        let isBuy: Bool = buy
        let outcome: PlaceMarket.RentOutcome? = store.act { (e: inout GameEngine) -> PlaceMarket.RentOutcome? in
            guard let o = e.placeOffers().first(where: { (x: PlaceMarket.Offer) -> Bool in x.id == offerID }) else { return nil }
            return e.takePlace(companyID: payer, offer: o, buy: isBuy, receiptCompanyID: payer)
        } ?? nil
        switch outcome?.result {
        case .ok?:
            tab = .rented
            landing = true
            let lines: [MBReceiptLine] = s.lines.map { (l: StayLine) -> MBReceiptLine in MBReceiptLine(id: l.id, name: l.name, amount: l.amount) }
            let reference: String = outcome?.reference ?? ""
            return .paid(MBReceiptSummary(id: reference + s.dateText, app: .airStay, brand: "AirStay", lines: lines, total: s.upfront, totalCaption: "Paid now",
                                          currencyCode: s.currency.country.currencyCode, dateText: s.dateText, reference: reference, targetID: "stay-tab-rented"))
        case .notEnoughCash?:
            return .refused("The company does not have enough cash for that.")
        default:
            return .refused("Not possible.")
        }
    }

    @ViewBuilder private var rentedPage: some View {
        let s = store.summary("stay.rented") { AirStayRentedSummary.make($0) }
        if let s {
            MBScroll {
                if s.rows.isEmpty {
                    MBEmptyState(drawing: .emptyRentals, title: "None of your companies rents a place.", actionTitle: "Explore places", action: { tab = .explore })
                        .frame(maxWidth: .infinity, minHeight: 360)
                        .padding(.top, MB.Space.xxl)
                        .accessibilityIdentifier("empty-rentals")
                } else {
                    MBHeroFigure(label: "Rent a month", amount: s.monthly, currency: s.currency, deltaCaption: s.placesLine)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(MB.Space.l)
                        .mbCard()
                    LazyVStack(spacing: MB.Space.gutter) {
                        ForEach(s.rows) { (r: StayRented) in rentedRow(r) }
                    }
                }
            }
            .accessibilityIdentifier("stay-rented")
        } else {
            skeleton
        }
    }

    private func rentedRow(_ r: StayRented) -> some View {
        let fresh: Bool = !store.messageItemIDs(.airStay, companyID: r.id).isEmpty
        return HStack(spacing: MB.Space.m) {
            if r.atHome {
                MBIconView(.home, size: 26, color: MB.inkSoft)
                    .frame(width: 56, height: 56)
                    .mbWell(radius: MB.Radius.slot)
            } else {
                ArtImage(source: r.photo, size: CGSize(width: 56, height: 56), shape: .rounded(MB.Radius.slot / 56)) {
                    MBIconView(.building, size: 24, color: MB.inkFaint)
                }
                .frame(width: 56, height: 56)
            }
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(r.place).mbText(.name).lineLimit(2)
                Text(r.line).mbText(.caption).lineLimit(2)
                    .id(r.line)
                    .transition(.opacity)
                MBStatusPill(text: r.statusText, state: r.statusState)
                    .id(r.statusText)
                    .transition(.opacity)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .trailing, spacing: MB.Space.xs) {
                if r.showsRent { MBMoney(amount: r.rent, currency: r.currency, role: .rowFigure, kind: .cost) }
                if fresh { MBNewDot() }
            }
            MBRoundButton(icon: .more, label: "Actions for \(r.company)") { acting = StayPick(id: r.id) }
                .accessibilityIdentifier("stay-actions-\(r.id)")
        }
        .padding(MB.Space.m)
        .mbCard(lift: .flat)
        .animation(MBMotion.fade, value: r)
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
                        moveTarget = 0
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
            msg = "The building is sold at today's value and the mortgage is paid off: \(cur.tidyShort(q.proceeds)) comes back to the company"
            msg += q.shortfall > 0 ? ", but the mortgage is more than the building is worth, so the company pays the \(cur.tidyShort(q.shortfall)) difference." : "."
        } else {
            msg = "The lease ends and the deposit of \(cur.tidyShort(q.proceeds)) comes back to the company. The fit-out you paid for is not refunded."
        }
        pending = PendingAction(title: "Work from home again?", message: msg + " Everyone works from home; a team of four or more loses morale and quality every week.",
                                button: "Move home", destructive: true, tone: .warning, icon: "house") {
            var done = false
            withAnimation(MBMotion.fade) { done = store.act({ $0.giveUpPremises(companyID: id) }) == true }
            if done {
                store.show("Everyone works from home again.", tone: "n")
            } else {
                MBHaptics.play(.refuse)
                store.show("It could not be given up.", tone: "bad")
            }
        }
    }

    @ViewBuilder private func moveSheet(_ from: Int) -> some View {
        let s = store.summary("stay.move.\(from)") { AirStayMoveSummary.make($0, from: from) }
        if let s {
            let chosen: Int = s.targets.contains { (t: StayMoveTarget) -> Bool in t.id == moveTarget } ? moveTarget : s.defaultID
            let canRent: Bool = s.targets.first { (t: StayMoveTarget) -> Bool in t.id == chosen }?.canRent ?? false
            let blocked: String? = canRent ? nil : "Choose a company with the cash for the deposit."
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
                                message: "\(toName) pays the \(t.currency.tidyShort(t.upfrontRent)) deposit and takes over the rent of \(t.currency.tidyShort(t.monthlyRent)) a month; \(fromName) gets its deposit back and is left without a place.".tidyMoney,
                                button: "Move it", alwaysAsk: true, amount: t.upfrontRent, currency: t.currency,
                                risk: "\(fromName) has no place to work in until you rent another one.", tone: .investment, icon: "arrow.left.arrow.right") {
            var result: PlaceMarket.MoveResult?
            withAnimation(MBMotion.fade) { result = store.act({ $0.reassignPlace(from: a, to: b) }) }
            switch result {
            case .ok?:
                moving = nil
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
