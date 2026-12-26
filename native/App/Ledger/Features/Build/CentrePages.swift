import SwiftUI
import GameCore
import Businesses
import Countries
import Property
import Simulation

struct SharedCityPage: View {
    var key: CityKey
    @Environment(GameStore.self) private var store
    @State private var state: SharedBuildState = .loading

    var body: some View {
        SharedPage(title: "Built together", identifier: "shared-city-page") {
            switch state {
            case .loading: SharedBusy()
            case .unavailable(let why): SharedProblem(why: why) { Task { await load() } }
            case .loaded(let city): lists(city)
            }
        }
        .task { await load() }
    }

    private func load() async {
        let fresh: SharedBuildState = await store.sharedBuildCity(key)
        if case .loaded = state, case .unavailable = fresh { return }
        state = fresh
    }

    @ViewBuilder private func lists(_ city: SharedBuildCity) -> some View {
        heading("Shopping centres")
        if city.centres.isEmpty { BuildNote(text: "No shopping centre in this city yet.") }
        ForEach(city.centres) { (row: CityCentreRow) in
            link(.centre(countryCode: key.countryCode, cityID: key.cityID, placeID: row.placeID), "shared-centre-\(row.placeID)") {
                SharedRow(title: row.name, detail: "\(row.address). \(row.occupied) of \(row.units) units taken") { chevron }
            }
        }
        heading("Built together")
        let ventures: [CityVenture] = city.ventures.filter { $0.status != .cancelled }
        if ventures.isEmpty { BuildNote(text: "You are in no joint build. Open a free plot you own to start one.") }
        ForEach(ventures) { (venture: CityVenture) in
            link(.venture(id: venture.id), "shared-venture-\(venture.id)") {
                SharedRow(title: venture.address, detail: venture.needsMySignature ? "Your turn" : venture.status.rawValue.capitalized) { chevron }
            }
        }
        heading("Pop-up places")
        let popups: [CityPopup] = city.specials?.popups ?? []
        if popups.isEmpty { BuildNote(text: "No pop-up in this city. Tap a free corner on the map to open one.") }
        ForEach(popups) { (popup: CityPopup) in
            link(.popup(countryCode: key.countryCode, cityID: key.cityID, placeID: popup.placeID), "shared-popup-\(popup.id)") {
                SharedRow(title: PopupWords.name(popup.kind), detail: popup.mine ? "Yours. \(PopupWords.left(popup))" : "\(popup.owner ?? "A player"). \(PopupWords.left(popup))") { chevron }
            }
        }
    }

    private var chevron: some View { Text("\u{203A}").mbFace(18, 700, MB.inkSoft).accessibilityHidden(true) }

    private func heading(_ text: String) -> some View { HomeHeading(text: text) }

    private func link<Inside: View>(_ route: SharedBuildRoute, _ identifier: String, @ViewBuilder label: () -> Inside) -> some View {
        Button { store.push(.sharedBuild(route)) } label: { label() }
            .buttonStyle(MBPressStyle())
            .accessibilityIdentifier(identifier)
    }
}

enum CentreWords {
    static func percent(_ mille: Int) -> String { Figures.percentChange(Double(mille - 1000) / 1000, decimals: 0) }

    static func newTenantMille(_ centre: CityCentre, unit: Int) -> Int {
        let anchorUnit = unit == 0
        return CityCentre.footfallMille(occupied: centre.occupied + 1, anchored: centre.anchored || anchorUnit, isAnchor: anchorUnit)
    }
}

struct CentrePage: View {
    var key: CityKey
    var placeID: String
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online: OnlineSession?
    @State private var centre: CityCentre?
    @State private var row: CityCentreRow?
    @State private var problem: String?
    @State private var loading = true
    @State private var sending = false
    @State private var pending: PendingAction?

    var body: some View {
        SharedPage(title: "Shopping centre", identifier: "centre-page",
                   subtitle: row.map { "\($0.address), \(key.cityID.capitalized)" } ?? "") {
            if loading {
                SharedBusy()
            } else if let problem, centre == nil {
                SharedProblem(why: problem) { Task { await load() } }
            } else if let centre {
                content(centre)
            } else {
                BuildNote(text: "This centre is not open any more.")
            }
        }
        .mbConfirm($pending)
        .task { await load() }
    }

    private func load() async {
        loading = centre == nil
        problem = nil
        do {
            centre = try await OnlineBackend.shared.centreRead(place: placeID)
            row = try await OnlineBackend.shared.centreList(country: key.countryCode, city: key.cityID).first { $0.placeID == placeID }
            await store.syncCentreTenancies()
        } catch {
            problem = SharedBuildWords.refusal(error)
        }
        loading = false
    }

