import SwiftUI
import GameCore
import Countries
import Businesses
import Finance
import Simulation

enum FoundingBack: Equatable {
    case leave, firstChoices
    case step(FoundCompanyScreen.Step)

    static func from(_ step: FoundCompanyScreen.Step, seeingAll: Bool, hasFirstChoices: Bool) -> FoundingBack {
        if let earlier = FoundCompanyScreen.Step(rawValue: step.rawValue - 1) { return .step(earlier) }
        return seeingAll && hasFirstChoices ? .firstChoices : .leave
    }
}

struct FoundCompanyScreen: View {
    enum Step: Int { case trade, about, place, look, ready, sign }

    @Environment(GameStore.self) var store
    @Environment(\.dynamicTypeSize) private var typeSize
    @State var step: Step = .trade
    @State var draft = NewCompanyDraft(tradeID: "", cityID: "", name: "", pick: nil)
    @State var estimator = StartEstimator()
    @State var summary: FoundCompanySummary?
    @State private var query = ""
    @State private var fitsCash = false
    @State private var fastPayback = false
    @State private var handsOffOnly = false
    @State private var skillOnly = false
    @State private var sector = "All"
    @State var showCities = false
    @State private var pickedTown = false
    @State private var refusal: String?
    @State var signature = SignatureInk()
    @State private var founding = false
    @State var showDetails = false
    @State private var showAllTrades = false
    @State private var starts: [String]?
    @State private var needs: [String: TradeSupply] = [:]
    @State private var firstPick: String?
    @State var onMap = false

    private var key: String {
        FoundingRefresh.key(draft: draft, cash: summary?.cash ?? 0, shown: estimator.shown) + "|\(CityTowns.shared.revision)"
    }

    private func firstTown(_ e: GameEngine) -> String {
        CityTownRow.rows(e.cityTownFacts(), reads: CityTowns.shared.reads).forFounding(home: e.state.homeCountryCode).landing(e.state.player.cityID)
    }

