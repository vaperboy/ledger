import SwiftUI
import GameCore
import Countries
import Businesses
import Finance
import Property
import Simulation

struct BusinessPlaceSummary: ScreenSummary {
    var exists = true
    var companyName: String = ""
    var tradeID: String = ""
    var countryCode: String = ""
    var cityID: String = ""
    var line: BusinessLocations.Line?
    var address: String = ""
    var subtitle: String = ""
    var floors: Int = 1
    var placeID: String = ""
    var rent: Double = 0
    var deposit: Double = 0
    var seats: Int?
    var full = false
    var monthsLeft: Int?
    var profit: Double?
    var isLast = true
    var flagship = false
    var noPlace: NoPlaceRead?
    var canRent = true
    var currency: Currency

    static func make(_ e: GameEngine, companyID: Int, buildingID: Int?, towns: [String: CityTownState]) -> BusinessPlaceSummary {
        guard let co = e.state.company(companyID) else { return BusinessPlaceSummary(exists: false, currency: e.homeCurrency) }
        let lines: [BusinessLocations.Line] = e.locationLines(companyID: companyID)
        var out = BusinessPlaceSummary(currency: e.homeCurrency)
        out.companyName = co.name
        out.tradeID = co.type
        out.countryCode = co.countryCode
        out.cityID = co.cityID
        out.isLast = lines.count < 2
        guard let line = lines.first(where: { (l: BusinessLocations.Line) -> Bool in buildingID.map { l.building.id == $0 } ?? l.isFlagship }) ?? lines.first else {
            out.noPlace = e.noPlaceRead(companyID: companyID, towns: towns)
            out.canRent = BuildingLookSummary.canRent(e, companyID: companyID)
            return out
        }
        out.line = line
        out.flagship = line.isFlagship
        out.cityID = line.cityID
        let record = e.state.locationRecords(ofBusiness: companyID).first { $0.ref == line.building }
        if let record { out.countryCode = e.state.countryCode(ofBuilding: record, fallback: co.countryCode) }
        let place: CityPlace? = e.cityPlace(of: line.building)
        out.address = place?.address ?? line.title
        out.floors = place?.floors ?? 1
        out.placeID = e.state.cityPlaceID(of: line.building) ?? ""
        let premises = record.map { e.state.premises(of: $0) }
        let landlord: String = premises?.landlord.map { ComputerLandlords.shownName($0, role: .land, countries: e.data.countries) } ?? ""
        if line.owned {
            out.subtitle = "Yours"
        } else if !landlord.isEmpty {
            out.subtitle = "Rented from \(landlord)"
        } else {
            out.subtitle = out.placeID.isEmpty || line.cityName.isEmpty ? "Rented" : "Rented from the City of \(line.cityName)"
        }
        out.rent = line.owned ? 0 : line.monthlyRent
        out.deposit = premises?.deposit ?? 0
        let figures: PlaceFigures? = e.placeFigures(companyID: companyID)[line.id]
        out.seats = figures?.seats
        out.profit = figures?.profit
        out.full = line.isFlagship && (e.operationsFigures(companyID: companyID)?.capacityUse ?? 0) >= 0.95
        if !line.owned, let lease = PremisesLease.lease(e.state, building: line.building) {
            out.monthsLeft = max(0, (lease.endsOnDay ?? lease.termEndDay) - PremisesLease.today(e.state)) / MarketCalendar.monthDays
        }
        return out
    }

    var headline: String {
        guard let line else {
            if noPlace?.atHome == true { return "It works from your home" }
            return canRent ? "This business has no place yet" : "This business needs no place"
        }
        switch line.status {
        case .fittingOut: return "This place is getting ready"
        case .noStaff, .noEquipment: return "This place is closed"
        case .trading: break
        }
        if let profit { return profit < 0 ? "This place loses money" : "This place earns money" }
        return "Your business is here"
    }

