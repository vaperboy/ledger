import SwiftUI
import GameCore
import Countries
import Finance
import Property
import Businesses
import Simulation

private enum OpenStoreStep {
    case need, place, ready, money, lease

    var number: Int? {
        switch self {
        case .need, .lease: return nil
        case .place: return 1
        case .ready: return 2
        case .money: return 3
        }
    }

    var back: OpenStoreStep? {
        switch self {
        case .need: return nil
        case .place: return .need
        case .ready: return .place
        case .money: return .ready
        case .lease: return .money
        }
    }
}

struct OpenStoreFlow: View {
    @Environment(GameStore.self) var store
    @Environment(\.dynamicTypeSize) private var type
    var companyID: Int
    var done: () -> Void
    @State private var step: OpenStoreStep = .need
    @State private var picked: String?
    @State private var cityID = ""
    @State private var quick = false
    @State private var buyMachines = true
    @State private var hireTeam = true
    @State private var buyBuilding = false
    @State private var bring: Int?
    @State private var grow = false
    @State private var forecast: StoreForecast?
    @State private var forecastDone = false
    @State private var month: Double = 12
    @State private var year: StoreForecast.Year = .normal
    @State private var expected: Double?
    @State private var expectedSite: String?

    private var pace: Stores.FitOutPace { quick ? .quick : .standard }
    private var choices: StorePlans.Choices { StorePlans.Choices(pace: pace, buyMachines: buyMachines, hireTeam: hireTeam, bring: bring) }