    @ViewBuilder private func content(_ centre: CityCentre) -> some View {
        let mine: CityCentreUnit? = centre.units.first { $0.mine }
        let shown: Int = mine.map { centre.footfallMille(unit: $0.unit) } ?? CentreWords.newTenantMille(centre, unit: centre.units.first { $0.free && !$0.anchor }?.unit ?? 1)
        SharedHero(trade: "grocery")
        Text(centre.name).mbFace(22, 800, MB.ink, .title).accessibilityAddTraits(.isHeader)
        BuildNote(text: ownerLine(centre, mine: mine))
        if !centre.mine { AuthorSafetyButton(author: ContentAuthor(kind: .centre, ref: placeID, name: centre.owner ?? "this player")) }
        SharedFigures(items: [(CentreWords.percent(shown), centre.anchored ? "people, thanks to the anchor" : "people, thanks to the neighbours"),
                              ("\(centre.occupied) of \(centre.units.count)", "units taken"),
                              ("\(centre.units.reduce(0) { $0 + $1.m2 }) m\u{00B2}", "floor")])
        VStack(spacing: 0) {
            ForEach(centre.units) { (unit: CityCentreUnit) in
                MBHairline()
                unitRow(centre, unit: unit, mine: mine).padding(.vertical, MB.Space.xs)
            }
        }
        if let mine {
            Button("Leave this unit") { askLeave(centre, unit: mine) }
                .buttonStyle(BuildButtonStyle(kind: .outline))
                .disabled(sending)
                .accessibilityIdentifier("centre-leave")
        }
        if centre.mine && centre.occupied == 0 {
            Button("Close the centre") { askClose(centre) }
                .buttonStyle(BuildButtonStyle(kind: .outline))
                .disabled(sending)
                .accessibilityIdentifier("centre-close")
        }
    }

    private func ownerLine(_ centre: CityCentre, mine: CityCentreUnit?) -> String {
        if centre.mine { return "You own it." }
        let owner = centre.owner ?? "A player"
        return mine == nil ? "\(owner) owns it." : "\(owner) owns it. You rent one unit for one company."
    }

    @ViewBuilder private func unitRow(_ centre: CityCentre, unit: CityCentreUnit, mine: CityCentreUnit?) -> some View {
        let money: Currency? = store.sharedCurrency()
        if unit.free {
            SharedRow(title: unit.anchor ? "Anchor unit is free" : "Unit \(unit.unit + 1) is free",
                      detail: "\(unit.m2) m\u{00B2}, \(money?.amount(Double(unit.rent)) ?? "\(unit.rent)") a game month", dashed: true) {
                if centre.mine, let suggested = unit.suggested {
                    rentControls(unit, suggested: suggested)
                } else if !centre.mine && mine == nil {
                    SharedPill(title: "Rent", identifier: "centre-rent-\(unit.unit)") {
                        store.push(.sharedBuild(.rentUnit(countryCode: key.countryCode, cityID: key.cityID, placeID: placeID, unit: unit.unit)))
                    }
                }
            }
        } else {
            SharedRow(title: (unit.company ?? "A company") + (unit.mine ? " (yours)" : ""),
                      detail: unit.anchor ? "Anchor, \(unit.m2) m\u{00B2}" : "Unit \(unit.unit + 1), \(unit.m2) m\u{00B2}", trade: unit.trade) {
                if !unit.mine { AuthorSafetyButton(author: ContentAuthor(kind: .unit, ref: "\(placeID)|\(unit.unit)", name: unit.company ?? "this company"), compact: true) }
            }
                .accessibilityElement(children: .contain)
            if centre.mine && !unit.mine, let paid = unit.paidAt {
                RealTimeLabel("Rent last arrived, or the unit was taken, \(RealTimeWords.when(Date(timeIntervalSince1970: paid))).", identifier: "centre-paid-\(unit.unit)")
            }
            if centre.mine && unit.unpaid == true {
                Button("Remove, no rent for 30 real days") { removeUnpaid(unit) }
                    .buttonStyle(BuildButtonStyle(kind: .outline))
                    .disabled(sending)
                    .accessibilityIdentifier("centre-remove-\(unit.unit)")
            }
        }
    }

    private func rentControls(_ unit: CityCentreUnit, suggested: Int) -> some View {
        let range: ClosedRange<Int> = CityCentre.rentRange(suggested: suggested)
        let step: Int = max(1, suggested / 20)
        return HStack(spacing: MB.Space.xs) {
            nudge(.minus, "Lower the rent", "centre-rent-down-\(unit.unit)", off: sending || unit.rent <= range.lowerBound) {
                setRent(unit, max(range.lowerBound, unit.rent - step))
            }
            nudge(.plus, "Raise the rent", "centre-rent-up-\(unit.unit)", off: sending || unit.rent >= range.upperBound) {
                setRent(unit, min(range.upperBound, unit.rent + step))
            }
        }
    }