    var sentence: String {
        if let line {
            switch line.status {
            case .fittingOut(let weeks): return weeks == 1 ? "It opens in 1 week." : "It opens in \(weeks) weeks."
            case .noStaff(let role): return "It needs a spare \(role.lowercased())."
            case .noEquipment(let name): return "It needs a spare \(name.lowercased())."
            case .trading: return ""
            }
        }
        guard let noPlace else { return "" }
        if noPlace.atHome { return "That costs nothing. With \(noPlace.crowdedFrom) people or more, the team gets unhappy until it moves out." }
        return canRent ? "Find a place, or build your own." : ""
    }
}

struct BusinessPlacePage: View {
    var companyID: Int
    var buildingID: Int? = nil
    @Environment(GameStore.self) private var store
    @State private var improving = false
    @State private var more = false

    var body: some View {
        let towns: [String: CityTownState] = CityShared.shared.states
        let summary: BusinessPlaceSummary? = store.summary("businessPlace.\(companyID).\(buildingID ?? -1)", stamp: "\(CityShared.shared.revision)") { (e: GameEngine) -> BusinessPlaceSummary in
            BusinessPlaceSummary.make(e, companyID: companyID, buildingID: buildingID, towns: towns)
        }
        VStack(spacing: 0) {
            MBScroll(lazy: false) {
                if let summary, summary.exists {
                    VStack(alignment: .leading, spacing: MB.Space.l) {
                        if summary.line != nil { rented(summary) } else { unplaced(summary) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    BuildHeader(title: "Building")
                    BuildNote(text: "This company no longer exists.")
                }
            }
        }
        .buildPage()
        .modifier(CompanyColours(companyID: companyID))
        .accessibilityIdentifier("business-place-page")
        .navigationDestination(isPresented: $improving) { PremisesImprovePage(companyID: companyID) }
        .navigationDestination(isPresented: $more) { BusinessPlaceMorePage(companyID: companyID, buildingID: buildingID) }
    }

    @ViewBuilder private func rented(_ s: BusinessPlaceSummary) -> some View {
        PlacePageHeader(title: s.address, subtitle: s.subtitle, place: "Home")
            .padding(.horizontal, -MB.Space.page)
        picture(s)
        PlaceHeadline(title: s.headline, sentence: s.sentence)
        PlaceFacts(facts: facts(s))
        if s.flagship {
            Button("Improve this place") { improving = true }
                .buttonStyle(BuildButtonStyle())
                .accessibilityIdentifier("place-improve")
        }
        VStack(spacing: 0) {
            if canProtect(s.placeID) {
                PlaceLinkRow(icon: .shield, title: "Protect it", detail: "Alarm, locks, cameras", identifier: "place-protect") {
                    store.push(.cityMeasures(placeID: s.placeID))
                }
            }
            PlaceLinkRow(icon: .exchange, title: "Move or buy", detail: "Find another place, or ask to buy this one", identifier: "places-move") {
                store.openAirStay(companyID: companyID)
            }
            PlaceLinkRow(icon: .info, title: "More about this place", detail: "Good and bad points, the contract, leaving", identifier: "place-more") { more = true }
        }
    }

    private func canProtect(_ placeID: String) -> Bool {
        !placeID.isEmpty && store.engine?.areaRef(placeID: placeID).flatMap { (ref: AssetRef) -> AreaBuildingStatus? in store.engine?.areaStatus(ref) } != nil
    }

    private func picture(_ s: BusinessPlaceSummary) -> some View {
        HStack(alignment: .center, spacing: MB.Space.m) {
            if let line = s.line {
                PlaceArtLayer(key: .look(line.building)) {
                    MBArt(TradeArt.hero(tradeID: s.tradeID, premisesKind: nil, squareMetres: line.squareMetres, companyID: companyID), contentMode: .fit)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 220)
                .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: MB.Space.s) {
                if s.floors > 1 {
                    chip(s.floors == 2 ? "Floor 2" : "Floors 2 to \(s.floors)", "Not yours", on: false)
                }
                chip(s.companyName, s.floors > 1 ? "Street floor" : "The whole place", on: true)
            }
            .frame(maxWidth: 150, alignment: .leading)
        }
    }

    private func chip(_ title: String, _ detail: String, on: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).mbFace(14, 700, MB.ink).lineLimit(2).minimumScaleFactor(0.7)
            Text(detail).mbFace(12, 500, MB.inkSoft).lineLimit(2)
        }
        .padding(MB.Space.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).fill(MBInk(MB.well)))
        .overlay(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).strokeBorder(on ? MB.brass : .clear, lineWidth: MB.Stroke.rim))
        .accessibilityElement(children: .combine)
    }

    private func facts(_ s: BusinessPlaceSummary) -> [PlaceFact] {
        var out: [PlaceFact] = []
        if let line = s.line {
            out.append(line.owned ? PlaceFact(value: "Yours", label: "no rent")
                                  : PlaceFact(value: s.currency.compact(s.rent), label: "rent a month"))
            let size: String = "\(Int(line.squareMetres.rounded())) m\u{00B2}"
            if let seats = s.seats {
                out.append(PlaceFact(value: "\(seats) seats", label: "in \(size)", note: s.full ? "Full" : "", tint: MB.loss))
            } else {
                out.append(PlaceFact(value: size, label: "of space", note: s.full ? "Full" : "", tint: MB.loss))
            }
        }
        if let months = s.monthsLeft {
            out.append(PlaceFact(value: Figures.counted(months, "month", "months"), label: "left on contract"))
        }
        return out
    }

    @ViewBuilder private func unplaced(_ s: BusinessPlaceSummary) -> some View {
        PlaceHero(title: "Building", subtitle: s.companyName, place: "Home") {
            MBArt(TradeArt.hero(tradeID: "", premisesKind: s.noPlace?.atHome == true ? "home" : nil, squareMetres: 120, companyID: companyID))
                .overlay { company }
                .accessibilityHidden(true)
        }
        PlaceHeadline(title: s.headline, sentence: s.sentence)
        if let noPlace = s.noPlace { PlaceFacts(facts: homeFacts(noPlace, currency: s.currency)) }
        if s.canRent {
            Button("Find a place in AirStay") { store.openAirStay(companyID: companyID) }
                .buttonStyle(BuildButtonStyle())
                .accessibilityIdentifier("place-find")
        }
        PlaceLinkRow(icon: .building, title: "Or build your own", detail: "On land you own or buy", identifier: "place-build") { store.push(.findLand(nil)) }
        CompanyCentreLink(cityID: s.cityID)
    }

    @ViewBuilder private var company: some View {
        if let e = store.engine, let co = e.state.company(companyID) {
            let look: BusinessLook = BusinessLook.of(e, co)
            LogoTile(logoID: look.logo, tradeID: co.type, hue: look.banner, mark: "", size: 64)
        }
    }

    private func homeFacts(_ read: NoPlaceRead, currency: Currency) -> [PlaceFact] {
        var out: [PlaceFact] = []
        if read.atHome {
            out.append(PlaceFact(value: currency.compact(0), label: "rent a month", note: "Free"))
            out.append(PlaceFact(value: Figures.counted(read.people, "person", "people"), label: "work there",
                                 note: read.roomFor > 0 ? "Room for \(read.roomFor) more" : "No room for more", tint: read.roomFor > 0 ? MB.gain : MB.loss))
        }
        if let rent = read.cheapestRent {
            out.append(PlaceFact(value: currency.compact(rent), label: "a month to rent a \(read.placeName.lowercased())"))
        }
        return out
    }
}

