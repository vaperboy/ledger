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
                case .money: money(e, co)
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
            VStack(alignment: .leading, spacing: MB.Space.s) {
                if n.turnedAwayPerDay >= 1 {
                    Text("\(Int(n.turnedAwayPerDay.rounded())) people a day are turned away").mbText(.cardTitle, color: MB.inkBright)
                } else {
                    Text("Nobody is turned away today").mbText(.cardTitle, color: MB.inkBright)
                }
                line("Money", cur.compact(n.cash))
                line("Manager", n.manager ?? "None", tint: n.manager == nil ? MB.caution : MB.ink)
                line("Stock", n.suppliesShare >= 0.99 ? "Enough" : "Short", tint: n.suppliesShare >= 0.99 ? MB.ink : MB.caution)
            }
            Button("Pick a place for one more") { MBHaptics.play(.tick); step = .place }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .accessibilityIdentifier("store-pick")
            if let bigger = n.bigger {
                VStack(alignment: .leading, spacing: MB.Space.s) {
                    Text("Or make this one bigger").mbText(.cardTitle, color: MB.inkBright)
                    line(bigger.title.isEmpty ? bigger.name : bigger.title, "\(Int(bigger.squareMetres.rounded())) m\u{00B2}")
                    line("Serves more", "\(Int(n.biggerExtraPerDay.rounded())) a day")
                    line("Deposit and fit-out", cur.compact(n.biggerCost))
                    line("Ready in", "\(n.biggerWeeks) weeks, open here until then")
                    MBConfirmButton(title: "Sign and move", doneTitle: "Signed", tone: .gold, identifier: "store-bigger") { move(bigger) }
                }
            }
        }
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
        own(e, co)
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
                .clipShape(RoundedRectangle(cornerRadius: MB.Radius.tick, style: .continuous))
            VStack(spacing: 0) {
                ForEach(sites.filter { $0.cityID == city }) { (s: StorePlans.Site) in siteRow(s, cur, isChosen: s.id == site.id) }
            }
            VStack(spacing: 0) {
                line("Reach", "\(Int(site.customersPerDay.rounded())) people a day")
                line("Shared with your other stores", Figures.percent(site.sharedShare, decimals: 0), tint: site.sharedShare > 0 ? MB.caution : MB.ink)
                line("Rent a month", cur.compact(site.terms.monthlyRent))
                line("Rent a m\u{00B2} a year, here and in the area", cur.compact(site.terms.rentPerM2Year) + " / " + cur.compact(site.areaRentPerM2))
            }
            Button("Get it ready") { MBHaptics.play(.tick); picked = site.id; step = .ready }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .accessibilityIdentifier("store-ready")
        } else {
            Text("No building is available right now.").mbText(.caption, color: MB.inkFaint)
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

    private func siteRow(_ s: StorePlans.Site, _ cur: Currency, isChosen: Bool) -> some View {
        Button { MBHaptics.play(.select); picked = s.id } label: {
            HStack(spacing: MB.Space.m) {
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(s.listing.title.isEmpty ? s.listing.name : s.listing.title).mbText(.bodyStrong, color: MB.ink)
                    Text("\(Int(s.listing.squareMetres.rounded())) m\u{00B2} \u{00B7} \(cur.compact(s.terms.monthlyRent)) a month").mbText(.caption, color: MB.inkSoft)
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: MB.Space.s)
                if isChosen { MBIconView(.check, size: 16, color: MB.brass) }
            }
            .padding(.vertical, MB.Space.s)
            .frame(maxWidth: .infinity, minHeight: MB.Space.touch)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBRowButtonStyle())
        .overlay(alignment: .bottom) { MBHairline() }
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }

    private func pickedSite(_ e: GameEngine) -> StorePlans.Site? { e.storeSites(companyID: companyID).first { $0.id == picked } }

    private func choice(_ title: String, _ selection: Binding<Bool>, off: String, on: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text(title).mbText(.bodyStrong, color: MB.ink)
            MBSegmented(selection: selection, items: [false, true], title: { (b: Bool) -> String in b ? on : off }, style: .range, label: title)
            Text(detail).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder private func ready(_ e: GameEngine, _ co: Company) -> some View {
        if let site = pickedSite(e), let p = e.storePreparation(companyID: companyID, site: site, pace: pace) {
            let cur: Currency = e.currency(for: co)
            let now: Double = p.deposit + p.fitOutCost + (buyMachines ? p.machineCost : 0)
            choice("Building work", $quick, off: "Standard", on: "Fast", detail: "\(p.fitOutWeeks) weeks \u{00B7} \(cur.compact(p.fitOutCost))")
            if !p.machines.isEmpty {
                choice("Machines", $buyMachines, off: "Later", on: "Buy now",
                       detail: p.machines.map { "\($0.count) \u{00D7} \($0.name)" }.joined(separator: ", ") + " \u{00B7} " + cur.compact(p.machineCost))
            }
            mover(e)
            if p.people > 0 {
                choice("Team", $hireTeam, off: "Later", on: "Hire now",
                       detail: p.team.map { "\($0.count) \u{00D7} \($0.name)" }.joined(separator: ", ") + " \u{00B7} " + cur.compact(p.monthlyWages) + " a month")
            }
            VStack(spacing: 0) {
                line("Deposit", cur.compact(p.deposit))
                line("Paid when you sign", cur.compact(now))
                line("Opens in", "\(p.fitOutWeeks) weeks, when all three are done")
            }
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
            let opening: Double = (buyBuilding ? site.terms.downPayment : p.deposit) + p.fitOutCost + (buyMachines ? p.machineCost : 0)
            MBSegmented(selection: $buyBuilding, items: [false, true], title: { (b: Bool) -> String in b ? "Buy" : "Lease" }, style: .range, label: "Lease or buy")
            let monthlyPlace: Double? = buyBuilding ? mortgage(e, site) : site.terms.monthlyRent
            VStack(spacing: 0) {
                line("Paid to open", cur.compact(opening))
                if buyBuilding {
                    line("Price of the building", cur.compact(site.terms.purchasePrice))
                } else {
                    line("Rent a month", cur.compact(site.terms.monthlyRent))
                }
                line("Wages a month", cur.compact(p.monthlyWages))
                line("Other running costs a month", cur.compact(p.monthlyOverhead))
                if let monthlyPlace, let sales = p.salesADayToBreakEven(monthlyRent: monthlyPlace) {
                    line("Sales a day to break even", "\(Int(sales.rounded(.up)))")
                    line("Usual sales a day here", "\(Int(site.customersPerDay.rounded()))")
                }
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