    private func nudge(_ icon: MBIcon, _ label: String, _ id: String, off: Bool, _ action: @escaping () -> Void) -> some View {
        Button {
            MBHaptics.play(.tick)
            action()
        } label: {
            MBIconView(icon, size: MB.Icon.s, color: MB.ink)
                .frame(width: MB.Space.touch, height: MB.Space.touch)
                .background(Circle().fill(MBInk(MB.well)))
                .contentShape(Circle())
        }
        .buttonStyle(MBPressStyle())
        .disabled(off)
        .accessibilityLabel(label)
        .accessibilityIdentifier(id)
    }

    private func setRent(_ unit: CityCentreUnit, _ rent: Int) {
        run {
            do { _ = try await OnlineBackend.shared.centreSetRent(place: placeID, unit: unit.unit, rent: rent) } catch { return SharedBuildWords.refusal(error) }
            SharedBuildCache.held = [:]
            return nil
        }
    }

    private func askLeave(_ centre: CityCentre, unit: CityCentreUnit) {
        pending = PendingAction(title: "Leave \(centre.name)?", message: "You get the deposit back, less any unpaid rent.", button: "Leave", destructive: true) {
            run { await store.leaveCentreUnit(place: placeID, unit: unit.unit, online: online) }
        }
    }

    private func removeUnpaid(_ unit: CityCentreUnit) {
        run {
            do { _ = try await OnlineBackend.shared.centreRemove(place: placeID, unit: unit.unit) } catch { return SharedBuildWords.refusal(error) }
            SharedBuildCache.held = [:]
            return nil
        }
    }

    private func askClose(_ centre: CityCentre) {
        pending = PendingAction(title: "Close \(centre.name)?", message: "The building stays yours.", button: "Close", destructive: true) {
            run {
                do { try await OnlineBackend.shared.centreClose(place: placeID) } catch { return SharedBuildWords.refusal(error) }
                SharedBuildCache.held = [:]
                return nil
            }
        }
    }

    private func run(_ work: @escaping @MainActor () async -> String?) {
        guard !sending else { return }
        sending = true
        Task { @MainActor in
            defer { sending = false }
            if let why = await work() {
                store.show(why, tone: "warn")
            } else {
                MBHaptics.play(.outcomeGood)
                await load()
            }
        }
    }
}

struct CentreRentPage: View {
    var key: CityKey
    var placeID: String
    var unit: Int
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online: OnlineSession?
    @Environment(\.dismiss) private var dismiss
    @State private var centre: CityCentre?
    @State private var problem: String?
    @State private var loading = true
    @State private var sending = false
    @State private var chosen: Int?

    var body: some View {
        SharedPage(title: "Rent a unit", identifier: "centre-rent-page", subtitle: centre?.name ?? "") {
            if loading {
                SharedBusy()
            } else if let problem, centre == nil {
                SharedProblem(why: problem) { Task { await load() } }
            } else if let centre, let found = centre.units.first(where: { $0.unit == unit && $0.free }) {
                form(centre, found)
            } else {
                BuildNote(text: "This unit is taken.")
            }
        }
        .task { await load() }
    }

    private func load() async {
        loading = centre == nil
        problem = nil
        do { centre = try await OnlineBackend.shared.centreRead(place: placeID) } catch { problem = SharedBuildWords.refusal(error) }
        loading = false
    }

    private var companies: [Company] { store.engine?.cityCentreCompanies(country: key.countryCode) ?? [] }

