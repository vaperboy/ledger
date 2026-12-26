import SwiftUI
import GameCore
import Countries
import Businesses
import Finance
import Simulation

enum FoundingBack: Equatable {
    case leave, firstChoices
    case step(StartCompanyScreen.Step)

    static func from(_ step: StartCompanyScreen.Step, seeingAll: Bool, hasFirstChoices: Bool) -> FoundingBack {
        if step == .registered { return .leave }
        if let earlier = StartCompanyScreen.Step(rawValue: step.rawValue - 1) { return .step(earlier) }
        return seeingAll && hasFirstChoices ? .firstChoices : .leave
    }
}

struct StartCompanyScreen: View {
    enum Step: Int { case trade, name, sign, registered }

    @Environment(GameStore.self) var store
    @State var step: Step = .trade
    @State var tradeID = ""
    @State var cityID = ""
    @State var name = ""
    @State var signature = SignatureInk()
    @State var registeredID: Int?
    @State var refusal: String?
    @State var estimator = StartEstimator()
    @State var summary: StartTradeSummary?
    @State var quote: RegistrationQuote?
    @State var query = ""
    @State var fitsCash = false
    @State var fastPayback = false
    @State var handsOffOnly = false
    @State var skillOnly = false
    @State var sector = "All"
    @State var showFilter = false
    @State var showCities = false
    @State private var pickedTown = false
    @State var showAllTrades = false
    @State var starts: [String]?
    @State var needs: [String: TradeSupply] = [:]
    @State var firstPick: String?

    private var key: String {
        "\(cityID)|\(Int(summary?.cash ?? 0))|\(estimator.shown)|\(starts?.joined(separator: ",") ?? "-")|\(CityTowns.shared.revision)|\(store.revision)"
    }

    private func firstTown(_ e: GameEngine) -> String {
        CityTownRow.rows(e.cityTownFacts(), reads: CityTowns.shared.reads).forFounding(home: e.state.homeCountryCode).landing(e.state.player.cityID)
    }