    var body: some View {
        VStack(spacing: MB.Space.m) {
            Group {
                switch step {
                case .trade: tradeStep
                case .about: aboutStep
                case .place: placeStep
                case .look: lookStep
                case .ready: readyStep
                case .sign: signStep
                }
            }
            .id(step)
            .transition(.opacity.combined(with: .offset(x: 12)))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .safeAreaInset(edge: .bottom, spacing: 0) { bottomBar }
        .mbScreen(title: pageTitle, subtitle: pageCount, showsBack: true)
        .mbBack(backMove == .leave ? nil : { back() })
        .swipeBackEnabled(canStep: { backMove != .leave }, step: { back() })
        .mbPageLook(MBAppLook.city)
        .mbSheet(isPresented: $showCities, title: "City", detent: .fit) { cityList }
        .task(id: showCities) {
            guard let home = store.engine?.state.homeCountryCode else { return }
            await CityTowns.shared.load([home])
        }
        .onChange(of: CityTowns.shared.revision) { _, _ in
            guard !pickedTown, step == .trade, !draft.cityID.isEmpty, let e = store.engine else { return }
            draft.cityID = firstTown(e)
        }
        .navigationDestination(isPresented: $onMap) { foundingMap }
        .mbSheet(isPresented: $showDetails, title: "Price details", detent: .page) {
            if let s = summary { detailsSheet(s) }
        }
        .task(id: "\(draft.cityID)|\(draft.tradeID)") {
            guard let e = store.engine else { return }
            if draft.cityID.isEmpty { draft.cityID = firstTown(e); return }
            estimator.warm(e, cityID: draft.cityID, chosen: draft.tradeID)
        }
        .task(id: key) { await rebuild() }
        .task(id: draft.cityID.isEmpty) { await chooseStarts() }
        .onDisappear { estimator.cancelWarm() }
    }

    private func rebuild() async {
        guard let e = store.engine, !draft.cityID.isEmpty else { return }
        let d: NewCompanyDraft = draft
        let done: [String: StartEstimate] = estimator.done
        let reads: [String: CityCountryRead] = CityTowns.shared.reads
        let built = await Task.detached(priority: .userInitiated) { FoundCompanySummary.make(e, draft: d, estimates: done, reads: reads) }.value
        if !Task.isCancelled, built != summary { summary = built }
    }

    private func chooseStarts() async {
        guard !draft.cityID.isEmpty else { return }
        let chosen: [String] = await store.firstStartChoices()
        if let e = store.engine, !chosen.isEmpty {
            let supply: [TradeSupply] = e.tradeSupply(day: StartChoices.day(Date()), tradeIDs: chosen)
            needs = Dictionary(supply.map { (s: TradeSupply) -> (String, TradeSupply) in (s.tradeID, s) }, uniquingKeysWith: { (a: TradeSupply, _: TradeSupply) -> TradeSupply in a })
        }
        starts = chosen
    }

    private var firstChoices: [TradeChoice] {
        guard let s = summary else { return [] }
        return (starts ?? []).compactMap { id in s.trades.first { $0.id == id } }
    }

    private var choosingStarts: Bool { !showAllTrades && starts == nil && store.engine?.isFirstFounding == true }

    private var onlyFour: Bool { !showAllTrades && !firstChoices.isEmpty }

    private var firstPage: Bool { step == .trade && (onlyFour || choosingStarts) }

    private var firstDay: String {
        let city: String = summary?.cityName ?? store.engine.flatMap { (e: GameEngine) -> String? in e.homeCountry.cities.first { $0.id == e.state.player.cityID }?.name } ?? ""
        let day: Int = store.engine.map { (e: GameEngine) -> Int in GameDay.number(week: e.state.week, day: e.state.day) } ?? 1
        return city.isEmpty ? "Day \(day)" : "\(city), day \(day)"
    }

    private var pageTitle: String {
        switch step {
        case .trade: return firstPage ? "Your first company" : "Found a company"
        case .about: return "Start a company"
        case .place: return picksPlace ? "Pick a place" : "Where you work"
        case .look: return "Make it yours"
        case .ready: return "Ready to open"
        case .sign: return "Sign"
        }
    }

    private var pageCount: String { firstPage ? firstDay : "\(max(1, step.rawValue)) of 5" }

    var currency: Currency? { summary?.currency ?? store.engine?.homeCurrency }

    func go(_ next: Step) {
        if step == .about && next == .place { store.tutorialSaw(.tradeList) }
        if step == .ready && next == .sign { store.tutorialSaw(.setupForm) }
        MBHaptics.play(.pressMain)
        MBSound.play(.tapMain)
        withAnimation(MBMotion.enter) { step = next }
        if next == .place && draft.pick?.place == nil { onMap = mapNeed != nil }
    }

    private var backMove: FoundingBack {
        FoundingBack.from(step, seeingAll: showAllTrades, hasFirstChoices: !firstChoices.isEmpty)
    }

    private func back() {
        guard !founding else { return }
        switch backMove {
        case .leave: break
        case .firstChoices: withAnimation(MBMotion.enter) { showAllTrades = false }
        case .step(let earlier): withAnimation(MBMotion.enter) { step = earlier }
        }
    }

    private var filtering: Bool {
        !query.trimmingCharacters(in: .whitespaces).isEmpty || fitsCash || fastPayback || handsOffOnly || skillOnly || sector != "All"
    }

    private func clearFilters() {
        query = ""
        fitsCash = false
        fastPayback = false
        handsOffOnly = false
        skillOnly = false
        sector = "All"
    }

    private func shown(_ s: FoundCompanySummary) -> [TradeChoice] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        let known: [Int] = s.trades.filter { $0.choosable }.compactMap { $0.paybackHigh }.sorted()
        let cut: Int = known.isEmpty ? 0 : known[(known.count - 1) / 3]
        return s.trades.filter { t in
            if !q.isEmpty && !(t.name.lowercased().contains(q) || t.sector.lowercased().contains(q)) { return false }
            if sector != "All" && t.sector != sector { return false }
            if fitsCash && !t.choosable { return false }
            if handsOffOnly && !t.handsOff { return false }
            if skillOnly && !t.needsSkill { return false }
            if fastPayback { guard let h = t.paybackHigh, h <= cut else { return false } }
            return true
        }
    }

