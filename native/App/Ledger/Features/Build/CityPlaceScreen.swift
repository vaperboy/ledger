import SwiftUI
import GameCore
import Businesses
import Countries
import Property
import LateGame
import Simulation

struct CityOwnedFacts {
    @MainActor static func of(_ place: CityPlaceRead, _ store: GameStore) -> CityOwnedFacts? {
        guard place.status == .mine, let e = store.engine else { return nil }
        let ref: AssetRef? = e.state.cityRecord(placeID: place.id)?.ref
        var out = CityOwnedFacts(ref: ref, noun: CityMapText.kind(place.place.kind).lowercased(), worth: Double(place.buildingValue + place.landValue))
        guard let ref else { return out }
        if ref.kind == .building, let built = e.buildBuilding(ref.id) {
            out.worth = built.value
            switch built.usage {
            case .townTenants, .rentedToPlayer: out.rentIn = built.monthlyRent
            default: break
            }
            out.lived = built.usage == .livedIn
            out.rented = out.rentIn > 0
        }
        if let company = e.state.holdings.record(ref)?.usedBy {
            out.companyID = company
            out.company = e.state.company(company)?.name
        }
        out.owned = place.holder?.tenure != .lease
        return out
    }

    var ref: AssetRef?
    var noun: String
    var worth: Double
    var rentIn: Double = 0
    var company: String?
    var companyID: Int?
    var owned = true
    var lived = false
    var rented = false
}

extension GameStore {
    func businessUsing(_ ref: AssetRef) -> Int? {
        guard let e = engine, let company = e.state.holdings.record(ref)?.usedBy,
              e.locationLines(companyID: company).contains(where: { $0.building == ref }) else { return nil }
        return company
    }
}

struct PlotPlaceRecords: View {
    var key: CityKey
    var placeID: String
    @Environment(GameStore.self) private var store

    var body: some View {
        if let read = store.cityMapSummary(key)?.read, let place = read.place(placeID) {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                CityNeighbourActions(town: key, place: place)
                if !place.allowed.isEmpty { BuildNote(text: "Allowed here: \(place.allowed.joined(separator: ", ")).") }
                if let reputation = store.engine?.state.areaReputationRead(cityID: key.cityID, countryCode: key.countryCode) {
                    CityReputationRows(read: reputation)
                }
                PlaceLandSection(place: place, read: read, protect: false)
                if place.place.starter { BuildNote(text: CityPlaceWords.starter(mine: true)) }
            }
        }
    }
}

struct CityPlaceScreen: View {
    var countryCode: String
    var cityID: String
    var placeID: String
    var full = false
    var premises: AssetRef? = nil
    @State private var showsMore = false
    @State private var selling: PlotToDress?
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online: OnlineSession?
    @State private var sending = false
    @State private var cityRetry: (() -> Void)?

    private var key: CityKey { CityKey(countryCode: countryCode, cityID: cityID) }

    var body: some View {
        if let premises {
            if let company = store.businessUsing(premises) {
                BusinessPlacePage(companyID: company, buildingID: premises.id)
            } else {
                unmapped(premises)
            }
        } else if let shop = businessHere {
            BusinessPlacePage(companyID: shop.company, buildingID: shop.building)
        } else {
            mapped
        }
    }

    private var businessHere: (company: Int, building: Int)? {
        guard let e = store.engine, e.homeKey(cityPlaceID: placeID) == nil, let ref = e.state.cityRecord(placeID: placeID)?.ref,
              let company = store.businessUsing(ref) else { return nil }
        return (company, ref.id)
    }

    private func unmapped(_ ref: AssetRef) -> some View {
        MBScroll {
            if let place = store.engine.flatMap({ PremisesPlace.find(ref, $0) }) {
                UnmappedPlacePage(place: place)
            } else {
                MBEmptyState.nothingYet(title: "You no longer own this building.")
            }
        }
        .buildPage()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("city-place-page")
    }

    @ViewBuilder private var mapped: some View {
        let held: CityMapSummary? = store.cityMapSummary(key)
        let plot: BuildPlotRead? = held?.read?.place(placeID).flatMap { ownPlot($0) }
        if let plot {
            PlotScreen(plotID: plot.id)
                .task { await CityShared.shared.load(key) }
        } else {
            page(held)
        }
    }

