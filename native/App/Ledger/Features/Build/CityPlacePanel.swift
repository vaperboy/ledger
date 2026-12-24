import SwiftUI
import GameCore
import Businesses
import Countries
import Property
import Simulation

struct CityPlacePanel: View {
    var summary: CityMapSummary
    var place: CityPlaceRead
    var choose: ((CityPlaceChoice) -> Void)?
    var close: () -> Void
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online: OnlineSession?
    @State private var sending = false
    @State private var letting = false

    private var currency: Currency { summary.currency }
    private var countryCode: String { summary.read?.countryCode ?? "" }
    private var cityID: String { summary.read?.cityID ?? "" }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            title
            figures
            ScrollView {
                VStack(alignment: .leading, spacing: MB.Space.s) { actions }
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: 168)
            .scrollBounceBehavior(.basedOnSize)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("city-place")
        .mbSheet(isPresented: $letting, title: "Let out a place", detent: .full) { lettingSheet }
    }

    @ViewBuilder private var lettingSheet: some View {
        if let ref = store.engine?.state.cityRecord(placeID: place.id)?.ref {
            TradeListingEditor(target: .place(ref), listed: { letting = false })
        }
    }

    private var title: some View {
        HStack(alignment: .top, spacing: MB.Space.s) {
            VStack(alignment: .leading, spacing: 0) {
                Text(place.place.address).mbFace(17, 800, MB.ink, .title).lineLimit(2)
                Text("\(place.place.area.name()), \(CityMapText.kind(place.place.kind).lowercased())").mbFace(12, 500, MB.inkSoft)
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

    private var figures: some View {
        LazyVGrid(columns: [GridItem(.flexible(), alignment: .leading), GridItem(.flexible(), alignment: .leading), GridItem(.flexible(), alignment: .leading)], alignment: .leading, spacing: MB.Space.xs) {
            figure(place.place.floorM2 > 0 ? "\(place.place.floorM2) m\u{00B2}" : "\(place.place.landM2) m\u{00B2}", place.place.floorM2 > 0 ? "floor space" : "land")
            figure("\(place.customerCapacity)", "customers fit")
            figure("\(place.place.footfall)", "pass a day")
            figure(currency.compact(Double(place.landValue)), "land about")
            figure(currency.compact(Double(place.buildingValue)), "building about")
            figure(currency.compact(Double(place.monthlyLandTax)), "land tax a month")
        }
    }

    private func figure(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(value).mbFace(14, 800, MB.ink, .figure).lineLimit(1).minimumScaleFactor(0.7)
            Text(label).mbFace(11, 600, MB.inkSoft).lineLimit(1).minimumScaleFactor(0.8)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var actions: some View {
        if choose != nil {
            chooser
        } else if place.status == .mine {
            own
        } else if let offer = place.offer {
            Button(offer.isSale ? "See the sale" : "See it in AirStay") { store.openApp(.airStay, request: .airStayListing(offer.offerID)) }
                .buttonStyle(BuildButtonStyle())
                .accessibilityIdentifier("city-offer")
        } else if place.status == .free {
            free
        } else if let ask = place.holder?.askPrice {
            Button("Buy for \(currency.amount(Double(ask)))") { deal(.buy, price: ask) }
                .buttonStyle(BuildButtonStyle())
                .disabled(sending || !summary.shared)
                .accessibilityIdentifier("city-buy-player")
        } else {
            BuildNote(text: "This place is in use. It is not for sale or rent.")
        }
    }

    @ViewBuilder private var chooser: some View {
        if place.status == .free {
            Button("Choose this place") {
                choose?(choice(price: place.price))
            }
            .buttonStyle(BuildButtonStyle())
            .accessibilityIdentifier("city-choose")
        } else {
            BuildNote(text: "This place is taken. Pick a free one.")
        }
    }

    @ViewBuilder private var own: some View {
        if let ref = store.engine?.state.cityRecord(placeID: place.id)?.ref {
            HomeEntry.mapCard(cityPlaceID: place.id)
            if let company = store.engine?.state.holdings.record(ref)?.usedBy {
                Button("Open the business") { store.openCompany(company) }
                    .buttonStyle(BuildButtonStyle())
                    .accessibilityIdentifier("city-open-company")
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

    @ViewBuilder private var free: some View {
        let companies: [Company] = store.engine.flatMap { (e: GameEngine) -> [Company]? in
            e.cityProfile(cityID: cityID, countryCode: countryCode).map { e.cityCompanies(for: place.place, in: $0) }
        } ?? []
        if place.place.floorM2 == 0 || place.place.kind == .house {
            Button("Buy for \(currency.amount(Double(place.price)))") { store.push(.contractDeal(.cityPlace(choice(price: place.price), shared: summary.shared))) }
                .buttonStyle(BuildButtonStyle())
                .accessibilityIdentifier("city-buy")
        }
        ForEach(companies) { (company: Company) in offer(company) }
        if companies.isEmpty && place.place.floorM2 > 0 {
            BuildNote(text: "No business of yours in this city can use this place. It suits: \(place.place.uses.joined(separator: ", ")).")
            Button("Start a business") { store.push(.newCompany) }
                .buttonStyle(BuildButtonStyle(kind: .outline))
                .accessibilityIdentifier("city-new-company")
        }
    }

    @ViewBuilder private func offer(_ company: Company) -> some View {
        let terms: CityDealTerms? = store.engine?.cityDealTerms(placeID: place.id, companyID: company.id, cityID: cityID, countryCode: countryCode,
                                                               rent: place.monthlyRent, price: place.price)
        if let terms {
            Button("Rent for \(company.name), \(currency.amount(terms.monthlyRent)) a month") { deal(.rent(company: company.id, replacing: false), price: place.price) }
                .buttonStyle(BuildButtonStyle())
                .disabled(sending)
                .accessibilityIdentifier("city-rent-\(company.id)")
            BuildNote(text: "\(currency.amount(terms.toRent)) now for the deposit and fit-out.")
            if place.place.floorM2 > 0 {
                Button("Buy for \(company.name), \(currency.amount(terms.price))") { deal(.buyFor(company: company.id), price: place.price) }
                    .buttonStyle(BuildButtonStyle(kind: .outline))
                    .disabled(sending)
                    .accessibilityIdentifier("city-buy-\(company.id)")
                BuildNote(text: "\(currency.amount(terms.toBuy)) now, the rest is a mortgage.")
            }
        }
    }

    private func choice(price: Int) -> CityPlaceChoice {
        CityPlaceChoice(placeID: place.id, countryCode: countryCode, cityID: cityID, address: place.place.address,
                        monthlyRent: place.monthlyRent, price: price)
    }

    private func deal(_ order: CityDealOrder, price: Int) {
        guard !sending else { return }
        sending = true
        let picked: CityPlaceChoice = choice(price: price)
        Task { @MainActor in
            defer { sending = false }
            switch await store.cityDeal(order, at: picked, online: online) {
            case .done:
                MBHaptics.play(.success)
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