    private func select(_ t: TradeChoice) {
        if t.choosable {
            if draft.tradeID != t.id {
                draft.tradeID = t.id
                draft.pick = nil
                draft.choices = SetupChoices()
                draft.choices.colour = PosterColours.shop[0]
                signature = SignatureInk()
            }
            MBSound.play(.select)
            go(.about)
        } else {
            MBHaptics.play(.refuse)
            MBSound.play(.refuse)
            if let r = t.reason { store.tell("", r, tone: "warn") }
        }
    }

    private func pickCity(_ id: String) {
        pickedTown = true
        draft.cityID = id
        if step == .trade { draft.tradeID = "" }
        draft.pick = nil
        showCities = false
    }

    private var cityList: some View {
        VStack(spacing: 0) {
            ForEach(summary?.cities ?? []) { c in
                Button { pickCity(c.id) } label: {
                    MBRow(title: c.name, subtitle: c.detail) {
                        if c.id == draft.cityID { Text("Chosen").mbText(.caption, color: MB.brass) }
                    }
                }
                .buttonStyle(MBRowButtonStyle())
                .disabled(!c.choosable)
                .accessibilityIdentifier("found-city-\(c.id)")
            }
        }
    }

    func cityChip(_ title: String) -> some View {
        MBChip(title: title) { showCities = true }
            .accessibilityIdentifier("found-city")
    }

    private var tradeColumns: [GridItem] { [GridItem(.flexible(), spacing: MB.Space.gutter), GridItem(.flexible(), spacing: MB.Space.gutter)] }

