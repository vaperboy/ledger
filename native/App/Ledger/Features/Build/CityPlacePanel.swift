import SwiftUI
import GameCore
import Businesses
import Countries
import Property
import Simulation

struct CityWhy: ScreenSummary {
    var reasons: [CityReason] = []
}

extension GameStore {
    func cityWhy(_ read: CityMapRead, placeID: String) -> [CityReason] {
        let held: CityWhy? = summary("city.why.\(read.countryCode).\(read.cityID).\(placeID).\(CityShared.shared.revision)") { (_: GameEngine) -> CityWhy in
            CityWhy(reasons: CityInsight.reasons(for: placeID, in: read))
        }
        return held?.reasons ?? []
    }
}

enum CityPlaceWords {
    static func heading(_ place: CityPlaceRead) -> String {
        "\(place.status == .free ? "Free " + CityMapText.kind(place.place.kind).lowercased() : CityMapText.kind(place.place.kind)), \(place.place.address)"
    }

    static func size(_ place: CityPlaceRead, currency: Currency) -> String {
        var parts: [String] = [place.place.floorM2 > 0 ? "\(place.place.floorM2) m\u{00B2}" : "\(place.place.landM2) m\u{00B2} of land"]
        if place.place.floorM2 > 0 { parts.append(place.place.floors == 1 ? "1 floor" : "\(place.place.floors) floors") }
        let figure: String = CityMapText.figure(place, currency: currency)
        if !figure.isEmpty { parts.append(figure) }
        return parts.joined(separator: ", ")
    }
}

struct CityReasonList: View {
    var reasons: [CityReason]

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            ForEach(Array(reasons.enumerated()), id: \.offset) { (_: Int, reason: CityReason) in
                HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                    MBIconView(reason.good ? .check : .close, size: MB.Icon.s, color: reason.good ? MB.gain : MB.loss)
                    Text(reason.text).mbFace(13, 500, MB.ink).fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .accessibilityIdentifier("city-reasons")
    }
}

struct CityPlacePanel: View {
    var summary: CityMapSummary
    var place: CityPlaceRead
    var choose: ((CityPlaceChoice) -> Void)?
    var close: () -> Void
    @Environment(GameStore.self) private var store

    var body: some View {
        if choose == nil, place.status == .mine, let own = store.engine?.buildingFloors(placeID: place.id) {
            OwnBuildingCard(read: own, areaName: place.zoneName.isEmpty ? place.place.area.name() : place.zoneName,
                            open: { store.push(.ownBuilding(place.id, .floors)) },
                            details: { store.push(.cityPlace(countryCode: summary.read?.countryCode ?? "", cityID: summary.read?.cityID ?? "", placeID: place.id)) },
                            close: close)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("city-place")
        } else {
            general
        }
    }

    private var general: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            title
            if let read = summary.read, place.status == .taken { CityPlaceStory(read: read, place: place, currency: summary.currency) }
            if let read = summary.read { CityReasonList(reasons: Array(store.cityWhy(read, placeID: place.id).prefix(3))) }
            if place.place.residents() > 0 { residents }
            if choose != nil {
                chooser
            } else {
                Button(place.status == .free ? (place.place.floorM2 > 0 ? "See the place" : "See the plot") : "Open") {
                    store.push(.cityPlace(countryCode: summary.read?.countryCode ?? "", cityID: summary.read?.cityID ?? "", placeID: place.id))
                }
                .buttonStyle(BuildButtonStyle())
                .accessibilityIdentifier("city-see")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("city-place")
    }

    private var residents: some View {
        Button("Who lives here") { store.push(.cityResidents(placeID: place.id)) }
            .buttonStyle(BuildButtonStyle(kind: .outline))
            .accessibilityIdentifier("city-residents")
    }

    private var title: some View {
        HStack(alignment: .top, spacing: MB.Space.s) {
            VStack(alignment: .leading, spacing: 0) {
                Text(CityPlaceWords.heading(place)).mbFace(17, 800, MB.ink, .title).lineLimit(2)
                Text(CityPlaceWords.size(place, currency: summary.currency)).mbFace(12, 500, MB.inkSoft).lineLimit(2)
                Text(CityMapText.state(place)).mbFace(12, 700, place.status == .mine ? MB.gain : MB.ink).lineLimit(2)
            }
            Spacer(minLength: MB.Space.s)
            Button(action: close) {
                MBIconView(.close, size: MB.Icon.m, color: MB.ink)
                    .frame(width: MB.Space.touch, height: MB.Space.touch)
                    .contentShape(Rectangle())
            }
            .buttonStyle(MBPressStyle())
            .accessibilityLabel("Close")
            .accessibilityIdentifier("city-place-close")
        }
    }