struct BusinessPlaceMorePage: View {
    var companyID: Int
    var buildingID: Int?
    @Environment(GameStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let towns: [String: CityTownState] = CityShared.shared.states
        let summary: BusinessPlaceSummary? = store.summary("businessPlace.\(companyID).\(buildingID ?? -1)", stamp: "\(CityShared.shared.revision)") { (e: GameEngine) -> BusinessPlaceSummary in
            BusinessPlaceSummary.make(e, companyID: companyID, buildingID: buildingID, towns: towns)
        }
        VStack(spacing: 0) {
            PlacePageHeader(title: "More about this place", subtitle: summary?.address ?? "", place: "Home")
            MBScroll(lazy: false) {
                if let summary, let line = summary.line {
                    VStack(alignment: .leading, spacing: MB.Space.l) {
                        goodAndBad(summary)
                        PlaceContractSection(companyID: companyID, buildingID: line.building.id, closed: { dismiss() })
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    BuildNote(text: "This place is no longer yours.")
                }
            }
        }
        .buildPage()
        .modifier(CompanyColours(companyID: companyID))
    }

    @ViewBuilder private func goodAndBad(_ s: BusinessPlaceSummary) -> some View {
        if !s.placeID.isEmpty, let read = store.cityMapSummary(CityKey(countryCode: s.countryCode, cityID: s.cityID))?.read {
            let reasons: [CityReason] = store.cityWhy(read, placeID: s.placeID)
            if !reasons.isEmpty { CityReasonList(reasons: reasons) }
        }
    }
}

struct PlaceContractSection: View {
    var companyID: Int
    var buildingID: Int
    var closed: () -> Void = {}
    @Environment(GameStore.self) private var store

