import SwiftUI
import GameCore
import Countries
import Businesses
import Property
import Simulation
import Finance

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
        let key: CityKey? = summary.flatMap { s in s.placeID.isEmpty ? nil : CityKey(countryCode: s.countryCode, cityID: s.cityID) }
        VStack(spacing: 0) {
            MBScroll(lazy: false) {
                if let summary, summary.exists {
                    VStack(alignment: .leading, spacing: MB.Space.l) {
                        if summary.line != nil { placed(summary, map: key.flatMap { store.cityMapSummary($0) }) } else { unplaced(summary) }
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
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("business-place-page")
        .task(id: key?.text ?? "") { if let key { await CityShared.shared.load(key) } }
        .navigationDestination(isPresented: $improving) { PremisesImprovePage(companyID: companyID) }
        .navigationDestination(isPresented: $more) { BusinessPlaceMorePage(companyID: companyID, buildingID: buildingID) }
    }

    @ViewBuilder private func placed(_ s: BusinessPlaceSummary, map: CityMapSummary?) -> some View {
        PlacePageHeader(title: s.address, subtitle: s.subtitle, place: "Home")
            .padding(.horizontal, -MB.Space.page)
        picture(s)
        PlaceHeadline(title: s.headline, sentence: s.sentence)
        if s.situation == .opening { checklist(s) } else { PlaceFacts(facts: facts(s, map: map)) }
        if s.situation == .fine && s.line?.owned == true && s.rentIn > 0 {
            HStack(spacing: MB.Space.s) {
                Text("Rent coming in a month").mbFace(15, 500, MB.inkSoft)
                Spacer(minLength: MB.Space.s)
                Text(s.currency.amount(s.rentIn)).mbFace(15, 800, MB.gain, .figure)
            }
            .accessibilityElement(children: .combine)
        }
        if let line = s.line { FrozenNotice(asset: line.building) }
        buttons(s)
        rows(s)
    }

    private func picture(_ s: BusinessPlaceSummary) -> some View {
        HStack(alignment: .center, spacing: MB.Space.m) {
            if let line = s.line {
                PlaceArtLayer(key: .look(line.building)) {
                    MBArt(TradeArt.hero(tradeID: s.tradeID, premisesKind: store.engine?.tradeInfo(companyID: companyID)?.premisesKind, squareMetres: line.squareMetres, companyID: companyID), contentMode: .fit)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 220)
                .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: MB.Space.s) {
                if s.floors > 1 && s.line?.owned == false {
                    chip(s.floors == 2 ? "Floor 2" : "Floors 2 to \(s.floors)", "Not yours", edge: .clear)
                }
                companyChip(s)
            }
            .frame(maxWidth: 150, alignment: .leading)
        }
    }

    @ViewBuilder private func companyChip(_ s: BusinessPlaceSummary) -> some View {
        switch s.situation {
        case .closed: chip(s.companyName, "Closed", edge: MB.loss)
        case .opening: chip(s.companyName, "Not open yet", edge: MB.brass)
        case .late, .rentLate, .losing, .paying, .fine: chip(s.companyName, s.floors > 1 && s.line?.owned == false ? "Street floor" : "The whole place", edge: MB.brass)
        }
    }

    private func chip(_ title: String, _ detail: String, edge: Color) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).mbFace(14, 700, MB.ink).lineLimit(2).minimumScaleFactor(0.7)
            Text(detail).mbFace(12, 500, MB.inkSoft).lineLimit(2)
        }
        .padding(MB.Space.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).fill(MBInk(MB.well)))
        .overlay(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).strokeBorder(edge, lineWidth: MB.Stroke.rim))
        .accessibilityElement(children: .combine)
    }

    private func priceWord(_ map: CityMapSummary?, placeID: String) -> (word: String, tint: Color) {
        guard let places = map?.read?.places, let value = CityInsight.heat(.prices, places: places)[placeID] else { return ("", MB.gain) }
        let tone: Int = CityMapHeat.tone(value)
        return (["cheap", "usual", "expensive"][tone], [MB.gain, MB.caution, MB.loss][tone])
    }

    private func facts(_ s: BusinessPlaceSummary, map: CityMapSummary?) -> [PlaceFact] {
        guard let line = s.line else { return [] }
        let size: String = "\(Int(line.squareMetres.rounded())) m\u{00B2}"
        let room = PlaceFact(value: s.seats.map { "\($0) seats" } ?? size, label: s.seats == nil ? "of space" : "in \(size)",
                             note: s.full ? "Full" : s.situation == .losing && s.halfEmpty ? "Half empty" : "", tint: MB.loss)
        let price = priceWord(map, placeID: s.placeID)
        let monthly = PlaceFact(value: s.currency.compact(s.rent), label: "rent a month", note: price.word, tint: price.tint)
        let first: PlaceFact = line.owned ? PlaceFact(value: "Yours", label: "no rent") : monthly
        let months: PlaceFact? = s.monthsLeft.map { PlaceFact(value: Figures.counted($0, "month", "months"), label: "left on the rent deal") }
        switch s.situation {
        case .late:
            guard let debt = s.debt else { return [] }
            return [PlaceFact(value: s.currency.compact(debt.owedNow), label: "is late",
                              note: debt.daysLate > 0 ? Figures.counted(debt.daysLate, "day", "days") : "", tint: MB.loss),
                    PlaceFact(value: s.currency.compact(debt.remaining), label: "left to pay"), room]
        case .rentLate:
            return [PlaceFact(value: s.currency.compact(s.arrears), label: "rent is late", tint: MB.loss), monthly, room]
        case .paying:
            guard let debt = s.debt else { return [] }
            return [PlaceFact(value: s.currency.compact(debt.remaining), label: "left to pay", note: "Paid on time"),
                    PlaceFact(value: s.currency.compact(debt.daily), label: "a day"), room]
        case .closed:
            return [PlaceFact(value: s.currency.compact(0), label: "comes in while it is closed"),
                    line.owned ? first : PlaceFact(value: s.currency.compact(s.rent), label: "rent a month", note: "You still pay it", tint: MB.loss), room]
        case .losing:
            return [first, room] + (months.map { [$0] } ?? [])
        case .fine, .opening:
            let place: CityPlaceRead? = map?.read?.place(s.placeID)
            if line.owned {
                let worth: Double = s.worth > 0 ? s.worth : place.map { Double($0.landValue + $0.buildingValue) } ?? 0
                let district: String = place.map { $0.zoneName.isEmpty ? $0.place.area.name() : $0.zoneName } ?? s.cityName
                let area = PlaceFact(value: district, label: "the district")
                guard worth > 0 else {
                    return [PlaceFact(value: s.currency.compact(0), label: "rent a month", note: "You own it", tint: MB.gain), room, area]
                }
                return [area, PlaceFact(value: size, label: "floor space", note: s.full ? "Full" : "", tint: MB.loss),
                        PlaceFact(value: s.currency.compact(worth), label: "worth now")]
            }
            let floor = PlaceFact(value: size, label: s.floors > 1 ? "street floor of \(s.floors)" : "floor space", note: s.full ? "Full" : "", tint: MB.loss)
            guard let place else { return [monthly, room] + (months.map { [$0] } ?? []) }
            return [monthly, floor, PlaceFact(value: place.place.footfall.formatted(), label: "people pass a day")]
        }
    }

    @ViewBuilder private func checklist(_ s: BusinessPlaceSummary) -> some View {
        if let steps = s.steps, let line = s.line {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text("What it needs").mbFace(15, 800, MB.ink)
                    Spacer(minLength: MB.Space.s)
                    Text("\(steps.ready) of \(Stores.readySteps) ready").mbFace(13, 500, MB.inkSoft)
                }
                .padding(.bottom, MB.Space.xs)
                need("Equipment", steps.equipment ? "The machines are in place" : "\(steps.kit.joined(separator: ", ")) still needed", done: steps.equipment, waiting: false)
                need("The rooms", roomsLine(steps, line), done: steps.rooms, waiting: !steps.rooms)
                need("The team", steps.team ? "The team is ready" : "One more \(steps.role?.lowercased() ?? "person") is needed", done: steps.team, waiting: false)
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("place-needs")
        }
    }

    private func roomsLine(_ steps: Stores.Steps, _ line: BusinessLocations.Line) -> String {
        if steps.rooms { return "Fitted out" }
        guard case .fittingOut(let weeks) = line.status, weeks > 0 else { return "Being fitted out" }
        return "Being fitted out, \(Figures.counted(weeks, "week", "weeks")) left"
    }

    private func need(_ title: String, _ detail: String, done: Bool, waiting: Bool) -> some View {
        VStack(spacing: 0) {
            MBHairline()
            HStack(alignment: .center, spacing: MB.Space.m) {
                MBIconView(done ? .check : waiting ? .hourglass : .close, size: MB.Icon.m, color: done ? MB.gain : waiting ? MB.inkSoft : MB.loss)
                VStack(alignment: .leading, spacing: 0) {
                    Text(title).mbFace(15, 700, MB.ink)
                    Text(detail).mbFace(13, 500, MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .padding(.vertical, MB.Space.s)
        }
        .accessibilityElement(children: .combine)
    }

    private enum Fix {
        case pay(PlaceDebt)
        case payOff(PlaceDebt)
        case hire(String)
        case buy(String)
        case improve
    }

    private func fix(_ s: BusinessPlaceSummary) -> Fix? {
        guard let line = s.line else { return nil }
        switch s.situation {
        case .late: return s.debt.map(Fix.pay)
        case .paying: return s.debt.map(Fix.payOff)
        case .closed:
            if case .noStaff(let role) = line.status { return .hire(role.lowercased()) }
            if case .noEquipment(let name) = line.status { return .buy(name.lowercased()) }
            return nil
        case .opening:
            guard let steps = s.steps else { return nil }
            if !steps.team { return .hire(steps.role?.lowercased() ?? "worker") }
            if !steps.equipment { return .buy(steps.kit.first?.lowercased() ?? "machine") }
            return nil
        case .losing: return s.flagship ? .improve : nil
        case .fine, .rentLate: return nil
        }
    }

    @ViewBuilder private func buttons(_ s: BusinessPlaceSummary) -> some View {
        let fix: Fix? = self.fix(s)
        if let fix {
            switch fix {
            case .pay(let debt):
                Button("Pay \(s.currency.amount(debt.owedNow)) now") { pay { $0.payContract(debt.id, amount: debt.owedNow) } }
                    .buttonStyle(BuildButtonStyle())
                    .accessibilityIdentifier("place-pay-late")
            case .payOff(let debt):
                MBConfirmButton(title: "Pay it off \u{00B7} \(s.currency.amount(debt.payoff))", doneTitle: "Paid off", identifier: "place-pay-off") {
                    pay { $0.payContractInFull(debt.id) }
                }
            case .hire(let role):
                Button("Hire \(BusinessPlaceSummary.a(role))") { store.push(.hire(companyID)) }
                    .buttonStyle(BuildButtonStyle())
                    .accessibilityIdentifier("place-hire")
            case .buy(let thing):
                Button("Buy \(BusinessPlaceSummary.a(thing))") { store.push(.ops(companyID, OpsPart.equipment.rawValue)) }
                    .buttonStyle(BuildButtonStyle())
                    .accessibilityIdentifier("place-buy")
            case .improve:
                Button("Improve this place") { improving = true }
                    .buttonStyle(BuildButtonStyle())
                    .accessibilityIdentifier("place-improve")
            }
        }
        Button("Go inside") { store.openCompany(companyID) }
            .buttonStyle(BuildButtonStyle(kind: fix == nil ? .main : .outline))
            .accessibilityIdentifier("city-open-company")
    }

    private func pay(_ order: @escaping (inout GameEngine) -> Result<Double, ContractRefusal>) {
        switch store.act(order) {
        case .success?:
            MBHaptics.play(.outcomeGood)
            store.show("Paid.", tone: "good")
        case .failure(let refusal)?:
            MBHaptics.play(.refuse)
            store.show(refusal.message, tone: "warn")
        case nil: break
        }
    }

    @ViewBuilder private func rows(_ s: BusinessPlaceSummary) -> some View {
        VStack(spacing: 0) {
            if let debt = s.debt {
                PlaceLinkRow(icon: .document, title: "The payments", detail: "What you have paid, and paying more a day", identifier: "place-payments") {
                    store.push(.contract(debt.id))
                }
            }
            if let property = s.propertyID {
                PlaceLinkRow(icon: .building, title: "Open the property", detail: "Floors, who works here, sell it", identifier: "city-open-property") {
                    store.push(.building(property))
                }
            }
            if s.flagship && s.situation != .losing {
                PlaceLinkRow(icon: .edit, title: "Improve this place", detail: store.engine?.showsBuildingLooks(companyID: companyID) == true ? "Walls, roof, tables and lights" : "Tables and lights", identifier: "place-improve") {
                    improving = true
                }
            }
            PlaceLinkRow(icon: .exchange, title: "Move or buy", detail: "Find another place, or ask to buy this one", identifier: "places-move") {
                store.openAirStay(companyID: companyID)
            }
            PlaceLinkRow(icon: .info, title: "More about this place", detail: moreLine(s), identifier: "place-more") { more = true }
        }
    }

    private func moreLine(_ s: BusinessPlaceSummary) -> String {
        guard s.situation == .opening, let line = s.line else { return "Good and bad points, the contract, leaving" }
        let rent: String = line.owned ? "Yours" : "Rent \(s.currency.compact(s.rent))"
        return "\(rent), \(Int(line.squareMetres.rounded())) m\u{00B2}" + (s.seats.map { ", \($0) seats" } ?? "") + ", leaving"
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
            Button("Find a place on the map") { store.selectTab(.build, resetRoot: true) }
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
                        if summary.placeID.isEmpty {
                            PlaceContractSection(companyID: companyID, buildingID: line.building.id, closed: { dismiss() })
                        } else {
                            CityPlaceMore(key: CityKey(countryCode: summary.countryCode, cityID: summary.cityID), placeID: summary.placeID,
                                          business: (companyID, line.building.id), closed: { dismiss() })
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    BuildNote(text: "This place is no longer yours.")
                }
            }
        }
        .buildPage()
        .modifier(CompanyColours(companyID: companyID))
        .task(id: summary?.placeID ?? "") {
            if let summary, !summary.placeID.isEmpty { await CityShared.shared.load(CityKey(countryCode: summary.countryCode, cityID: summary.cityID)) }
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
                if summary.isLast { onlyPlace(summary) } else { closing(line.building) }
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

    private func onlyPlace(_ s: BusinessPlaceSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text("This is your only \(s.tradeName)").mbText(.cardTitle, color: MB.inkBright)
            Text("It cannot close on its own. Move it, or close or sell the company.").mbText(.caption, color: MB.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
            VStack(spacing: 0) {
                PlaceLinkRow(icon: .exchange, title: "Move to another place", detail: "The business and the team come along", identifier: "place-only-move") {
                    store.openAirStay(companyID: companyID)
                }
                PlaceLinkRow(icon: .building, title: "Close or sell the company", detail: "On the company's page in Group", identifier: "place-only-close") {
                    store.openGroupEntity(companyID: companyID)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("place-only")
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