    private func page(_ held: CityMapSummary?) -> some View {
        let place: CityPlaceRead? = held?.read?.place(placeID)
        let mine: CityOwnedFacts? = place.flatMap { CityOwnedFacts.of($0, store) }
        return VStack(spacing: 0) {
            if showsMore {
                PlacePageHeader(title: "More about this place", subtitle: place?.place.address ?? "")
            } else {
                PlacePageHeader(title: mine.map { "Your \($0.noun)" } ?? place?.place.address ?? "Place", subtitle: mine == nil ? "" : place?.place.address ?? "")
            }
            MBScroll(lazy: false) {
                if let held, let read = held.read, let place {
                    VStack(alignment: .leading, spacing: MB.Space.m) {
                        if showsMore {
                            CityPlaceMore(key: key, placeID: placeID)
                        } else if isCityLand(place) {
                            plotDetails(place, shared: held.shared)
                            moreRow
                        } else {
                            main(place, read: read, held: held, mine: mine)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    BuildNote(text: "This place is not on the map right now.")
                }
            }
        }
        .buildPage()
        .mbBack(showsMore ? { showsMore = false } : nil)
        .swipeBackEnabled(canStep: { showsMore }, step: { showsMore = false })
        .accessibilityIdentifier("city-place-page")
        .task { await CityShared.shared.load(key) }
        .mbSheet(item: $selling, title: { (_: PlotToDress) -> String in "Sell it" }, detent: .page) { (p: PlotToDress) in
            TradeListingEditor(target: .property(p.plot), listed: {}).environment(store)
        }
        .closesOnRetap(of: .build) { showsMore = false }
    }

    private var moreRow: some View {
        PlaceLinkRow(icon: .info, title: "More about this place", detail: "Prices nearby, good and bad", identifier: "city-more-place") { showsMore = true }
    }

    @ViewBuilder private func main(_ place: CityPlaceRead, read: CityMapRead, held: CityMapSummary, mine: CityOwnedFacts?) -> some View {
        PlaceArtLayer(key: .city(place.id)) { Color.clear }
            .frame(height: 220)
            .clipShape(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous))
        PlaceHeadline(title: headline(place, mine: mine), sentence: sentence(place, held: held, mine: mine))
        if let mine {
            PlaceFacts(facts: [PlaceFact(value: district(place), label: "the district"),
                               PlaceFact(value: "\(place.place.floorM2) m\u{00B2}", label: "floor space"),
                               PlaceFact(value: held.currency.amount(mine.worth), label: "worth now")])
            HStack {
                Text("Rent coming in a month").mbFace(15, 500, MB.inkSoft)
                Spacer(minLength: MB.Space.s)
                Text(held.currency.amount(mine.rentIn)).mbFace(15, 800, MB.ink, .figure)
            }
            .accessibilityElement(children: .combine)
        } else {
            PlaceFacts(facts: [PlaceFact(value: place.place.floorM2 > 0 ? "\(place.place.floorM2) m\u{00B2}" : "\(place.place.landM2) m\u{00B2}",
                                         label: "\(place.place.floorM2 > 0 ? "floor" : "land"), \(district(place))"),
                               PlaceFact(value: place.place.floorM2 > 0 ? "\(place.customerCapacity)" : place.place.kind == .house ? "\(place.place.residents())" : "-",
                                         label: place.place.kind == .house ? "live here" : "customers fit"),
                               PlaceFact(value: place.place.footfall.formatted(), label: "people pass a day")])
        }
        if let cityRetry { MBEmptyState.error(title: CityWords.unreachable, retry: cityRetry) }
        actions(place, held: held)
        if mine == nil {
            CityReasonList(reasons: Array(store.cityWhy(read, placeID: placeID).prefix(3)))
        }
        VStack(spacing: 0) {
            if let mine, let ref = mine.ref, ref.kind != .plot, store.engine?.homeKey(cityPlaceID: place.id) == nil, store.engine?.buildBuilding(ref.id) != nil {
                PlaceLinkRow(icon: .building, title: "Open the building", detail: "Floors, rent, who works here, sell it", identifier: "city-open-property") {
                    store.push(.building(ref.id))
                }
            }
            if place.place.residents() > 0 {
                PlaceLinkRow(icon: .team, title: "Who lives here", detail: Figures.counted(place.place.residents(), "person", "people"), identifier: "city-page-residents") {
                    store.push(.cityResidents(placeID: place.id))
                }
            }
            moreRow
        }
    }

    private func district(_ place: CityPlaceRead) -> String {
        place.zoneName.isEmpty ? place.place.area.name() : place.zoneName
    }

    private func headline(_ place: CityPlaceRead, mine: CityOwnedFacts?) -> String {
        if let mine {
            if let company = mine.company { return "\(company) works here." }
            switch mine.ref.map({ PlaceHolding.letting($0, store) }) ?? .empty {
            case .listedForRent: return "Waiting for a tenant."
            case .rentedOut: return "It is rented out."
            case .listedForSale: return "It is for sale."
            case .empty, .business: break
            }
            if place.holder?.askPrice != nil { return "It is for sale." }
            if mine.lived { return "You live here." }
            if mine.rented { return "It is rented out." }
            return "It stands empty."
        }
        if place.status == .free { return CityPlaceWords.state(place) }
        let first: String = PlaceSentences.first(place.holder?.name ?? "A player")
        if place.holder?.askPrice != nil { return "\(first) sells this \(CityMapText.kind(place.place.kind).lowercased())." }
        if let offer = place.offer { return offer.isSale ? "\(offer.landlord) sells this." : "\(offer.landlord) rents this out." }
        return "This \(CityMapText.kind(place.place.kind).lowercased()) is in use."
    }

    private func sentence(_ place: CityPlaceRead, held: CityMapSummary, mine: CityOwnedFacts?) -> String {
        if let mine {
            if mine.company != nil { return mine.owned ? "You own the place, so it pays no rent." : "You rent it for \(held.currency.amount(Double(place.monthlyRent))) a month." }
            switch mine.ref.map({ PlaceHolding.letting($0, store) }) ?? .empty {
            case .listedForRent(let row): return "You own it. You ask \(store.unitPrice(row.unitPrice)) a month."
            case .listedForSale(let row): return "You own it. You ask \(store.unitPrice(row.unitPrice))\(PlaceHolding.against(row))."
            case .empty, .rentedOut, .business: break
            }
            if let ask = place.holder?.askPrice { return "You ask \(held.currency.amount(Double(ask)))." }
            return mine.owned ? "You own it." : "You rent it."
        }
        if place.status == .free { return "" }
        return [place.holder?.name, place.holder?.company].compactMap { $0 }.joined(separator: ", ")
    }

    private func ownPlot(_ place: CityPlaceRead) -> BuildPlotRead? {
        guard place.status == .mine, let ref = store.engine?.state.cityRecord(placeID: place.id)?.ref, ref.kind == .plot else { return nil }
        return store.buildPlotNow(ref.id)
    }

    private func isCityLand(_ place: CityPlaceRead) -> Bool {
        place.status == .free && place.place.floorM2 == 0 && place.offer == nil
    }

    @ViewBuilder private func plotDetails(_ place: CityPlaceRead, shared: Bool) -> some View {
        let seekers: [CityHomeSeeker] = store.citySeekers(placeID: place.id)
        let flats: Bool = !seekers.isEmpty && PlotFit.refusal(.apartments, at: place.place, country: countryCode, city: cityID) == nil
        let money: String = store.cityMapSummary(key)?.currency.amount(Double(place.price)) ?? ""
        PlotBanner(placeID: place.id, squareMetres: Double(place.place.landM2),
                   pieces: store.engine?.plotDressing(placeID: place.id, area: place.place.area) ?? [], narrow: place.place.area == .oldTown)
        PlaceHeadline(title: place.place.address, sentence: "Free plot, \(place.place.landM2) m\u{00B2}. Price \(money)." + (flats ? " Flats would do best here." : ""))
        PlaceMarketStrip(placeID: place.id, countryCode: countryCode, rent: false, land: true, yours: Double(place.price), yoursWhat: "This plot", sales: true)
        if !seekers.isEmpty { CitySeekerList(place: place, seekers: seekers) }
        if let read = store.cityMapSummary(key)?.read {
            let reasons: [CityReason] = store.cityWhy(read, placeID: place.id)
            if !reasons.isEmpty {
                Text("Good and bad").mbFace(15, 800, MB.brass).accessibilityAddTraits(.isHeader)
                CityReasonList(reasons: reasons)
            }
            PlaceLandSection(place: place, read: read, protect: false)
        }
        let reserved: String? = store.engine.flatMap { CityPlaceWords.reservedRefusal($0, place) }
        if let reserved { BuildNote(text: reserved) }
        Button("Buy for \(money)") { openPurchase(place, shared: shared) }
            .buttonStyle(BuildButtonStyle())
            .disabled(reserved != nil)
            .accessibilityIdentifier("city-buy")
    }

    @ViewBuilder private func actions(_ place: CityPlaceRead, held: CityMapSummary) -> some View {
        if place.status == .taken { FriendHomeDoor(placeID: place.id) }
        if place.status == .mine {
            own(place)
        } else if let offer = place.offer {
            Button(offer.isSale ? "See the sale" : "See it in AirStay") { store.openApp(.airStay, request: .airStayListing(offer.offerID)) }
                .buttonStyle(BuildButtonStyle())
                .accessibilityIdentifier("city-offer")
        } else if place.status == .free {
            free(place, held: held)
        } else if let ask = place.holder?.askPrice {
            Button("Buy for \(held.currency.amount(Double(ask)))") { deal(.buy, place: place, price: ask, currency: held.currency) }
                .buttonStyle(BuildButtonStyle())
                .disabled(sending || !(held.shared || online?.isGuest == true))
                .accessibilityIdentifier("city-buy-player")
        } else {
            BuildNote(text: "This place is in use. It is not for sale or rent.")
        }
    }

    @ViewBuilder private func own(_ place: CityPlaceRead) -> some View {
        HomeEntry.mapCard(cityPlaceID: place.id)
        if let ref = store.engine?.state.cityRecord(placeID: place.id)?.ref {
            let holding: PlaceHolding = PlaceHolding.letting(ref, store)
            if ref.kind != .building, let row = store.publishedListing(ref) { PublishedPlaceCard(row: row) }
            FrozenNotice(asset: ref)
            PlaceHoldingActions(state: holding)
            if canLet(ref) || isLet(ref) {
                Button("Let it out in AirStay") { store.openApp(.airStay, request: .airStayLetting(AirStayLettingsPage.placeFocus(ref.id))) }
                    .buttonStyle(BuildButtonStyle(kind: .outline))
                    .accessibilityIdentifier("city-let")
                if ref.kind == .building {
                    Button("Sell it") { selling = PlotToDress(plot: ref) }
                        .buttonStyle(BuildButtonStyle(kind: .outline))
                        .disabled(store.engine?.frozenReason(ref) != nil)
                        .accessibilityIdentifier("premises-sell")
                }
            }
            if place.holder?.askPrice != nil {
                Button("Stop selling") { stopSelling(ref) }
                    .buttonStyle(BuildButtonStyle(kind: .outline))
                    .accessibilityIdentifier("city-stop-selling")
            }
        } else {
            BuildNote(text: "This place is held in your name online.")
        }
    }

    private func canLet(_ ref: AssetRef) -> Bool {
        store.engine?.placeLettables().contains { (p: PlaceLettable) -> Bool in p.ref == ref && p.block == nil } ?? false
    }

    private func isLet(_ ref: AssetRef) -> Bool {
        ref.kind == .building && (store.engine?.rentOffer(ref) != nil || store.engine?.placeLease(ref) != nil)
    }

    @ViewBuilder private func free(_ place: CityPlaceRead, held: CityMapSummary) -> some View {
        let companies: [Company] = store.engine.flatMap { (e: GameEngine) -> [Company]? in
            e.cityProfile(cityID: cityID, countryCode: countryCode).map { e.cityCompanies(for: place.place, in: $0) }
        } ?? []
        let reserved: String? = store.engine.flatMap { CityPlaceWords.reservedRefusal($0, place) }
        if let reserved { BuildNote(text: reserved) }
        if place.place.kind == .house && !isCityLand(place) || place.place.floorM2 == 0 && !isCityLand(place) {
            Button(place.place.floorM2 == 0 ? "See price" : "Buy for \(held.currency.amount(Double(place.price)))") { openPurchase(place, shared: held.shared) }
                .buttonStyle(BuildButtonStyle())
                .disabled(reserved != nil)
                .accessibilityIdentifier("city-buy")
        }
        if place.place.floorM2 > 0 && place.place.kind != .house && companies.isEmpty {
            Button("See it in AirStay") { store.openApp(.airStay, request: .airStayListing("city:" + place.id)) }
                .buttonStyle(BuildButtonStyle(kind: .outline))
                .accessibilityIdentifier("city-airstay")
        }
        ForEach(companies) { (company: Company) in offer(company, place: place, currency: held.currency).disabled(reserved != nil) }
        if companies.isEmpty && CityPlaceWords.suggestsBusiness(place.place.kind, floorM2: place.place.floorM2) {
            BuildNote(text: "No business of yours in this city can use this place. It suits: \(place.place.uses.joined(separator: ", ")).")
            Button("Start a business") { store.push(.newCompany) }
                .buttonStyle(BuildButtonStyle(kind: .outline))
                .accessibilityIdentifier("city-new-company")
        }
    }

    @ViewBuilder private func offer(_ company: Company, place: CityPlaceRead, currency: Currency) -> some View {
        let terms: CityDealTerms? = store.engine?.cityDealTerms(placeID: place.id, companyID: company.id, cityID: cityID, countryCode: countryCode,
                                                               rent: place.monthlyRent, price: place.price)
        if let terms {
            Button("Rent for \(company.name), \(currency.amount(terms.monthlyRent)) a game month") { store.openStayListing("city:" + place.id, companyID: company.id) }
                .buttonStyle(BuildButtonStyle())
                .accessibilityIdentifier("city-rent-\(company.id)")
            if place.place.floorM2 > 0 {
                Button("Buy for \(company.name), \(currency.amount(terms.price))") { deal(.buyFor(company: company.id), place: place, price: place.price, currency: currency) }
                    .buttonStyle(BuildButtonStyle(kind: .outline))
                    .disabled(sending)
                    .accessibilityIdentifier("city-buy-\(company.id)")
                BuildNote(text: "\(currency.amount(terms.toBuy)) now, the rest is a mortgage.")
            }
        }
    }

    private func choice(_ place: CityPlaceRead, price: Int) -> CityPlaceChoice {
        CityPlaceChoice(placeID: place.id, countryCode: countryCode, cityID: cityID, address: place.place.address,
                        monthlyRent: place.monthlyRent, price: price)
    }

    private func openPurchase(_ place: CityPlaceRead, shared: Bool) {
        guard !AccountGate.shared.stops(.cityPlace) else { return }
        store.push(.contractDeal(.cityPlace(choice(place, price: place.price), shared: shared)))
    }

    private func deal(_ order: CityDealOrder, place: CityPlaceRead, price: Int, currency: Currency) {
        guard !sending else { return }
        sending = true
        cityRetry = nil
        let picked: CityPlaceChoice = choice(place, price: price)
        Task { @MainActor in
            defer { sending = false }
            switch await store.cityDeal(order, at: picked, online: online) {
            case .done:
                MBHaptics.play(.outcomeGood)
                store.show("\(picked.address) is yours.", tone: "good")
            case .refused(let why) where why == CityWords.unreachable: cityRetry = { deal(order, place: place, price: price, currency: currency) }
            case .refused(let why): store.show(why, tone: "warn")
            }
        }
    }

    private func stopSelling(_ ref: AssetRef) {
        guard !sending else { return }
        sending = true
        Task { @MainActor in
            defer { sending = false }
            if let why = await store.cityAsk(ref, price: nil) { store.show(why, tone: "warn") }
        }
    }
}

struct CityEmptyNote: View {
    var placeID: String
    @State private var hold: CityMineRead.Hold?

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            if let returns = hold?.returnsAt {
                RealTimeLabel("Empty. Returns to the city on \(RealTimeWords.day(Date(timeIntervalSince1970: returns))).", color: MB.caution, identifier: "city-empty-returns")
            }
            if let rises = hold?.taxRisesAt {
                RealTimeLabel("Tax is rising while empty: next rise on \(RealTimeWords.day(Date(timeIntervalSince1970: rises))).", color: MB.caution, identifier: "city-empty-tax")
            }
        }
        .task(id: placeID) {
            let mine: CityMineRead? = try? await CityShared.shared.service.cityMine()
            hold = mine?.holds.first { (h: CityMineRead.Hold) -> Bool in h.placeID == placeID }
        }
    }
}
