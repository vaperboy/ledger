import SwiftUI
import GameCore
import Businesses
import Countries
import Property
import LateGame
import Simulation

struct CityPlaceMore: View {
    var key: CityKey
    var placeID: String
    var business: (company: Int, building: Int)? = nil
    var showsResidents = false
    var closed: () -> Void = {}
    @Environment(GameStore.self) private var store
    @State private var dressing: PlotToDress?
    @State private var renovating: String?

    var body: some View {
        if let held = store.cityMapSummary(key), let read = held.read, let place = read.place(placeID) {
            content(place, read: read, held: held, mine: CityOwnedFacts.of(place, store))
                .mbSheet(item: $dressing, title: { (_: PlotToDress) -> String in "Dress your plot" }, detent: .page) { (p: PlotToDress) in
                    PlotLookPage(plot: p.plot).environment(store)
                }
                .navigationDestination(item: $renovating) { (id: String) in HomeFlipPage(flipID: id, country: key.countryCode) }
        } else {
            BuildNote(text: "This place is not on the map right now.")
        }
    }

    @ViewBuilder private func content(_ place: CityPlaceRead, read: CityMapRead, held: CityMapSummary, mine: CityOwnedFacts?) -> some View {
        let reasons: [CityReason] = store.cityWhy(read, placeID: placeID)
        VStack(alignment: .leading, spacing: MB.Space.m) {
            PlaceHeadline(title: summaryLine(reasons), sentence: valueLine(place, currency: held.currency))
            PlaceFacts(facts: [PlaceFact(value: place.place.floorM2 > 0 ? "\(place.customerCapacity)" : "\(place.place.landM2) m\u{00B2}", label: place.place.floorM2 > 0 ? "customers fit" : "land"),
                               PlaceFact(value: place.place.footfall.formatted(), label: "people pass a day"),
                               PlaceFact(value: held.currency.compact(Double(place.monthlyLandTax)), label: CityPlaceWords.taxLabel(floorM2: place.place.floorM2))])
            if (business != nil || showsResidents) && place.place.residents() > 0 {
                PlaceLinkRow(icon: .team, title: "Who lives here", detail: Figures.counted(place.place.residents(), "person", "people"), identifier: "city-page-residents") {
                    store.push(.cityResidents(placeID: place.id))
                }
            }
            if let ref = mine?.ref, store.engine?.plotLookRead(plot: ref) != nil {
                PlaceLinkRow(icon: .edit, title: "Dress the plot", detail: "Plants, tables, signs and lights", identifier: "city-dress-plot") {
                    dressing = PlotToDress(plot: ref)
                }
            }
            CityNeighbourActions(town: key, place: place)
            if !reasons.isEmpty {
                Text("Good and bad here").mbFace(15, 800, MB.brass).accessibilityAddTraits(.isHeader)
                CityReasonList(reasons: reasons)
            }
            if !place.allowed.isEmpty { BuildNote(text: "Allowed here: \(place.allowed.joined(separator: ", ")).") }
            if mine != nil, let reputation = store.engine?.state.areaReputationRead(cityID: key.cityID, countryCode: key.countryCode) {
                CityReputationRows(read: reputation)
            }
            if place.status == .taken { CityPlaceStory(read: read, place: place, currency: held.currency) }
            if let business {
                if let ref = mine?.ref, mine?.owned == true {
                    BuildNote(text: "To let it out or sell it, move \(mine?.company ?? "the business") out first.")
                    ContractRowsCard(source: .asset(ref))
                }
                PlaceContractSection(companyID: business.company, buildingID: business.building, closed: closed)
            }
            renovation(read)
            if place.status == .free, place.place.floorM2 > 0 { CityStaffingCard(placeID: place.id, town: read.cityName) }
            marketStrips(place)
            PlaceLandSection(place: place, read: read, protect: false)
            if place.place.starter && place.status != .taken {
                BuildNote(text: CityPlaceWords.starter(mine: place.status == .mine))
            }
            if place.status == .free && place.hoardingFee > 0 {
                BuildNote(text: "City fee for holding much of this area: \(held.currency.amount(Double(place.hoardingFee))), included in the price.")
            }
            if place.place.floorM2 == 0 {
                CityDisclosureRow(title: "How land tax works", identifier: "city-tax-rules") { BuildNote(text: CityPlaceWords.taxRules()) }
            }
            FundingPlaceSection(countryCode: key.countryCode, cityID: key.cityID, placeID: placeID, emptyPlot: CityPlaceWords.offersFunding(mine: place.status == .mine, floorM2: place.place.floorM2, ownLand: place.holder?.tenure == .own && place.holder?.companyKey == nil, building: false), mine: place.status == .mine)
            if let holder = place.holder, !holder.mine { AuthorSafetyButton(author: ContentAuthor(kind: .place, ref: place.id, name: holder.name)) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func summaryLine(_ reasons: [CityReason]) -> String {
        let good: CityReason? = reasons.first { $0.good }
        let bad: CityReason? = reasons.first { !$0.good }
        switch (good, bad) {
        case (let good?, let bad?): return "\(good.text), but \(bad.text.lowercased())."
        case (let good?, nil): return "\(good.text)."
        case (nil, let bad?): return "\(bad.text)."
        default: return "About this place"
        }
    }

    private func valueLine(_ place: CityPlaceRead, currency: Currency) -> String {
        if place.place.floorM2 == 0 { return "Land \(currency.amount(Double(place.landValue)))." }
        return "Land \(currency.amount(Double(place.landValue))), building \(currency.amount(Double(place.buildingValue)))."
    }

    @ViewBuilder private func renovation(_ read: CityMapRead) -> some View {
        if let flip = CityFlips.shared.placed(key: key, homeCity: store.engine?.state.player.cityID ?? "", places: read.places)[placeID] {
            BuildNote(text: "Your renovation: \(flip.title), \(HomeFlipStage.of(flip).rawValue.lowercased()).")
            Button("Open your renovation") { renovating = flip.id }
                .buttonStyle(BuildButtonStyle())
                .accessibilityIdentifier("city-renovation")
        }
    }

    @ViewBuilder private func marketStrips(_ place: CityPlaceRead) -> some View {
        let land: Bool = place.place.floorM2 == 0
        if place.status != .mine {
            let price: Double = place.holder?.askPrice.map { Double($0) } ?? Double(place.price)
            PlaceMarketStrip(placeID: place.id, countryCode: key.countryCode, rent: false, land: land, yours: price,
                             yoursWhat: land ? "This plot" : "This place", sales: true)
            if place.status == .free && !land {
                PlaceMarketStrip(placeID: place.id, countryCode: key.countryCode, rent: true, land: false, yours: Double(place.monthlyRent), yoursWhat: "This rent")
            }
        }
    }
}