    @ViewBuilder private func form(_ centre: CityCentre, _ found: CityCentreUnit) -> some View {
        let money: Currency? = store.sharedCurrency()
        let rent: String = money?.amount(Double(found.rent)) ?? "\(found.rent)"
        let months: Int = CityTuning.bundled.rules.depositMonths
        let deposit: Int = found.rent * months
        let pay: Int = found.rent + deposit
        let company: Company? = companies.first { $0.id == chosen } ?? companies.first
        let anchorName: String? = centre.units.first { $0.anchor && !$0.free }?.company
        MBArt(.file("premises.shop-medium.1"))
            .frame(height: 150)
            .frame(maxWidth: .infinity)
            .clipShape(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous))
            .accessibilityHidden(true)
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("\(found.anchor ? "Anchor unit" : "Unit \(found.unit + 1)"), \(centre.name)").mbFace(20, 800, MB.ink, .title)
            BuildNote(text: "\(found.m2) m\u{00B2}" + (anchorName.map { " next to \($0)" } ?? ""))
            if companies.isEmpty {
                BuildNote(text: "You have no company in this country.")
                Button("Start a business") { store.push(.newCompany) }
                    .buttonStyle(BuildButtonStyle(kind: .outline))
            } else {
                ForEach(companies) { (item: Company) in
                    Button { chosen = item.id } label: {
                        SharedRow(title: item.name, detail: "Your company", trade: item.type) {
                            if item.id == company?.id { MBIconView(.check, size: MB.Icon.s, color: MB.gain) }
                        }
                    }
                    .buttonStyle(MBPressStyle())
                    .accessibilityAddTraits(item.id == company?.id ? [.isSelected] : [])
                    .accessibilityIdentifier("centre-company-\(item.id)")
                }
            }
            BuildLine(label: "Rent a game month", value: rent)
            BuildLine(label: "Deposit, \(months) months", value: money?.amount(Double(deposit)) ?? "\(deposit)")
            BuildLine(label: "People at your door", value: "\(Figures.percent(Double(CentreWords.newTenantMille(centre, unit: found.unit) - 1000) / 1000, decimals: 0)) more", tint: MB.gain)
            BuildNote(text: "Rent is paid when your game reaches month end. Miss \(CityTuning.bundled.rules.missedPeriodsLimit) months and you lose the unit. Leave when you like: you get the deposit back, less any unpaid rent.")
        }
        .padding(MB.Space.l)
        .mbCard(lift: .flat)
        SharedFigures(items: [(money?.amount(Double(pay)) ?? "\(pay)", "pay now"), (money?.amount(store.engine?.state.cash ?? 0) ?? "", "in the bank")])
        Button("Sign and pay") { if let company { sign(company, rent: found.rent) } }
            .buttonStyle(BuildButtonStyle())
            .disabled(sending || company == nil)
            .accessibilityIdentifier("centre-sign")
    }

    private func sign(_ company: Company, rent: Int) {
        guard !sending else { return }
        sending = true
        Task { @MainActor in
            defer { sending = false }
            if let why = await store.rentCentreUnit(place: placeID, unit: unit, companyID: company.id, atMost: rent, online: online) {
                store.show(why, tone: "warn")
            } else {
                MBHaptics.play(.outcomeGood)
                store.show("\(company.name) moved in.", tone: "good")
                dismiss()
            }
        }
    }
}

struct CentreSetupPage: View {
    var key: CityKey
    var placeID: String
    @Environment(GameStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var units = 5
    @State private var quote: CityCentreQuote?
    @State private var problem: String?
    @State private var sending = false

    var body: some View {
        SharedPage(title: "Open a shopping centre", identifier: "centre-setup-page") {
            BuildNote(text: "You keep the building. Other players rent the shops inside. The biggest unit is the anchor: a shop, gym or leisure company there brings people to all.")
            TextField("Name of the centre", text: $name)
                .textFieldStyle(.roundedBorder)
                .frame(minHeight: MB.Space.touch)
                .accessibilityIdentifier("centre-name")
            HStack {
                Text("\(units) units").mbFace(14, 700, MB.ink)
                Spacer(minLength: MB.Space.s)
                MBStepper(value: Binding<Double>(get: { Double(units) }, set: { (next: Double) in units = Int(next) }), range: 3...12, label: "Units")
                    .accessibilityIdentifier("centre-units")
            }
            if let problem {
                SharedProblem(why: problem) { Task { await load() } }
            } else if let quote {
                let money: Currency? = store.sharedCurrency()
                BuildLine(label: "Anchor, \(quote.anchorM2) m\u{00B2}", value: "\(money?.amount(Double(quote.anchorRent)) ?? "\(quote.anchorRent)") a game month")
                BuildLine(label: "Each other unit, \(quote.unitM2) m\u{00B2}", value: "\(money?.amount(Double(quote.unitRent)) ?? "\(quote.unitRent)") a game month")
                Button("Open the centre") { open(quote) }
                    .buttonStyle(BuildButtonStyle())
                    .disabled(sending || name.trimmingCharacters(in: .whitespaces).isEmpty)
                    .accessibilityIdentifier("centre-open")
            } else {
                SharedBusy()
            }
        }
        .task(id: units) { await load() }
    }

    private func load() async {
        quote = nil
        problem = nil
        do { quote = try await OnlineBackend.shared.centreQuote(place: placeID, units: units) } catch {
            if !Task.isCancelled { problem = SharedBuildWords.refusal(error) }
        }
    }

    private func open(_ quote: CityCentreQuote) {
        guard !sending else { return }
        sending = true
        Task { @MainActor in
            defer { sending = false }
            do {
                _ = try await OnlineBackend.shared.centreOpen(place: placeID, name: name.trimmingCharacters(in: .whitespaces), units: units,
                                                              unitRent: quote.unitRent, anchorRent: quote.anchorRent)
                SharedBuildCache.held = [:]
                MBHaptics.play(.outcomeGood)
                dismiss()
            } catch {
                store.show(SharedBuildWords.refusal(error), tone: "warn")
            }
        }
    }
}