    var body: some View {
        VStack(spacing: MB.Space.m) {
            CoachDock()
            Group {
                switch step {
                case .trade: tradeStep
                case .name: nameStep
                case .sign: signStep
                case .registered: registeredStep
                }
            }
            .id(step)
            .transition(.opacity.combined(with: .offset(x: 12)))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .safeAreaInset(edge: .bottom, spacing: 0) { bottomBar }
        .mbScreen(title: pageTitle, subtitle: pageCount, showsBack: step != .registered) { headerCity }
        .mbBack(backMove == .leave ? nil : { back() })
        .swipeBackEnabled(canStep: { backMove != .leave }, step: { back() })
        .mbPageLook(MBAppLook.city)
        .environment(\.mbQuietHeader, true)
        .mbSheet(isPresented: $showCities, title: "Cities", detent: .page) { cityList }
        .mbSheet(isPresented: $showFilter, title: "Filter", detent: .page) { filterSheet }
        .task(id: showCities) {
            guard let home = store.engine?.state.homeCountryCode else { return }
            await CityTowns.shared.load([home])
        }
        .onChange(of: CityTowns.shared.revision) { _, _ in
            guard !pickedTown, step == .trade, !cityID.isEmpty, let e = store.engine else { return }
            cityID = firstTown(e)
        }
        .task(id: cityID) {
            guard let e = store.engine else { return }
            if cityID.isEmpty { cityID = firstTown(e); return }
            estimator.warm(e, cityID: cityID, chosen: tradeID)
        }
        .task(id: key) { await rebuild() }
        .task(id: cityID.isEmpty) { await chooseStarts() }
        .onChange(of: cityID, initial: true) { _, _ in openAskedTrade() }
        .onDisappear { estimator.cancelWarm() }
    }

    private func openAskedTrade() {
        guard !cityID.isEmpty, let asked = store.foundingTrade else { return }
        store.foundingTrade = nil
        showAllTrades = true
        choose(asked)
    }

    private func rebuild() async {
        guard let e = store.engine, !cityID.isEmpty, step != .registered else { return }
        let city: String = cityID
        let chosen: [String] = e.nextCompanyIsFirst ? (starts ?? []) : []
        let done: [String: StartEstimate] = estimator.done
        let reads: [String: CityCountryRead] = CityTowns.shared.reads
        let built = await Task.detached(priority: .userInitiated) { StartTradeSummary.make(e, cityID: city, starts: chosen, estimates: done, reads: reads) }.value
        if !Task.isCancelled, built != summary { summary = built }
    }

    private func chooseStarts() async {
        guard !cityID.isEmpty else { return }
        let chosen: [String] = await store.firstStartChoices()
        if let e = store.engine, !chosen.isEmpty {
            let supply: [TradeSupply] = e.tradeSupply(day: StartChoices.day(Date()), tradeIDs: chosen)
            needs = Dictionary(supply.map { (s: TradeSupply) -> (String, TradeSupply) in (s.tradeID, s) }, uniquingKeysWith: { (a: TradeSupply, _: TradeSupply) -> TradeSupply in a })
        }
        starts = chosen
    }

    var firstChoices: [TradeChoice] {
        guard let s = summary else { return [] }
        return (starts ?? []).compactMap { id in s.trades.first { $0.id == id } }
    }

    var choosingStarts: Bool { !showAllTrades && starts == nil && store.engine?.isFirstFounding == true }

    var onlyFour: Bool { !showAllTrades && !firstChoices.isEmpty }

    private var firstPage: Bool { step == .trade && (onlyFour || choosingStarts) }

    var cityName: String {
        summary?.cityName ?? store.engine.flatMap { (e: GameEngine) -> String? in e.homeCountry.cities.first { $0.id == cityID }?.name } ?? ""
    }

    var dayNumber: Int { store.engine.map { (e: GameEngine) -> Int in GameDay.number(week: e.state.week, day: e.state.day) } ?? 1 }

    var trade: Trade? { store.engine?.data.catalog[tradeID] }

    var noun: String { FirstTradeWords.thing(tradeID, noun: needs[tradeID]?.noun ?? trade?.name.lowercased() ?? "company") }

    private var pageTitle: String {
        switch step {
        case .trade: return firstPage ? "Your first company" : "Every trade"
        case .name: return trade?.name ?? "New company"
        case .sign: return "Your papers"
        case .registered: return "Registered"
        }
    }

    private var pageCount: String {
        switch step {
        case .trade: return firstPage ? (cityName.isEmpty ? "Day \(dayNumber)" : "\(cityName), day \(dayNumber)") : ""
        case .name: return "Step 1 of 2: name"
        case .sign: return "Step 2 of 2: sign"
        case .registered: return ""
        }
    }

    @ViewBuilder private var headerCity: some View {
        if step == .trade && !firstPage {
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

    func amount(_ v: Double) -> String { currency?.amount(v) ?? "" }

    private var backMove: FoundingBack {
        FoundingBack.from(step, seeingAll: showAllTrades, hasFirstChoices: !firstChoices.isEmpty)
    }

    private func back() {
        switch backMove {
        case .leave: break
        case .firstChoices: withAnimation(MBMotion.enter) { showAllTrades = false }
        case .step(let earlier): withAnimation(MBMotion.enter) { step = earlier }
        }
    }

    func go(_ next: Step) {
        MBHaptics.play(.pressMain)
        MBSound.play(.tapMain)
        withAnimation(MBMotion.enter) { step = next }
    }

    func select(_ t: TradeChoice) {
        guard t.choosable else {
            MBHaptics.play(.refuse)
            MBSound.play(.refuse)
            if let r = t.reason { store.tell("", r, tone: "warn") }
            return
        }
        MBSound.play(.select)
        choose(t.id)
    }

    func choose(_ id: String) {
        guard let e = store.engine, let made = e.registrationQuote(tradeID: id, cityID: cityID) else { return }
        if tradeID != id {
            tradeID = id
            name = e.suggestedCompanyNames(tradeID: id).first ?? ""
            signature = SignatureInk()
        }
        quote = made
        refusal = made.refusal
        store.tutorialSaw(.tradeList)
        go(.name)
    }

    func pickCity(_ id: String) {
        pickedTown = true
        cityID = id
        tradeID = ""
        showCities = false
    }

    private var cityList: some View {
        CitiesPage(chosen: cityID, founding: true, rents: summary?.cities ?? []) { (id: String) in pickCity(id) }
    }
}