    @ViewBuilder private var chooser: some View {
        if place.status == .free {
            Button("Choose this place") {
                choose?(CityPlaceChoice(placeID: place.id, countryCode: summary.read?.countryCode ?? "", cityID: summary.read?.cityID ?? "",
                                        address: place.place.address, monthlyRent: place.monthlyRent, price: place.price))
            }
            .buttonStyle(BuildButtonStyle())
            .accessibilityIdentifier("city-choose")
        } else {
            BuildNote(text: "This place is taken. Pick a free one.")
        }
    }
}

struct CityPlaceScreen: View {
    var countryCode: String
    var cityID: String
    var placeID: String
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online: OnlineSession?
    @State private var sending = false
    @State private var letting = false
    @State private var renovating: String?

    private var key: CityKey { CityKey(countryCode: countryCode, cityID: cityID) }

    var body: some View {
        let held: CityMapSummary? = store.cityMapSummary(key)
        VStack(spacing: 0) {
            BuildHeader(title: held?.read?.place(placeID)?.place.address ?? "Place")
            MBScroll(lazy: false) {
                if let held, let read = held.read, let place = read.place(placeID) {
                    VStack(alignment: .leading, spacing: MB.Space.m) {
                        PlaceArtLayer(key: .city(place.id)) { EmptyView() }
                            .frame(height: 180)
                            .clipShape(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous))
                        facts(place, currency: held.currency)
                        if place.status == .taken { CityPlaceStory(read: read, place: place, currency: held.currency) }
                        renovation(read, key: key)
                        CityReasonList(reasons: store.cityWhy(read, placeID: placeID))
                        if place.place.residents() > 0 {
                            Button("Who lives here") { store.push(.cityResidents(placeID: place.id)) }
                                .buttonStyle(BuildButtonStyle(kind: .outline))
                                .accessibilityIdentifier("city-page-residents")
                        }
                        actions(place, held: held)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, MB.Space.page)
                } else {
                    BuildNote(text: "This place is not on the map right now.")
                }
            }
        }
        .buildPage()
        .accessibilityIdentifier("city-place-page")
        .mbSheet(isPresented: $letting, title: "Let out a place", detent: .page) { lettingSheet }
        .task { await CityShared.shared.load(key) }
        .navigationDestination(item: $renovating) { (id: String) in HomeFlipPage(flipID: id, country: countryCode) }
    }

    @ViewBuilder private func renovation(_ read: CityMapRead, key: CityKey) -> some View {
        if let flip = CityFlips.shared.placed(key: key, homeCity: store.engine?.state.player.cityID ?? "", places: read.places)[placeID] {
            BuildNote(text: "Your renovation: \(flip.title), \(HomeFlipStage.of(flip).rawValue.lowercased()).")
            Button("Open your renovation") { renovating = flip.id }
                .buttonStyle(BuildButtonStyle())
                .accessibilityIdentifier("city-renovation")
        }
    }

    @ViewBuilder private var lettingSheet: some View {
        if let ref = store.engine?.state.cityRecord(placeID: placeID)?.ref {
            TradeListingEditor(target: .place(ref), listed: { letting = false })
        }
    }

    private func facts(_ place: CityPlaceRead, currency: Currency) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text(CityPlaceWords.heading(place)).mbFace(17, 800, MB.ink, .title)
            Text("\(place.zoneName.isEmpty ? place.place.area.name() : place.zoneName). \(CityMapText.state(place)).").mbFace(13, 500, MB.inkSoft)
            LazyVGrid(columns: [GridItem(.flexible(), alignment: .leading), GridItem(.flexible(), alignment: .leading), GridItem(.flexible(), alignment: .leading)], alignment: .leading, spacing: MB.Space.s) {
                figure(place.place.floorM2 > 0 ? "\(place.place.floorM2) m\u{00B2}" : "\(place.place.landM2) m\u{00B2}", place.place.floorM2 > 0 ? "floor space" : "land")
                figure("\(place.customerCapacity)", "customers fit")
                figure("\(place.place.footfall)", "pass a day")
                figure(currency.compact(Double(place.landValue)), "land about")
                figure(currency.compact(Double(place.buildingValue)), "building about")
                figure(currency.compact(Double(place.monthlyLandTax)), "land tax a month")
            }
            if !place.allowed.isEmpty { BuildNote(text: "Allowed here: \(place.allowed.joined(separator: ", ")).") }
        }
    }

    private func figure(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(value).mbFace(14, 800, MB.ink, .figure).lineLimit(1).minimumScaleFactor(0.7)
            Text(label).mbFace(11, 600, MB.inkSoft).lineLimit(1).minimumScaleFactor(0.8)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func actions(_ place: CityPlaceRead, held: CityMapSummary) -> some View {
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
                .disabled(sending || !held.shared)
                .accessibilityIdentifier("city-buy-player")
        } else {
            BuildNote(text: "This place is in use. It is not for sale or rent.")
        }
    }

    @ViewBuilder private func own(_ place: CityPlaceRead) -> some View {
        HomeEntry.mapCard(cityPlaceID: place.id)
        if let ref = store.engine?.state.cityRecord(placeID: place.id)?.ref {
            if let row = store.publishedListing(ref) { PublishedPlaceCard(row: row) }
            if let company = store.engine?.state.holdings.record(ref)?.usedBy {
                Button("Go inside") { store.openCompany(company) }
                    .buttonStyle(BuildButtonStyle())
                    .accessibilityIdentifier("city-open-company")
            } else if ref.kind == .building && store.engine?.buildBuilding(ref.id)?.kind == .house {
                Button("Go inside") { store.openHome(buildingID: ref.id) }
                    .buttonStyle(BuildButtonStyle())
                    .accessibilityIdentifier("city-open-home")
            }
            Button("Open the property") {
                if ref.kind == .building, store.engine?.home(buildingID: ref.id) != nil {
                    store.openHome(buildingID: ref.id)
                } else {
                    store.push(ref.kind == .plot ? .plot(ref.id) : .building(ref.id))
                }
            }
                .buttonStyle(BuildButtonStyle(kind: .outline))
                .accessibilityIdentifier("city-open-property")
            if canLet(ref) {
                Button("Let it out in AirStay") { letting = true }
                    .buttonStyle(BuildButtonStyle(kind: .outline))
                    .accessibilityIdentifier("city-let")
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

    @ViewBuilder private func free(_ place: CityPlaceRead, held: CityMapSummary) -> some View {
        let companies: [Company] = store.engine.flatMap { (e: GameEngine) -> [Company]? in
            e.cityProfile(cityID: cityID, countryCode: countryCode).map { e.cityCompanies(for: place.place, in: $0) }
        } ?? []
        if place.place.floorM2 == 0 || place.place.kind == .house {
            Button("Buy for \(held.currency.amount(Double(place.price)))") { store.push(.contractDeal(.cityPlace(choice(place, price: place.price), shared: held.shared))) }
                .buttonStyle(BuildButtonStyle())
                .accessibilityIdentifier("city-buy")
        }
        if place.place.floorM2 > 0 && place.place.kind != .house {
            Button("See it in AirStay") { store.openApp(.airStay, request: .airStayListing("city:" + place.id)) }
                .buttonStyle(BuildButtonStyle(kind: .outline))
                .accessibilityIdentifier("city-airstay")
        }
        ForEach(companies) { (company: Company) in offer(company, place: place, currency: held.currency) }
        if companies.isEmpty && place.place.floorM2 > 0 {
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
            Button("Rent for \(company.name), \(currency.amount(terms.monthlyRent)) a month") { deal(.rent(company: company.id, replacing: false), place: place, price: place.price, currency: currency) }
                .buttonStyle(BuildButtonStyle())
                .disabled(sending)
                .accessibilityIdentifier("city-rent-\(company.id)")
            BuildNote(text: "\(currency.amount(terms.toRent)) now for the deposit and fit-out.")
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

    private func deal(_ order: CityDealOrder, place: CityPlaceRead, price: Int, currency: Currency) {
        guard !sending else { return }
        sending = true
        let picked: CityPlaceChoice = choice(place, price: price)
        Task { @MainActor in
            defer { sending = false }
            switch await store.cityDeal(order, at: picked, online: online) {
            case .done:
                MBHaptics.play(.outcomeGood)
                store.show("\(picked.address) is yours.", tone: "good")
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
