import SwiftUI
import GameCore
import Countries
import Finance
import Property
import Businesses
import Simulation

private enum OpenStoreStep { case need, place, ready, money }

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
    @State private var onMap = false
    @State private var mapPending: PendingAction?
    @State private var cityRetry: (() -> Void)?
    @Environment(OnlineSession.self) private var online: OnlineSession?

    private var pace: Stores.FitOutPace { quick ? .quick : .standard }
    private var choices: StorePlans.Choices { StorePlans.Choices(pace: pace, buyMachines: buyMachines, hireTeam: hireTeam, bring: bring) }

    var body: some View {
        if let e = store.engine, let co = e.state.company(companyID) {
            VStack(alignment: .leading, spacing: MB.Space.xl) {
                if step != .need { back }
                switch step {
                case .need: need(e, co)
                case .place: place(e, co)
                case .ready: ready(e, co)
                case .money: money(e, co).task(id: ForecastKey(site: picked, choices: choices, buys: buyBuilding)) { await loadForecast() }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var back: some View {
        Button {
            MBHaptics.play(.tick)
            step = step == .money ? .ready : step == .ready ? .place : .need
        } label: {
            Text("Back").mbText(.caption, color: MB.inkSoft).frame(minHeight: MB.Space.touch, alignment: .leading).contentShape(Rectangle())
        }
        .buttonStyle(MBRowButtonStyle())
    }

    private func heading(_ title: String, _ number: Int) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: MB.Space.m) {
            Text(title).mbText(.cardTitle, color: MB.inkBright).accessibilityAddTraits(.isHeader)
            Spacer(minLength: MB.Space.s)
            Text("\(number) of 3").mbText(.caption, color: MB.inkSoft)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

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
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text(full ? "\(co.name) is full" : "Room for one more?").mbText(.pageTitle).accessibilityAddTraits(.isHeader)
                Text(full ? "\(turned) people a day are turned away." : "Nobody is turned away today.").mbText(.body, color: MB.inkSoft)
            }
            .fixedSize(horizontal: false, vertical: true)
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: MB.Space.s) { ways(n, cur, growing).frame(minWidth: MB.Space.xxl * 3) }
                VStack(spacing: MB.Space.s) { ways(n, cur, growing) }
            }
            .fixedSize(horizontal: false, vertical: true)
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

    @ViewBuilder private func ways(_ n: StorePlans.Need, _ cur: Currency, _ growing: Bool) -> some View {
        way("One more", "New people in another place.", on: !growing, id: "store-more") { grow = false }
        if n.bigger != nil {
            way("Make this one bigger", OpenStoreWords.bigger(extraPerDay: n.biggerExtraPerDay, cost: cur.compact(n.biggerCost)),
                on: growing, id: "store-grow") { grow = true }
        }
    }

    private func way(_ title: String, _ text: String, on: Bool, id: String, _ pick: @escaping () -> Void) -> some View {
        Button { MBHaptics.play(.select); withAnimation(MBMotion.fade) { pick() } } label: {
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                Text(title).mbText(.name)
                Text(text).mbText(.caption, color: MB.inkSoft)
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(MB.Space.l)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).fill(MBInk(MB.well)))
            .overlay { RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).strokeBorder(on ? MB.ink : Color.clear, lineWidth: 2) }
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

    private func chosen(_ sites: [StorePlans.Site], city: String) -> StorePlans.Site? {
        sites.first { $0.id == picked } ?? sites.first { $0.cityID == city }
    }

    @ViewBuilder private func place(_ e: GameEngine, _ co: Company) -> some View {
        let sites: [StorePlans.Site] = e.storeSites(companyID: companyID)
        let cities: [String] = sites.reduce(into: [String]()) { if !$0.contains($1.cityID) { $0.append($1.cityID) } }
        let city: String = cityID.isEmpty ? (cities.contains(co.cityID) ? co.cityID : cities.first ?? "") : cityID
        heading("Pick a place", 1)
        own(e, co)
        if let need = store.cityNeed(companyID: companyID) { mapDoor(need, e.currency(for: co)) }
        if let site = chosen(sites, city: city) {
            let cur: Currency = e.currency(for: co)
            ScrollView(.horizontal) {
                HStack(spacing: MB.Space.s) {
                    ForEach(cities, id: \.self) { (id: String) in
                        MBChip(title: sites.first { $0.cityID == id }?.cityName ?? id, isSelected: id == city) { cityID = id; picked = nil }
                    }
                }
            }
            .scrollIndicators(.hidden)
            BuildCityMap(city: site.cityID, tint: BuildMapTint(selected: BuildMapLayout.district(of: site.listing.building, city: site.cityID)))
                .aspectRatio(BuildMapLayout.size, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous))
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: MB.Space.s) {
                    ForEach(sites.filter { $0.cityID == city }) { (s: StorePlans.Site) in siteCard(s, cur, isChosen: s.id == site.id) }
                }
            }
            .scrollIndicators(.hidden)
            VStack(alignment: .leading, spacing: MB.Space.m) {
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(site.listing.title.isEmpty ? site.listing.name : site.listing.title).mbText(.cardTitle)
                    Text("\(Int(site.listing.squareMetres.rounded())) m\u{00B2}").mbText(.caption, color: MB.inkSoft)
                }
                figures([
                    (Figures.percent(site.sharedShare, decimals: 0), "shared with your other stores"),
                    ("\(Int(site.customersPerDay.rounded()))", "people a day expected"),
                    (cur.compact(site.areaRentPerM2), "average rent a m\u{00B2} a year, here \(cur.compact(site.terms.rentPerM2Year))"),
                ])
            }
            .fixedSize(horizontal: false, vertical: true)
            Button("Get it ready") { MBHaptics.play(.tick); picked = site.id; step = .ready }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .accessibilityIdentifier("store-ready")
        } else {
            Text("No building is available right now.").mbText(.caption, color: MB.inkFaint)
        }
    }

    private func mapDoor(_ need: CityPlaceNeed, _ cur: Currency) -> some View {
        Button("Choose on the city map") { MBHaptics.play(.tick); onMap = true }
            .buttonStyle(MBSecondaryButtonStyle())
            .accessibilityIdentifier("store-on-map")
            .fullScreenCover(isPresented: $onMap) {
                NavigationStack {
                    CityPlacePicker(need: need) { (choice: CityPlaceChoice) in confirmMap(choice, cur) }
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) { Button("Close") { onMap = false } }
                        }
                }
                .safeAreaInset(edge: .bottom) {
                    if let cityRetry { MBEmptyState.error(title: CityWords.unreachable, retry: cityRetry) }
                }
                .mbConfirm($mapPending)
                .overlay(alignment: .bottom) { MBToastHost().environment(store.events) }
                .mbPopupHost()
                .environment(\.mbPopupHost, nil)
            }
    }

    private func confirmMap(_ choice: CityPlaceChoice, _ cur: Currency) {
        let replacing: Bool = grow
        mapPending = PendingAction(title: "Rent \(choice.address)?", message: "\(cur.compact(Double(choice.monthlyRent))) a month.",
                                   button: "Rent it", alwaysAsk: true) { rentOnMap(choice, replacing: replacing) }
    }

    private func rentOnMap(_ choice: CityPlaceChoice, replacing: Bool) {
        cityRetry = nil
        Task { @MainActor in
            switch await store.cityDeal(.rent(company: companyID, replacing: replacing), at: choice, online: online) {
            case .done:
                onMap = false
                store.show("Signed. It opens when it is fitted out.", tone: "good")
                done()
            case .refused(let why) where why == CityWords.unreachable:
                cityRetry = { rentOnMap(choice, replacing: replacing) }
            case .refused(let why):
                MBHaptics.play(.refuse)
                store.show(why, tone: "warn")
            }
        }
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

    @ViewBuilder private func own(_ e: GameEngine, _ co: Company) -> some View {
        let buildings: [OwnStoreBuilding] = e.ownStoreBuildings(companyID: companyID)
        if !buildings.isEmpty {
            let cur: Currency = e.currency(for: co)
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text("A building you own").mbText(.cardTitle, color: MB.inkBright)
                ForEach(buildings) { (b: OwnStoreBuilding) in
                    line("\(b.kind.title), \(Int(b.squareMetres.rounded())) m\u{00B2}", "\(cur.compact(b.fitOut)) \u{00B7} \(b.weeks) weeks")
                    MBConfirmButton(title: "Move in here", doneTitle: "Signed", tone: .gold, identifier: "store-own-\(b.ref.id)") { useOwn(b.ref) }
                }
            }
        }
    }

    private func useOwn(_ ref: AssetRef) {
        store.buildAction("Signed. It opens when it is fitted out.", { (e: inout GameEngine) -> Result<Void, BuildRefusal> in
            e.assignBusiness(building: ref, businessID: companyID)
        }, then: { (_: Void) in done() })
    }

    private func siteCard(_ s: StorePlans.Site, _ cur: Currency, isChosen: Bool) -> some View {
        Button { MBHaptics.play(.select); picked = s.id } label: {
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(cur.compact(s.terms.monthlyRent) + " a month").mbText(.name)
                Text(s.listing.title.isEmpty ? s.listing.name : s.listing.title).mbText(.caption, color: MB.inkSoft)
            }
            .padding(MB.Space.m)
            .frame(minWidth: MB.Space.touch, minHeight: MB.Space.touch, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).fill(MBInk(MB.well)))
            .overlay { RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).strokeBorder(isChosen ? MB.ink : Color.clear, lineWidth: 2) }
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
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
            heading("Get it ready", 2)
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
            heading("Will it pay off?", 3)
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
            MBSegmented(selection: $buyBuilding, items: [false, true], title: { (b: Bool) -> String in b ? "Buy" : "Lease" }, style: .range, label: "Lease or buy")
            let monthlyPlace: Double? = buyBuilding ? mortgage(e, site) : site.terms.monthlyRent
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
            if let monthlyPlace, p.needsMoreSalesThanThePlaceGets(monthlyRent: monthlyPlace, salesADay: site.customersPerDay) {
                Text("This place needs more sales a day than you can expect here. It is likely to lose money.")
                    .mbText(.caption, color: MB.loss)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("store-warning")
            }
            if buyBuilding {
                Button("Read the contract") {
                    let purchase: ContractPurchase = .premises(company: companyID, listing: site.listing.index, city: site.cityID, store: choices)
                    done()
                    store.push(.contractDeal(purchase))
                }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .accessibilityIdentifier("location-continue")
            } else {
                MBConfirmButton(title: "Sign the lease", doneTitle: "Signed", tone: .gold, identifier: "location-open") { sign(site) }
            }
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