    private var tradeStep: some View {
        MBScroll {
            if !firstPage {
                Text("Every trade").mbText(.cardTitle, color: MB.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if choosingStarts {
                LazyVGrid(columns: tradeColumns, spacing: MB.Space.gutter) {
                    ForEach(0..<StartChoices.count, id: \.self) { _ in MBSkeletonCard(kind: .half) }
                }
            } else if onlyFour, let s = summary {
                FirstTradePage(city: s.cityName, choices: firstChoices, needs: needs, currency: s.currency, startMoney: s.cash, picked: $firstPick,
                               open: { (t: TradeChoice) in select(t) }, seeAll: { showAllTrades = true })
            } else {
                everyTrade
                Text("Nothing is guaranteed: a new business can lose money at first.")
                    .mbText(.caption, color: MB.inkFaint)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    @ViewBuilder private var everyTrade: some View {
        MBField(text: $query, placeholder: "Search trades")
            .accessibilityIdentifier("start-search")
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: MB.Space.s) {
                MBChip(title: "Fits my cash", isSelected: fitsCash) { fitsCash.toggle() }
                MBChip(title: "Fast payback", isSelected: fastPayback) { fastPayback.toggle() }
                MBChip(title: "Hands-off", isSelected: handsOffOnly) { handsOffOnly.toggle() }
                MBChip(title: "Skill", isSelected: skillOnly) { skillOnly.toggle() }
                cityChip("Priced for \(summary?.cityName ?? "your city")")
            }
        }
        if let s = summary {
            MBSegmented(selection: $sector, items: ["All"] + s.sectors, title: { $0 }, style: .tabs, label: "Sector")
            tradeList(s)
        } else {
            LazyVGrid(columns: tradeColumns, spacing: MB.Space.gutter) {
                ForEach(0..<6, id: \.self) { _ in MBSkeletonCard(kind: .half) }
            }
        }
    }

    @ViewBuilder private func tradeList(_ s: FoundCompanySummary) -> some View {
        let list: [TradeChoice] = shown(s)
        if list.isEmpty {
            MBEmptyState.nothingFound(title: "No trade matches.", actionTitle: "Clear filters", action: { clearFilters() })
        } else {
            if !s.suggested.isEmpty && !filtering {
                Text("Suggested for your cash").mbText(.cardTitle, color: MB.ink).frame(maxWidth: .infinity, alignment: .leading)
                LazyVGrid(columns: tradeColumns, spacing: MB.Space.gutter) {
                    ForEach(s.suggested.compactMap { id in s.trades.first { $0.id == id } }) { t in tradeCard(t, s) }
                }
                Text("Every trade").mbText(.cardTitle, color: MB.ink).frame(maxWidth: .infinity, alignment: .leading)
            }
            LazyVGrid(columns: tradeColumns, spacing: MB.Space.gutter) {
                ForEach(list) { t in tradeCard(t, s) }
            }
        }
    }

    private func tradeCard(_ t: TradeChoice, _ s: FoundCompanySummary) -> some View {
        TradeChoiceCard(choice: t, selected: t.id == draft.tradeID, currency: s.currency) { select(t) }
            .equatable()
            .animation(MBMotion.fade, value: t.payback)
            .coachAnchor(.tradeList, enabled: t.id == s.trades.first(where: { $0.choosable })?.id)
    }

    private func makePick(_ plan: NewCompanyPlan, index: Int?, buy: Bool) -> NewCompanyPlan.Pick? {
        guard plan.premisesKind == .place else { return nil }
        let buying: Bool = buy && (plan.options.first { $0.index == (index ?? plan.standardIndex) }?.canBuy ?? false)
        if index == nil && !buying { return nil }
        if let spot = draft.pick?.place, index == NewCompanyPlan.Pick.mapIndex { return .onMap(spot, buy: buying) }
        return NewCompanyPlan.Pick(listingIndex: index ?? plan.standardIndex, buy: buying)
    }

    func rentBinding(_ plan: NewCompanyPlan) -> Binding<Int?> {
        Binding(get: { draft.pick?.listingIndex }, set: { draft.pick = makePick(plan, index: $0, buy: draft.pick?.buy ?? false) })
    }

    func buyBinding(_ plan: NewCompanyPlan) -> Binding<Bool> {
        Binding(get: { draft.pick?.buy ?? false }, set: { draft.pick = makePick(plan, index: draft.pick?.listingIndex, buy: $0) })
    }

    private func apply(_ a: PlanAlternative) {
        if a.id == "lean" {
            draft.choices.optionalEquipment = false
            draft.choices.team = .minimum
            draft.choices.stock = draft.choices.stock == .full ? .half : .none
            draft.choices.putInto = nil
        } else if a.id == "rent", let p = draft.pick {
            var rented: NewCompanyPlan.Pick = p
            rented.buy = false
            rented.financing = nil
            draft.pick = rented
        }
    }

    func card<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s, content: content)
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
    }

    func short(_ v: Double) -> String { currency?.amount(v) ?? "" }

    @ViewBuilder private func detailsSheet(_ s: FoundCompanySummary) -> some View {
        if let plan = s.plan {
            FoundingDetailsSheet(plan: plan, summary: s, customAmount: draft.choices.putInto != nil,
                                 useAll: { draft.choices.putInto = max(0, plan.available - plan.registrationAndCapital) },
                                 useReserve: { draft.choices.putInto = nil },
                                 apply: { (a: PlanAlternative) in apply(a) },
                                 premises: premisesText(plan),
                                 channel: (draft.choices.channel ?? .consumers).title)
        }
    }

    func premisesText(_ plan: NewCompanyPlan) -> String {
        switch plan.premisesKind {
        case .none: return "None needed"
        case .home: return "Starts at home"
        case .place:
            let o = plan.options.first { $0.index == (plan.pick?.listingIndex ?? plan.standardIndex) }
            return ((plan.pick?.buy ?? false) ? "Buy: " : "Rent: ") + (o?.name ?? "a place")
        }
    }

    var blockedReason: String? {
        guard let plan = summary?.plan else { return "This company can no longer be priced." }
        if let refusal = plan.firstRun?.refusal { return refusal }
        if plan.registrationShortfall > 0 { return "Needs \(short(plan.registrationShortfall)) more cash." }
        return summary?.placeBlocks == true ? summary?.placeRefusal : nil
    }

    var picksPlace: Bool { summary?.plan?.premisesKind == .place }

    var selectedChoice: TradeChoice? {
        summary?.trades.first { $0.id == draft.tradeID && $0.choosable }
    }

    @ViewBuilder private var bottomBar: some View {
        if step != .trade {
            VStack(spacing: MB.Space.s) {
                if step != .about, let r = blockedReason {
                    Text(r).mbText(.caption, color: MB.caution)
                }
                if step == .sign, let refusal {
                    Text(refusal).mbText(.caption, color: MB.loss)
                        .accessibilityIdentifier("register-refusal")
                }
                primary
            }
            .padding(.horizontal, MB.Space.page)
            .padding(.vertical, MB.Space.s)
            .frame(maxWidth: .infinity)
            .background { Rectangle().fill(MBInk(MB.ground)).ignoresSafeArea(edges: .bottom) }
        }
    }

    @ViewBuilder private var primary: some View {
        switch step {
        case .trade:
            EmptyView()
        case .about:
            Button("Open my own") { go(.place) }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .disabled(selectedChoice == nil)
                .coachAnchor(.foundContinue, enabled: selectedChoice != nil)
                .accessibilityIdentifier("new-company-start")
        case .place:
            nextButton(picksPlace ? "Take this place" : "Next", .look, blocked: summary?.plan == nil || blockedReason != nil)
        case .look:
            nextButton("Next, get ready to open", .ready, blocked: false)
        case .ready:
            nextButton("Next, money and signature", .sign, blocked: blockedReason != nil)
        case .sign:
            Button(signature.isReal ? "Found" : "Sign above first") { found() }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .disabled(blockedReason != nil || founding || !signature.isReal)
                .coachAnchor(.foundPay, enabled: signature.isReal && !founding)
                .accessibilityIdentifier("new-company-pay")
        }
    }

    private func nextButton(_ title: String, _ next: Step, blocked: Bool) -> some View {
        Button(title) { go(next) }
            .buttonStyle(MBPrimaryButtonStyle(size: .large))
            .disabled(blocked)
            .coachAnchor(next == .look ? (picksPlace ? CoachStop.foundPlace : CoachStop.foundWork) : next == .ready ? CoachStop.foundLook : CoachStop.foundReady)
            .accessibilityIdentifier("new-company-review")
    }

    private func found() {
        guard let e = store.engine, let s = summary, let plan = s.plan, !founding else { return }
        refusal = nil
        if NameFilter.isBlocked(draft.name.trimmingCharacters(in: .whitespaces)) {
            refusal = "That name is not allowed."
            return
        }
        let name: String = shownName
        if let pick = draft.pick, pick.buy {
            MBHaptics.play(.pressMain)
            store.push(.contractDeal(.founding(FoundingOrder(tradeID: draft.tradeID, cityID: draft.cityID, size: draft.size(e), name: name,
                                                            pick: pick, choices: draft.choices))))
            return
        }
        founding = true
        let cashBefore: Double = s.cash
        let first: Bool = !e.state.companies.contains { $0.status.isLive }
        let request = FoundingRequest(tradeID: draft.tradeID, cityID: draft.cityID, size: draft.size(e), name: name, pick: draft.pick, choices: draft.choices)
        switch CompanyFounding.commit(request, store: store) {
        case .founded(let id, let note):
            CompanyFounding.celebrate(companyID: id, tradeID: draft.tradeID, cityID: draft.cityID, cost: plan.price, funded: plan.firstRun != nil, cashBefore: cashBefore, first: first, store: store)
            if let note { store.tell("", note, tone: "warn") }
            Task {
                await MBMotion.sleep(0.25)
                store.popToRoot(store.tab)
            }
        case .refused(let why):
            founding = false
            refusal = why
            MBHaptics.play(.refuse)
            MBSound.play(.refuse)
        }
    }
}
