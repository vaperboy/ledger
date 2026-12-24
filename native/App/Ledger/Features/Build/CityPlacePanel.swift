import SwiftUI
import GameCore
import Businesses
import Countries
import Property
import Simulation
import OnlineLogic

struct CityPlacePanel: View {
    var summary: CityMapSummary
    var place: CityPlaceRead
    var choose: ((CityPlaceChoice) -> Void)?
    var close: () -> Void
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online: OnlineSession?
    @State private var sending = false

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
            Button("Buy for \(currency.amount(Double(ask)))") { send("city_buy", company: nil, atMost: ask) }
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
                choose?(CityPlaceChoice(placeID: place.id, countryCode: countryCode, cityID: cityID, address: place.place.address,
                                        monthlyRent: place.monthlyRent, price: place.price))
            }
            .buttonStyle(BuildButtonStyle())
            .accessibilityIdentifier("city-choose")
        } else {
            BuildNote(text: "This place is taken. Pick a free one.")
        }
    }

    @ViewBuilder private var own: some View {
        if let ref = store.engine?.state.cityRecord(placeID: place.id)?.ref {
            if let company = store.engine?.state.holdings.record(ref)?.usedBy {
                Button("Open the business") { store.openCompany(company) }
                    .buttonStyle(BuildButtonStyle())
                    .accessibilityIdentifier("city-open-company")
            }
            Button("Open the property") { store.push(ref.kind == .plot ? .plot(ref.id) : .building(ref.id)) }
                .buttonStyle(BuildButtonStyle(kind: .outline))
                .accessibilityIdentifier("city-open-property")
        } else {
            BuildNote(text: "This place is held in your name online.")
        }
    }

    @ViewBuilder private var free: some View {
        let companies: [Company] = store.engine.flatMap { (e: GameEngine) -> [Company]? in
            e.cityProfile(cityID: cityID, countryCode: countryCode).map { e.cityCompanies(for: place.place, in: $0) }
        } ?? []
        if place.place.floorM2 == 0 || place.place.kind == .house {
            Button("Buy for \(currency.amount(Double(place.price)))") { buy() }
                .buttonStyle(BuildButtonStyle())
                .disabled(sending)
                .accessibilityIdentifier("city-buy")
        }
        ForEach(companies) { (company: Company) in deal(company) }
        if companies.isEmpty && place.place.floorM2 > 0 {
            BuildNote(text: "No business of yours in this city can use this place. It suits: \(place.place.uses.joined(separator: ", ")).")
            Button("Start a business") { store.push(.newCompany) }
                .buttonStyle(BuildButtonStyle(kind: .outline))
                .accessibilityIdentifier("city-new-company")
        }
    }

    @ViewBuilder private func deal(_ company: Company) -> some View {
        let terms: CityDealTerms? = store.engine?.cityDealTerms(placeID: place.id, companyID: company.id, cityID: cityID, countryCode: countryCode,
                                                               rent: place.monthlyRent, price: place.price)
        if let terms {
            Button("Rent for \(company.name), \(currency.amount(terms.monthlyRent)) a month") { rent(company.id, buy: false) }
                .buttonStyle(BuildButtonStyle())
                .disabled(sending)
                .accessibilityIdentifier("city-rent-\(company.id)")
            BuildNote(text: "\(currency.amount(terms.toRent)) now for the deposit and fit-out.")
            if place.place.floorM2 > 0 {
                Button("Buy for \(company.name), \(currency.amount(terms.price))") { rent(company.id, buy: true) }
                    .buttonStyle(BuildButtonStyle(kind: .outline))
                    .disabled(sending)
                    .accessibilityIdentifier("city-buy-\(company.id)")
                BuildNote(text: "\(currency.amount(terms.toBuy)) now, the rest is a mortgage.")
            }
        }
    }

    private func buy() {
        if summary.shared {
            send("city_buy", company: nil, atMost: place.price)
            return
        }
        let id = place.id, price = place.price, city = cityID, code = countryCode
        report(store.act { (e: inout GameEngine) -> CityDealResult in e.buyCityPlace(placeID: id, cityID: city, countryCode: code, price: price) })
    }

    private func rent(_ company: Int, buy: Bool) {
        if summary.shared {
            send(buy ? "city_buy" : "city_lease", company: company, atMost: buy ? place.price : nil)
            return
        }
        let id = place.id, amount = buy ? place.price : place.monthlyRent, city = cityID, code = countryCode
        report(store.act { (e: inout GameEngine) -> CityDealResult in
            e.takeCityPlace(placeID: id, companyID: company, cityID: city, countryCode: code, amount: amount, buy: buy, keepOtherPlaces: true)
        })
    }

    private func report(_ result: CityDealResult?) {
        switch result {
        case .done?:
            MBHaptics.play(.success)
            store.show("\(place.place.address) is yours.", tone: "good")
        case .notEnoughCash?: store.show("You do not have enough money for this.", tone: "warn")
        case .taken?: store.show("This place has just been taken.", tone: "warn")
        case .unsuitable?: store.show("This business cannot use this place.", tone: "warn")
        case .refused?: store.show("This deal cannot be made right now.", tone: "warn")
        case nil: break
        }
    }

    static func refusal(_ error: Error) -> String {
        guard case OnlineError.rejected(let why) = error else { return error.localizedDescription }
        switch why {
        case _ where why.contains("place_taken"): return "This place has just been taken."
        case _ where why.contains("price_changed"): return "The price has changed. Look again."
        case _ where why.contains("insufficient_funds"): return "You do not have enough money for this."
        case _ where why.contains("unsuitable_place"): return "This business cannot use this place."
        case _ where why.contains("company_full"): return "This business already has all the places it can."
        case _ where why.contains("in_grace"): return "New players cannot make a purchase this large yet."
        default: return "The city did not accept this."
        }
    }

    private func send(_ op: String, company: Int?, atMost: Int?) {
        guard !sending else { return }
        sending = true
        var args: [String: JSONScalar] = ["place": .string(place.id)]
        if let atMost { args["atMost"] = .number(Double(atMost)) }
        if op == "city_lease", let company { args["company"] = .string("own.\(company)") }
        let deed = CityDeed(placeID: place.id, countryCode: countryCode, cityID: cityID, tenure: op == "city_lease" ? .lease : .own,
                            price: atMost ?? 0, companyID: company)
        let key = CityKey(countryCode: countryCode, cityID: cityID)
        Task { @MainActor in
            defer { sending = false }
            await CityShared.shared.register(store)
            do {
                _ = try await OnlineBackend.shared.runOnce(key: RequestKey.make(), op: op, args: args, device: DeviceIdentity.current)
            } catch {
                store.show(Self.refusal(error), tone: "warn")
                await CityShared.shared.load(key)
                return
            }
            let ref: AssetRef? = store.act { (e: inout GameEngine) -> AssetRef? in e.adoptCityDeed(deed) } ?? nil
            if let ref { try? await OnlineBackend.shared.cityLink(place: deed.placeID, kind: ref.kind == .plot ? "plot" : "building", item: ref.id) }
            await online?.syncMarketMoney(store: store)
            await CityShared.shared.load(key)
            MBHaptics.play(.success)
            store.show("\(place.place.address) is yours.", tone: "good")
        }
    }
}
