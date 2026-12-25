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
    enum Step: Int { case trade, about, place, look, ready }

    @Environment(GameStore.self) var store
    @Environment(\.dynamicTypeSize) private var typeSize
    @State var step: Step = .trade
    @State var draft = NewCompanyDraft(tradeID: "", cityID: "", name: "", pick: nil)
    @State var estimator = StartEstimator()
    @State var summary: FoundCompanySummary?
    @State var query = ""
    @State var fitsCash = false
    @State var fastPayback = false
    @State var handsOffOnly = false
    @State var skillOnly = false
    @State var sector = "All"
    @State var showFilter = false
    @State var showParts = false
    @State var showPapers = false
    @State var looking: PlaceLook?
    @State var placeSort = PlaceSort.rent
    @State var showBackdrops = false
    @State var showCities = false
    @State private var pickedTown = false
    @State var refusal: String?
    @State var signature = SignatureInk()
    @State var founding = false
    @State var showDetails = false
    @State var showAllTrades = false
    @State var starts: [String]?
    @State var needs: [String: TradeSupply] = [:]
    @State var firstPick: String?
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
                }
            }
            .id(step)
            .transition(.opacity.combined(with: .offset(x: 12)))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .safeAreaInset(edge: .bottom, spacing: 0) { bottomBar }
        .mbScreen(title: pageTitle, subtitle: pageCount, showsBack: true) { headerCity }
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
        .mbSheet(isPresented: $showFilter, title: "Filter", detent: .page) { filterSheet }
        .mbSheet(isPresented: $showParts, title: "Change parts", detent: .page) { partsSheet }
        .mbSheet(isPresented: $showPapers, title: "Papers", detent: .fit) { papersSheet }
        .mbSheet(isPresented: $showBackdrops, title: "Backdrop", detent: .page) { backdropSheet }
        .mbSheet(item: $looking, title: { _ in "The place" }, detent: .fit) { (look: PlaceLook) in placeCard(look) }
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
        }
    }

    private var pageCount: String { firstPage ? firstDay : FoundCompanyScreen.stepLine(step) }

    static let stepTotal = 4

    static func stepLine(_ step: Step) -> String { "Step \(max(1, step.rawValue)) of \(stepTotal)" }

    @ViewBuilder private var headerCity: some View {
        if (step == .trade && !firstPage) || step == .place {
            Button {
                MBHaptics.play(.tick)
                showCities = true
            } label: {
                HStack(spacing: MB.Space.xxs) {
                    Text(summary?.cityName ?? "City").mbText(.buttonS, color: MB.ink).lineLimit(1).minimumScaleFactor(0.7)
                    MBIconView(.chevronUpChevronDown, size: MB.Icon.s, color: MB.ink)
                }
                .frame(minHeight: MB.Space.touch)
                .contentShape(Rectangle())
            }
            .buttonStyle(MBPressStyle())
            .accessibilityIdentifier("found-city")
        }
    }

    var currency: Currency? { summary?.currency ?? store.engine?.homeCurrency }

    func go(_ next: Step) {
        if step == .about && next == .place { store.tutorialSaw(.tradeList) }
        if step == .look && next == .ready { store.tutorialSaw(.setupForm) }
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

    func select(_ t: TradeChoice) {
        if t.choosable {
            if draft.tradeID != t.id {
                draft.tradeID = t.id
                draft.pick = nil
                draft.choices = SetupChoices()
                draft.choices.colour = PosterColours.shop[0]
                draft.sizeOverride = nil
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
        let cities: [CityChoice] = summary?.cities ?? []
        let openCount: Int = cities.filter(\.choosable).count
        let only: String? = openCount == 1 ? cities.first { $0.choosable }?.name : nil
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            CityPageHeading(title: only.map { "Only \($0) is open now" } ?? "You start in \(summary?.cityName ?? "your city")",
                            text: only == nil ? "Big cities bring more guests and higher rent." : "The other cities open one by one as it fills up.")
            VStack(spacing: 0) {
                ForEach(cities) { (c: CityChoice) in
                    Button { pickCity(c.id) } label: { cityRow(c) }
                        .buttonStyle(MBRowButtonStyle())
                        .disabled(!c.choosable)
                        .accessibilityIdentifier("found-city-\(c.id)")
                    MBHairline()
                }
            }
            if let only, let c = cities.first(where: { $0.choosable }) {
                Button("Choose \(only)") { pickCity(c.id) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .accessibilityIdentifier("found-city-choose")
            }
        }
        .padding(.horizontal, MB.Space.page)
        .padding(.bottom, MB.Space.l)
    }

    private func cityRow(_ c: CityChoice) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(c.name).mbText(.name, color: c.id == draft.cityID ? MB.brass : MB.ink)
                Text(c.detail).mbText(.caption, color: MB.inkSoft)
            }
            Spacer(minLength: MB.Space.s)
            Text(c.choosable ? c.rentWord : "Opens later").mbText(.caption, color: c.choosable ? c.rentTone : MB.inkSoft)
            if c.id == draft.cityID { MBIconView(.check, size: MB.Icon.s, color: MB.brass) }
        }
        .opacity(c.choosable ? 1 : 0.55)
        .frame(minHeight: MB.Space.touch)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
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

    func apply(_ a: PlanAlternative) {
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
        } else if a.id == "smaller", let size = a.size {
            draft.sizeOverride = size
            draft.pick = nil
        }
    }

    func short(_ v: Double) -> String { currency?.amount(v) ?? "" }

    @ViewBuilder private func detailsSheet(_ s: FoundCompanySummary) -> some View {
        if let plan = s.plan {
            FoundingDetailsSheet(plan: plan, summary: s, keepingReserve: draft.choices.putInto == nil,
                                 useAll: { draft.choices.putInto = max(0, plan.available - plan.registrationAndCapital) },
                                 useReserve: { draft.choices.putInto = nil },
                                 apply: { (a: PlanAlternative) in apply(a) },
                                 done: { showDetails = false })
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
                if step == .ready, let refusal {
                    Text(refusal).mbText(.caption, color: MB.loss)
                        .accessibilityIdentifier("register-refusal")
                }
                if step == .ready { FoundingSignStrip(signature: $signature) }
                primary
            }
            .padding(.horizontal, MB.Space.page)
            .padding(.vertical, MB.Space.s)
            .frame(maxWidth: .infinity)
            .background { Rectangle().fill(MBInk(MB.ground)).ignoresSafeArea(edges: .bottom) }
        }
    }

    private var needsPlacePick: Bool { picksPlace && draft.pick == nil }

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
            nextButton(needsPlacePick ? "Pick a place first" : picksPlace ? "Take this place" : "Next", .look,
                       blocked: summary?.plan == nil || blockedReason != nil || needsPlacePick)
        case .look:
            nextButton("Next, get ready to open", .ready, blocked: false)
        case .ready:
            Button(signature.isReal ? "Open \(shownName)" : "Sign the paper first") { found() }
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
            .coachAnchor(next == .look ? (picksPlace ? CoachStop.foundPlace : CoachStop.foundWork) : CoachStop.foundLook, enabled: !blocked)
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