    var body: some View {
        let towns: [String: CityTownState] = CityShared.shared.states
        let summary: BusinessPlaceSummary? = store.summary("businessPlace.\(companyID).\(buildingID)", stamp: "\(CityShared.shared.revision)") { (e: GameEngine) -> BusinessPlaceSummary in
            BusinessPlaceSummary.make(e, companyID: companyID, buildingID: buildingID, towns: towns)
        }
        VStack(alignment: .leading, spacing: MB.Space.l) {
            if let summary, let line = summary.line {
                MBFigureList(rows: contract(summary, line), identifier: "location-figures")
                FrozenNotice(asset: line.building)
                if !summary.isLast { closing(line.building) }
            }
        }
    }

    private func contract(_ s: BusinessPlaceSummary, _ line: BusinessLocations.Line) -> [MBFigureItem] {
        var rows: [MBFigureItem] = [
            MBFigureItem(label: "Place", value: line.cityName.isEmpty ? line.title : line.cityName),
            MBFigureItem(label: "Size", value: "\(Int(line.squareMetres.rounded())) m\u{00B2}"),
            MBFigureItem(label: line.owned ? "Premises" : "Rent", value: line.owned ? "Owned" : s.currency.compact(line.monthlyRent) + " / month"),
        ]
        if s.deposit > 0 && !line.owned { rows.append(MBFigureItem(label: "Deposit", value: s.currency.compact(s.deposit))) }
        if let months = s.monthsLeft { rows.append(MBFigureItem(label: "Left on contract", value: Figures.counted(months, "month", "months"))) }
        return rows
    }

    @ViewBuilder private func closing(_ building: AssetRef) -> some View {
        if let e = store.engine {
            if case .success(let plan) = e.locationClosurePlan(companyID: companyID, building: building) {
                let cur: Currency = e.homeCurrency
                VStack(alignment: .leading, spacing: MB.Space.s) {
                    Text("Close this location").mbText(.cardTitle, color: MB.inkBright)
                    MBFigureList(rows: [
                        MBFigureItem(label: "Deposit back", value: cur.compact(plan.depositBack)),
                        MBFigureItem(label: "Sale of the building", value: cur.compact(plan.premisesSale)),
                        MBFigureItem(label: "Mortgage repaid", value: cur.compact(plan.mortgageRepaid)),
                        MBFigureItem(label: "Lease exit cost", value: cur.compact(plan.leaseExit)),
                        MBFigureItem(label: "Net", value: cur.change(plan.net, compact: true), tint: MB.change(plan.net)),
                    ], identifier: "location-close-figures")
                    MBConfirmButton(title: "Close", doneTitle: "Closed", tone: .danger, identifier: "location-close") { close(building) }
                }
            } else if case .failure(.unpaidContract) = e.locationClosurePlan(companyID: companyID, building: building) {
                Text(BusinessLocations.CloseRefusal.unpaidContract.text).mbText(.caption, color: MB.caution)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func close(_ building: AssetRef) {
        switch store.act({ (e: inout GameEngine) in e.closeLocation(companyID: companyID, building: building) }) {
        case .success?:
            store.show("The location is closed.", tone: "good")
            closed()
        default: MBHaptics.play(.refuse); store.show("This location cannot be closed.", tone: "warn")
        }
    }
}