    var body: some View {
        MBScroll(lazy: false) {
            if let e = store.engine, let co = e.state.company(companyID) {
                VStack(alignment: .leading, spacing: MB.Space.xl) {
                    switch step {
                    case .need: need(e, co)
                    case .place: place(e, co)
                    case .ready: ready(e, co)
                    case .money: money(e, co).task(id: ForecastKey(site: picked, choices: choices, buys: buyBuilding)) { await loadForecast() }
                    case .lease: lease(e, co)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .mbScreen(title: title, subtitle: step == .need ? "" : companyName, trailing: {
            if let number = step.number { Text("\(number) of 3").mbText(.caption, color: MB.inkSoft) }
        })
        .mbBack(step.back.map { (last: OpenStoreStep) -> () -> Void in { step = last } })
        .swipeBackEnabled(canStep: { step != .need }, step: { if let last = step.back { step = last } })
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("store-flow")
    }

    private var companyName: String { store.engine?.state.company(companyID)?.name ?? "" }

    private var title: String {
        switch step {
        case .need: return companyName
        case .place: return "Pick a place"
        case .ready: return "Get it ready"
        case .money: return "Will it pay off?"
        case .lease: return "The lease"
        }
    }

    private func trade(_ e: GameEngine, _ co: Company) -> String { e.data.catalog[co.type]?.name.lowercased() ?? "business" }

    private func line(_ label: String, _ value: String, tint: Color = MB.ink) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: MB.Space.m) {
            Text(label).mbText(.caption, color: MB.inkSoft)
            Spacer(minLength: MB.Space.s)
            Text(value).mbText(.caption, color: tint).multilineTextAlignment(.trailing)
        }
        .padding(.vertical, MB.Space.s)
        .fixedSize(horizontal: false, vertical: true)
        .overlay(alignment: .bottom) { MBHairline() }
    }

    @ViewBuilder private func need(_ e: GameEngine, _ co: Company) -> some View {
        if let n = e.storeNeed(companyID: companyID) {
            let cur: Currency = e.currency(for: co)
            let turned: Int = Int(n.turnedAwayPerDay.rounded())
            let full: Bool = n.turnedAwayPerDay >= 1
            let growing: Bool = grow && n.bigger != nil
            let noun: String = trade(e, co)
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text(full ? "Your \(noun) is full" : "Room for one more?").mbText(.pageTitle).accessibilityAddTraits(.isHeader)
                Text((full ? "\(turned) people a day are turned away." : "Nobody is turned away today.") + (n.bigger != nil ? " Two ways to serve them." : ""))
                    .mbText(.body, color: MB.inkSoft)
            }
            .fixedSize(horizontal: false, vertical: true)
            if type.isAccessibilitySize {
                VStack(spacing: MB.Space.s) { ways(n, co, cur, noun, growing) }
            } else {
                HStack(alignment: .top, spacing: MB.Space.s) { ways(n, co, cur, noun, growing) }
                    .fixedSize(horizontal: false, vertical: true)
            }
            VStack(spacing: 0) {
                check("Money", moneyLine(n, cur, growing), ok: n.canPay(growingThisOne: growing))
                check("Someone to run it", n.manager ?? "No manager yet", ok: n.manager != nil)
                check("Stock", n.suppliesShare >= 0.99 ? "Enough" : "Short", ok: n.suppliesShare >= 0.99)
            }
            if growing, let bigger = n.bigger {
                VStack(spacing: 0) {
                    line(bigger.title.isEmpty ? bigger.name : bigger.title, "\(Int(bigger.squareMetres.rounded())) m\u{00B2}")
                    line("Ready in", "\(n.biggerWeeks) weeks, open here until then")
                }
                MBConfirmButton(title: "Sign and move", doneTitle: "Signed", tone: .gold, identifier: "store-bigger") { move(bigger) }
            } else {
                Button("Pick a place") { MBHaptics.play(.tick); step = .place }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .accessibilityIdentifier("store-pick")
            }
        }
    }

    @ViewBuilder private func ways(_ n: StorePlans.Need, _ co: Company, _ cur: Currency, _ noun: String, _ growing: Bool) -> some View {
        way("One more \(noun)", "New people in another street." + (n.openCost.map { " From \(cur.compact($0))." } ?? ""),
            co: co, buildings: 2, on: !growing, id: "store-more") { grow = false }
        if n.bigger != nil {
            way("Make this one bigger", OpenStoreWords.bigger(extraPerDay: n.biggerExtraPerDay, cost: cur.compact(n.biggerCost)),
                co: co, buildings: 1, on: growing, id: "store-grow") { grow = true }
        }
    }

    private func way(_ title: String, _ text: String, co: Company, buildings: Int, on: Bool, id: String, _ pick: @escaping () -> Void) -> some View {
        Button { MBHaptics.play(.select); withAnimation(MBMotion.fade) { pick() } } label: {
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                HStack(alignment: .bottom, spacing: MB.Space.xxs) {
                    ForEach(0..<buildings, id: \.self) { (i: Int) in
                        MBArt(TradeArt.hero(tradeID: co.type, premisesKind: store.engine?.tradeInfo(companyID: co.id)?.premisesKind, squareMetres: buildings == 1 ? 260 : 60, companyID: co.id), contentMode: .fit)
                            .frame(maxWidth: .infinity)
                    }
                }
                .frame(height: 96)
                .accessibilityHidden(true)
                Text(title).mbText(.name)
                Text(text).mbText(.caption, color: MB.inkSoft)
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(MB.Space.m)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).fill(MBInk(MB.well)))
            .overlay { RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).strokeBorder(on ? MB.brass : Color.clear, lineWidth: 2) }
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier(id)
    }

    private func moneyLine(_ n: StorePlans.Need, _ cur: Currency, _ growing: Bool) -> String {
        guard !n.canPay(growingThisOne: growing), let cost = growing ? n.biggerCost : n.openCost, cost > n.cash else { return cur.compact(n.cash) + " in the bank" }
        return "You are \(cur.compact(cost - n.cash)) short"
    }

    private func check(_ title: String, _ value: String, ok: Bool) -> some View {
        HStack(spacing: MB.Space.m) {
            MBIconView(ok ? .check : .warning, size: MB.Icon.s, color: ok ? MB.gain : MB.caution)
            Text(title).mbText(.name)
            Spacer(minLength: MB.Space.s)
            Text(value).mbText(.caption, color: MB.inkSoft).multilineTextAlignment(.trailing)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.vertical, MB.Space.m)
        .overlay(alignment: .bottom) { MBHairline() }
        .accessibilityElement(children: .combine)
        .accessibilityValue(ok ? "Ready" : "Needs attention")
    }

    private func move(_ listing: CompanySetup.Listing) {
        switch store.act({ (e: inout GameEngine) in e.takePremises(companyID: companyID, listing: listing) }) {
        case .ok?: store.show("Signed. You move when it is ready.", tone: "good"); done()
        case .notEnoughCash?: MBHaptics.play(.refuse); store.show("You don't have enough to move.", tone: "warn")
        default: MBHaptics.play(.refuse); store.show("A move is not possible here.", tone: "warn")
        }
    }

    private static let ownID = "own"

    private func chosen(_ sites: [StorePlans.Site], city: String) -> StorePlans.Site? {
        sites.first { $0.id == picked } ?? sites.first { $0.cityID == city }
    }

    @ViewBuilder private func place(_ e: GameEngine, _ co: Company) -> some View {
        let sites: [StorePlans.Site] = e.storeSites(companyID: companyID)
        let buildings: [OwnStoreBuilding] = e.ownStoreBuildings(companyID: companyID)
        let cities: [String] = sites.reduce(into: [String]()) { if !$0.contains($1.cityID) { $0.append($1.cityID) } }
        let city: String = cityID.isEmpty ? (cities.contains(co.cityID) ? co.cityID : cities.first ?? "") : cityID
        let cur: Currency = e.currency(for: co)
        let local: [StorePlans.Site] = sites.filter { $0.cityID == city }
        let showsOwn: Bool = !buildings.isEmpty && (picked == Self.ownID || local.isEmpty)
        let site: StorePlans.Site? = showsOwn ? nil : chosen(sites, city: city)
        if cities.count > 1 {
            ScrollView(.horizontal) {
                HStack(spacing: MB.Space.s) {
                    ForEach(cities, id: \.self) { (id: String) in
                        MBChip(title: sites.first { $0.cityID == id }?.cityName ?? id, isSelected: id == city) { cityID = id; picked = nil }
                    }
                }
            }
            .scrollIndicators(.hidden)
        }
        if !local.isEmpty {
            priceMap(local, city: city, chosen: site?.id, cur: cur)
        }
        if !local.isEmpty || !buildings.isEmpty {
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: MB.Space.s) {
                    ForEach(local) { (s: StorePlans.Site) in
                        placeChoice(cur.compact(s.terms.monthlyRent), BuildMapLayout.district(of: s.listing.building, city: s.cityID), isChosen: s.id == site?.id) { picked = s.id }
                    }
                    if !buildings.isEmpty {
                        placeChoice("Yours", buildings.count == 1 ? "No rent" : "\(buildings.count) buildings", isChosen: showsOwn) { picked = Self.ownID }
                    }
                }
            }
            .scrollIndicators(.hidden)
        }
        if showsOwn {
            own(buildings, cur)
        } else if let site {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(site.listing.title.isEmpty ? site.listing.name : site.listing.title).mbText(.cardTitle)
                    Text("\(Int(site.listing.squareMetres.rounded())) m\u{00B2}, about \(Int(site.customersPerDay.rounded())) people a day").mbText(.caption, color: MB.inkSoft)
                }
                figures([
                    (Figures.percent(site.sharedShare, decimals: 0), "shared with your other places"),
                    (expectedText(site, cur), "expected a month"),
                    (cur.compact(site.areaRentPerM2 * site.listing.squareMetres / 12), "average rent here"),
                ])
            }
            .fixedSize(horizontal: false, vertical: true)
            .task(id: site.id) { await loadExpected(site) }
            Button("Rent this place") { MBHaptics.play(.tick); picked = site.id; step = .ready }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .accessibilityIdentifier("store-ready")
        } else {
            Text("No building is available right now.").mbText(.caption, color: MB.inkFaint)
        }
    }

    private func priceMap(_ sites: [StorePlans.Site], city: String, chosen: String?, cur: Currency) -> some View {
        let districts: [BuildMapDistrict] = BuildMapLayout.districts(city: city)
        let selected: String? = sites.first { $0.id == chosen }.map { BuildMapLayout.district(of: $0.listing.building, city: $0.cityID) }
        return BuildCityMap(city: city, tint: BuildMapTint(selected: selected ?? ""))
            .aspectRatio(BuildMapLayout.size, contentMode: .fit)
            .overlay {
                GeometryReader { (g: GeometryProxy) in
                    let scale: CGFloat = g.size.width / BuildMapLayout.size.width
                    ForEach(districts, id: \.name) { (d: BuildMapDistrict) in
                        Text(d.name).mbText(.micro, color: MB.ink).position(x: d.labelAt.x * scale, y: d.labelAt.y * scale)
                    }
                    ForEach(Array(sites.enumerated()), id: \.element.id) { (pair: (offset: Int, element: StorePlans.Site)) in
                        let name: String = BuildMapLayout.district(of: pair.element.listing.building, city: city)
                        let above: Int = sites.prefix(pair.offset).filter { BuildMapLayout.district(of: $0.listing.building, city: city) == name }.count
                        if let district = districts.first(where: { $0.name == name }) {
                            let middle: CGPoint = BuildMapLayout.centre(district.points)
                            pin(cur.compact(pair.element.terms.monthlyRent), isChosen: pair.element.id == chosen) { picked = pair.element.id }
                                .position(x: middle.x * scale, y: middle.y * scale + CGFloat(above) * MB.Space.xxl)
                        }
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous))
    }

    private func pin(_ price: String, isChosen: Bool, _ pick: @escaping () -> Void) -> some View {
        Button { MBHaptics.play(.select); pick() } label: {
            Text(price)
                .mbText(.caption, color: isChosen ? MB.brassInk : MB.ink)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .padding(.horizontal, MB.Space.s)
                .padding(.vertical, MB.Space.xs)
                .background(Capsule().fill(MBInk(isChosen ? MB.brass : MB.well)))
        }
        .buttonStyle(MBPressStyle())
        .accessibilityHidden(true)
    }

    private func placeChoice(_ title: String, _ detail: String, isChosen: Bool, _ pick: @escaping () -> Void) -> some View {
        Button { MBHaptics.play(.select); pick() } label: {
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(title).mbText(.name)
                Text(detail).mbText(.caption, color: MB.inkSoft)
            }
            .padding(MB.Space.m)
            .frame(minWidth: MB.Space.xxl * 3, minHeight: MB.Space.touch, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).fill(MBInk(MB.well)))
            .overlay { RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).strokeBorder(isChosen ? MB.brass : Color.clear, lineWidth: 2) }
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }

    private func expectedText(_ site: StorePlans.Site, _ cur: Currency) -> String {
        guard expectedSite == site.id else { return "\u{2026}" }
        guard let expected else { return "Not known" }
        return (expected < 0 ? "\u{2212}" : "+") + cur.compact(abs(expected))
    }

    private func loadExpected(_ site: StorePlans.Site) async {
        guard let e = store.engine else { return }
        let id: Int = companyID
        let picks = StorePlans.Choices(pace: .standard, buyMachines: true, hireTeam: true, bring: nil)
        let made: StoreForecast? = await Task.detached(priority: .userInitiated) { () -> StoreForecast? in
            e.storeForecast(companyID: id, site: site, choices: picks, purchase: nil)
        }.value
        guard !Task.isCancelled else { return }
        expected = made.map { $0.balance(.normal, month: StoreForecast.months) - $0.balance(.normal, month: StoreForecast.months - 1) }
        expectedSite = site.id
    }

    private func figures(_ list: [(String, String)]) -> some View {
        let one = GridItem(.flexible(), spacing: MB.Space.s, alignment: .topLeading)
        return LazyVGrid(columns: Array(repeating: one, count: type.isAccessibilitySize ? 1 : list.count), alignment: .leading, spacing: MB.Space.s) {
            ForEach(Array(list.enumerated()), id: \.offset) { (_: Int, f: (String, String)) in
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(f.0).mbText(.name)
                    Text(f.1).mbText(.caption, color: MB.inkSoft)
                }
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func own(_ buildings: [OwnStoreBuilding], _ cur: Currency) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("A building you own").mbText(.cardTitle, color: MB.inkBright)
            ForEach(buildings) { (b: OwnStoreBuilding) in
                line("\(b.kind.title), \(Int(b.squareMetres.rounded())) m\u{00B2}", "\(cur.compact(b.fitOut)) \u{00B7} \(b.weeks) weeks")
                MBConfirmButton(title: "Move in here", doneTitle: "Signed", tone: .gold, identifier: "store-own-\(b.ref.id)") { useOwn(b.ref) }
            }
        }
    }

    private func useOwn(_ ref: AssetRef) {
        store.buildAction("Signed. It opens when it is fitted out.", { (e: inout GameEngine) -> Result<Void, BuildRefusal> in
            e.assignBusiness(building: ref, businessID: companyID)
        }, then: { (_: Void) in done() })
    }

    private func pickedSite(_ e: GameEngine) -> StorePlans.Site? { e.storeSites(companyID: companyID).first { $0.id == picked } }

    private func choice(_ title: String, _ cost: String, _ selection: Binding<Bool>, off: String, on: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).mbText(.bodyStrong, color: MB.ink)
                Spacer(minLength: MB.Space.s)
                Text(cost).mbText(.rowFigure)
            }
            MBSegmented(selection: selection, items: [false, true], title: { (b: Bool) -> String in b ? on : off }, style: .range, label: title)
            Text(detail).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder private func ready(_ e: GameEngine, _ co: Company) -> some View {
        if let site = pickedSite(e), let p = e.storePreparation(companyID: companyID, site: site, pace: pace) {
            let cur: Currency = e.currency(for: co)
            let now: Double = e.storeSigningCost(companyID: companyID, site: site, choices: choices) ?? p.deposit + p.fitOutCost + (buyMachines ? p.machineCost : 0)
            Color.clear
                .frame(maxWidth: .infinity)
                .frame(height: MB.Space.xxl * 4)
                .overlay { CompanyBackdrop(backdropID: e.companyBackdrop(companyID: companyID), tradeID: co.type).accessibilityHidden(true) }
                .clipShape(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous))
            choice("Building work", cur.compact(p.fitOutCost), $quick, off: "Standard", on: "Fast", detail: "\(p.fitOutWeeks) weeks")
            if !p.machines.isEmpty {
                choice("Machines", cur.compact(p.machineCost), $buyMachines, off: "Later", on: "Buy now",
                       detail: p.machines.map { "\($0.count) \u{00D7} \($0.name)" }.joined(separator: ", "))
            }
            if p.people > 0 {
                choice("Team", cur.compact(p.monthlyWages) + " a month", $hireTeam, off: "Later", on: "Hire now",
                       detail: p.team.map { "\($0.count) \u{00D7} \($0.name)" }.joined(separator: ", "))
            }
            mover(e)
            VStack(spacing: 0) {
                line("Deposit", cur.compact(p.deposit))
                line("Paid when you sign", cur.compact(now))
            }
            StoreWorkStrip(weeks: p.fitOutWeeks)
            HStack(alignment: .firstTextBaseline, spacing: MB.Space.m) {
                Text("Opens in \(p.fitOutWeeks) weeks").mbText(.cardTitle)
                Spacer(minLength: MB.Space.s)
                Text(cur.compact(now)).mbText(.cardFigure)
            }
            .fixedSize(horizontal: false, vertical: true)
            Text(StoreForecastWords.readiness(machines: buyMachines && !p.machines.isEmpty, team: hireTeam && p.people > 0, knownAfter: p.weeksToBeKnown))
                .mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            Button("See the costs") { MBHaptics.play(.tick); step = .money }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .accessibilityIdentifier("store-money")
        }
    }

    @ViewBuilder private func mover(_ e: GameEngine) -> some View {
        let staff: [StaffMember] = e.state.staff(ofBusiness: companyID)
        if !staff.isEmpty {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text("Move someone over").mbText(.bodyStrong, color: MB.ink)
                ScrollView(.horizontal) {
                    HStack(spacing: MB.Space.s) {
                        MBChip(title: "Nobody", isSelected: bring == nil) { bring = nil }
                        ForEach(staff) { (m: StaffMember) in
                            MBChip(title: e.state.people[m.id]?.name ?? "Employee", isSelected: bring == m.id) { bring = m.id }
                        }
                    }
                }
                .scrollIndicators(.hidden)
            }
        }
    }

    @ViewBuilder private func money(_ e: GameEngine, _ co: Company) -> some View {
        if let site = pickedSite(e), let p = e.storePreparation(companyID: companyID, site: site, pace: pace) {
            let cur: Currency = e.currency(for: co)
            let listed: Double = (buyBuilding ? site.terms.downPayment : p.deposit) + p.fitOutCost + (buyMachines ? p.machineCost : 0)
            let opening: Double = buyBuilding ? listed : e.storeSigningCost(companyID: companyID, site: site, choices: choices) ?? listed
            if let forecast {
                StoreForecastPanel(forecast: forecast, cur: cur, month: $month, year: $year)
            } else if forecastDone {
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(cur.compact(opening)).mbText(.dashFigure).lineLimit(1).minimumScaleFactor(0.5)
                    Text("paid to open").mbText(.caption, color: MB.inkSoft)
                }
                .accessibilityElement(children: .combine)
            } else {
                MBSkeletonCard(kind: .wide)
            }
            let monthlyPlace: Double? = buyBuilding ? mortgage(e, site) : site.terms.monthlyRent
            if let monthlyPlace, p.needsMoreSalesThanThePlaceGets(monthlyRent: monthlyPlace, salesADay: site.customersPerDay) {
                Text("This place needs more sales a day than you can expect here. It is likely to lose money.")
                    .mbText(.caption, color: MB.loss)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("store-warning")
            }
            CityDisclosureRow(title: buyBuilding ? "Buying: costs and risk" : "Renting: costs and risk", identifier: "store-costs") {
                costs(p, site, cur, opening, monthlyPlace)
            }
            Button("Read the contract") {
                MBHaptics.play(.tick)
                if buyBuilding {
                    let purchase: ContractPurchase = .premises(company: companyID, listing: site.listing.index, city: site.cityID, store: choices)
                    store.push(.contractDeal(purchase))
                } else {
                    step = .lease
                }
            }
            .buttonStyle(MBPrimaryButtonStyle(size: .large))
            .accessibilityIdentifier("location-continue")
        }
    }

    private func costs(_ p: StorePlans.Preparation, _ site: StorePlans.Site, _ cur: Currency, _ opening: Double, _ monthlyPlace: Double?) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            MBSegmented(selection: $buyBuilding, items: [false, true], title: { (b: Bool) -> String in b ? "Buy" : "Lease" }, style: .range, label: "Lease or buy")
            if let forecast {
                let at: Int = Int(month.rounded())
                Text(StoreForecastWords.spread(at, low: cur.change(forecast.balance(.bad, month: at), compact: true), high: cur.change(forecast.balance(.good, month: at), compact: true)))
                    .mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("store-forecast-spread")
                Text(StoreForecastWords.estimate).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
            if let monthlyPlace, let sales = p.salesADayToBreakEven(monthlyRent: monthlyPlace) {
                let need: Double = sales.rounded(.up)
                let top: Double = max(need, site.customersPerDay, 1)
                VStack(alignment: .leading, spacing: MB.Space.s) {
                    bar("Sales a day to break even", need, top, tint: need > site.customersPerDay ? MB.loss : MB.ink)
                    bar("Usual sales a day here", site.customersPerDay.rounded(), top, tint: MB.gain)
                }
            }
            VStack(spacing: 0) {
                line("Paid to open", cur.compact(opening))
                if buyBuilding {
                    line("Price of the building", cur.compact(site.terms.purchasePrice))
                } else {
                    line("Rent a month", cur.compact(site.terms.monthlyRent))
                }
                line("Wages a month", cur.compact(p.monthlyWages))
                line("Other running costs a month", cur.compact(p.monthlyOverhead))
            }
        }
    }

    @ViewBuilder private func lease(_ e: GameEngine, _ co: Company) -> some View {
        if let site = pickedSite(e), let p = e.storePreparation(companyID: companyID, site: site, pace: pace) {
            let cur: Currency = e.currency(for: co)
            let now: Double = e.storeSigningCost(companyID: companyID, site: site, choices: choices) ?? p.deposit + p.fitOutCost + (buyMachines ? p.machineCost : 0)
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(site.listing.title.isEmpty ? site.listing.name : site.listing.title).mbText(.pageTitle).accessibilityAddTraits(.isHeader)
                Text("\(site.cityName), \(Int(site.listing.squareMetres.rounded())) m\u{00B2}").mbText(.caption, color: MB.inkSoft)
            }
            .fixedSize(horizontal: false, vertical: true)
            VStack(spacing: 0) {
                line("Rent a month", cur.compact(site.terms.monthlyRent))
                line("Deposit", cur.compact(p.deposit))
                line("Building work", cur.compact(p.fitOutCost))
                line("Paid when you sign", cur.compact(now))
                line("Opens in", "\(p.fitOutWeeks) weeks")
            }
            MBConfirmButton(title: "Sign the lease", doneTitle: "Signed", tone: .gold, identifier: "location-open") { sign(site) }
        }
    }

    private struct ForecastKey: Equatable {
        var site: String?
        var choices: StorePlans.Choices
        var buys: Bool
    }

    private func loadForecast() async {
        forecast = nil
        forecastDone = false
        guard let e = store.engine, let site = pickedSite(e) else { forecastDone = true; return }
        let purchase: StoreForecast.Purchase? = buyBuilding ? mortgage(e, site).map { (m: Double) -> StoreForecast.Purchase in StoreForecast.Purchase(downPayment: site.terms.downPayment, monthly: m) } : nil
        if buyBuilding && purchase == nil { forecastDone = true; return }
        let id: Int = companyID
        let picks: StorePlans.Choices = choices
        let made: StoreForecast? = await Task.detached(priority: .userInitiated) { () -> StoreForecast? in
            e.storeForecast(companyID: id, site: site, choices: picks, purchase: purchase)
        }.value
        guard !Task.isCancelled else { return }
        forecast = made
        forecastDone = true
    }

    private func bar(_ title: String, _ value: Double, _ top: Double, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).mbText(.caption, color: MB.inkSoft)
                Spacer(minLength: MB.Space.s)
                Text("\(Int(value))").mbText(.rowFigure)
            }
            MBProgressBar(fraction: value / top, tint: tint)
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }

    private func mortgage(_ e: GameEngine, _ site: StorePlans.Site) -> Double? {
        guard case .success(let q) = e.quotePremisesContract(companyID: companyID, listing: site.listing, financing: .bankMortgage, cityID: site.cityID, pace: pace), q.termDays > 0 else { return nil }
        return (q.contractPrice - q.deposit) / Double(q.termDays) * (365.0 / 12)
    }

    private func sign(_ site: StorePlans.Site) {
        switch store.act({ (e: inout GameEngine) in e.openStore(companyID: companyID, site: site, choices: choices) }) {
        case .ok?:
            MBHaptics.play(.cardLand)
            store.show("Signed. It opens when it is fitted out.", tone: "good")
            done()
        case .notEnoughCash?: MBHaptics.play(.refuse); store.show("You don't have enough for this store.", tone: "warn")
        default: MBHaptics.play(.refuse); store.show("A new store is not possible here.", tone: "warn")
        }
    }
}

enum OpenStoreWords {
    static func bigger(extraPerDay: Double, cost: String) -> String {
        let more = Int(extraPerDay.rounded())
        let first = more > 0 ? "\(more) more served a day." : "More room will not help yet: you need more staff or equipment first."
        return "\(first) \(cost) deposit and fit-out."
    }
}
