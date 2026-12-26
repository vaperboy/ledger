import SwiftUI
import GameCore
import Finance
import Countries
import Property
import Simulation

enum BuildStep: Int, CaseIterable {
    case what, size, pay

    var title: String {
        switch self {
        case .what: return "What will you build?"
        case .size: return "How big?"
        case .pay: return "How will you pay?"
        }
    }

    var tab: String {
        switch self {
        case .what: return "What"
        case .size: return "How big"
        case .pay: return "Pay"
        }
    }
}

enum BuildPayWay: Equatable {
    case daily, once, lend
}

enum BuildRunner: Equatable {
    case company, you
}

enum BuildGroup: String, CaseIterable, Identifiable {
    case homes, shops, work, cars, leisure, land

    var id: String { rawValue }

    var kinds: [BuildingKind] {
        switch self {
        case .homes: return [.house, .apartments, .mansion]
        case .shops: return [.shop, .restaurant]
        case .work: return [.office, .warehouse, .factory, .dataCentre]
        case .cars: return [.parking]
        case .leisure: return [.hotel, .casino]
        case .land: return [.farm]
        }
    }

    var title: String {
        switch self {
        case .homes: return "Homes"
        case .shops: return "Shops and food"
        case .work: return "Work and care"
        case .cars: return "Cars"
        case .leisure: return "Hotels and games"
        case .land: return "Farming"
        }
    }

    func detail(_ open: [BuildingKind]) -> String {
        let uses: [String] = kinds.filter { open.contains($0) }.map(BuildHereWords.uses)
        let text: String = uses.joined(separator: ", ")
        return text.prefix(1).uppercased() + text.dropFirst()
    }
}

enum BuildHereWords {
    static func name(_ kind: BuildingKind) -> String {
        switch kind {
        case .apartments: return "Flats"
        case .shop: return "Shop"
        case .parking: return "Parking house"
        default: return kind.title
        }
    }

    static func uses(_ kind: BuildingKind) -> String {
        switch kind {
        case .shop: return "small shops, supermarkets, gyms"
        case .restaurant: return "cafes and restaurants"
        case .office: return "offices, clinics, nurseries and care homes"
        case .warehouse: return "warehouses, craft workshops"
        case .parking: return "parking houses, filling stations"
        default: return name(kind).lowercased()
        }
    }

    static func headline(_ kind: BuildingKind, capacity: Int?, unit: String?, floors: Int) -> String {
        let storeys: String = BuildText.floors(floors)
        guard let capacity, unit == "homes" || unit == "rooms" else { return "\(name(kind)) on \(storeys)" }
        let thing: String = unit == "rooms" ? (capacity == 1 ? "room" : "rooms") : (capacity == 1 ? "home" : kind == .apartments ? "flats" : "homes")
        return "\(capacity) \(thing) on \(storeys)"
    }

    static func ready(days: Int) -> String { BuildText.monthsText(BuildText.months(days: days)) }
}

struct BuildCard: Equatable, Sendable, Identifiable {
    var kind: BuildingKind
    var floors: Int
    var price: Double?
    var earns: Double?
    var id: BuildingKind { kind }
}

struct BuildWhatSummary: ScreenSummary {
    var missing = false
    var cards: [BuildCard] = []
    var refused: [LandUseLine] = []
    var wanted: BuildingKind?

    var open: [BuildingKind] { cards.map(\.kind) }

    func card(_ kind: BuildingKind) -> BuildCard? { cards.first { $0.kind == kind } }

    static func make(_ e: GameEngine, plot: Int, placeID: String?) -> BuildWhatSummary {
        var s = BuildWhatSummary()
        let ref = AssetRef(kind: .plot, id: plot)
        guard e.buildPlot(plot) != nil else {
            s.missing = true
            return s
        }
        for read in e.buildKinds(forPlot: ref) {
            if !read.fitsPlot {
                s.refused.append(LandUseLine(title: BuildHereWords.name(read.kind), value: "Needs \(BuildText.size(read.plotSizeM2)) of land."))
            } else if let why = read.zoneRefusal {
                s.refused.append(LandUseLine(title: BuildHereWords.name(read.kind), value: why))
            } else if read.allowedOnPlot {
                var card = BuildCard(kind: read.kind, floors: read.floorsMin)
                if case .success(let quote) = e.quoteConstructionContract(plot: ref, kind: read.kind, floors: read.floorsMin) { card.price = quote.cashPrice }
                card.earns = e.buildWorth(plot: ref, kind: read.kind, floors: read.floorsMin)?.monthlyRent
                s.cards.append(card)
            } else {
                s.refused.append(LandUseLine(title: BuildHereWords.name(read.kind), value: "This land was bought for something cheaper."))
            }
        }
        if let placeID, !e.cityWantsHome(placeID: placeID).isEmpty, s.open.contains(.apartments) { s.wanted = .apartments }
        return s
    }
}

struct BuildPaySummary: ScreenSummary {
    var daily: ContractQuote?
    var once: ContractQuote?
    var why: String?
    var who = WhoBuildsSummary()
    var outlook: PayOutlook?
    var cash: Double = 0

    static func make(_ e: GameEngine, plot: Int, kind: BuildingKind, floors: Int, luxury: Int) -> BuildPaySummary {
        var s = BuildPaySummary()
        let ref = AssetRef(kind: .plot, id: plot)
        s.cash = Payments.liquid(e.state)
        switch e.quoteConstructionContract(plot: ref, kind: kind, floors: floors, luxury: luxury) {
        case .success(let q): s.daily = q
        case .failure(let why): s.why = why.message
        }
        if case .success(let q) = e.quoteConstructionContract(plot: ref, kind: kind, floors: floors, luxury: luxury, atOnce: true) { s.once = q }
        s.who = WhoBuildsSummary.make(e, purchase: .construction(plot: plot, kind: kind, floors: floors, luxury: luxury))
        if let q = s.daily {
            s.outlook = e.payOutlook(dueNow: q.dueAtSigning, newDaily: q.minimumDaily, newOwed: q.contractPrice - q.deposit, days: q.buildDays ?? 0)
        }
        return s
    }
}

struct BuildStepBar: View {
    var step: BuildStep

    var body: some View {
        HStack(spacing: MB.Space.m) {
            ForEach(BuildStep.allCases, id: \.self) { (each: BuildStep) in
                VStack(alignment: .leading, spacing: MB.Space.xs) {
                    Capsule().fill(each.rawValue <= step.rawValue ? MB.brass.opacity(each == step ? 1 : 0.45) : MB.hair).frame(height: 5)
                    Text(each.tab).mbFace(13, 700, each == step ? MB.ink : MB.inkSoft).lineLimit(1).minimumScaleFactor(0.7)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Step \(step.rawValue + 1) of \(BuildStep.allCases.count), \(step.tab)")
    }
}

struct BuildHereScreen: View {
    let plotID: Int
    @Environment(GameStore.self) private var store
    @State private var step: BuildStep = .what
    @State private var kind: BuildingKind?
    @State private var floors = 1
    @State private var luxury = 1
    @State private var pay: BuildPayWay = .daily
    @State private var runner: BuildRunner = .company
    @State private var starting = false
    @State private var opened: BuildGroup?
    @State private var whyShown = false
    @State private var styling = false

    private var ref: AssetRef { AssetRef(kind: .plot, id: plotID) }
    private var spot: (key: CityKey, placeID: String)? { store.cityKey(of: ref) }

    var body: some View {
        VStack(spacing: 0) {
            BuildHeader(title: step.title)
            BuildStepBar(step: step).padding(.horizontal, MB.Space.page).padding(.bottom, MB.Space.s)
            MBScroll {
                switch step {
                case .what: what
                case .size: size
                case .pay: paying
                }
            }
        }
        .buildPage()
        .mbBack(stepBack)
        .swipeBackEnabled(canStep: { step != .what }, step: { back() })
        .mbSheet(isPresented: $styling, title: "Style", detent: .page) {
            DesignStylePicker(plotID: plotID, chosen: look).environment(store)
        }
    }

    private var look: String { store.engine?.buildStyle(of: ref)?.style ?? "" }

    private var styleName: String {
        let choices = store.engine?.buildStyleChoices(plot: ref) ?? []
        return (choices.first { $0.id == look } ?? choices.first)?.name ?? ""
    }

    private var stepBack: (() -> Void)? {
        guard step != .what else { return nil }
        return { back() }
    }

    private func back() {
        step = BuildStep(rawValue: step.rawValue - 1) ?? .what
    }

    private func go(_ next: BuildStep) {
        MBHaptics.play(.tick)
        step = next
    }

    private var whatSummary: BuildWhatSummary {
        let plot: Int = plotID
        let place: String? = spot?.placeID
        return store.summary("build.what.\(plot)") { (e: GameEngine) -> BuildWhatSummary in BuildWhatSummary.make(e, plot: plot, placeID: place) } ?? BuildWhatSummary()
    }

    private var figures: DesignFigures {
        let plot: Int = plotID
        let chosen: BuildingKind? = kind
        let count: Int = floors
        let finish: Int = luxury
        let style: String = look
        return store.summary("build.design.\(plot).\(chosen?.rawValue ?? "").\(count).\(finish).\(style)") { (e: GameEngine) -> DesignFigures in
            DesignFigures.make(e, plot: plot, kind: chosen, floors: count, luxury: finish)
        } ?? DesignFigures()
    }

    @ViewBuilder private var what: some View {
        let s: BuildWhatSummary = whatSummary
        if s.missing {
            MBEmptyState.nothingYet(title: "This plot is no longer in your list.")
        } else {
            if let home = store.engine?.wantedHomeDesign(plotID: plotID) { HomeDesignBuild(plotID: plotID, design: home) }
            let homes: [BuildCard] = BuildGroup.homes.kinds.compactMap { s.card($0) }
            if !homes.isEmpty {
                Text(BuildGroup.homes.title).mbFace(15, 800, MB.brass).accessibilityAddTraits(.isHeader)
                cards(homes, s)
            }
            ForEach(BuildGroup.allCases.filter { $0 != .homes }) { (group: BuildGroup) in
                groupRow(group, s)
            }
            refusedRow(s)
            Button("Next: how big") { go(.size) }
                .buttonStyle(BuildButtonStyle())
                .disabled(kind.map { !s.open.contains($0) } ?? true)
                .accessibilityIdentifier("build-next")
        }
    }

    private func cards(_ list: [BuildCard], _ s: BuildWhatSummary) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: MB.Space.m, alignment: .top)], alignment: .leading, spacing: MB.Space.m) {
            ForEach(list) { (card: BuildCard) in kindCard(card, wanted: s.wanted == card.kind) }
        }
    }

    private func kindCard(_ card: BuildCard, wanted: Bool) -> some View {
        let chosen: Bool = kind == card.kind
        let shape = RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous)
        return Button {
            MBHaptics.play(.select)
            kind = card.kind
            floors = card.floors
        } label: {
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                HStack {
                    if wanted {
                        Text("Most wanted").mbFace(11, 800, MB.ink).padding(.horizontal, MB.Space.s).padding(.vertical, MB.Space.xxs).background(Capsule().fill(MB.brass.opacity(0.25)))
                    }
                    Spacer(minLength: 0)
                    if chosen { MBIconView(.check, size: MB.Icon.m, color: MB.brass) }
                }
                .frame(minHeight: MB.Icon.m)
                if let art = store.buildingPicture(ref, kind: card.kind, floors: card.floors) {
                    BuildingPicture(art: art, height: 92)
                }
                Text(BuildHereWords.name(card.kind)).mbFace(16, 800, MB.ink)
                if let price = card.price { Text(store.buildMoney(price)).mbFace(13, 500, MB.inkSoft).lineLimit(1).minimumScaleFactor(0.7) }
                if let earns = card.earns { Text("earns \(store.buildMoney(earns)) a month").mbFace(13, 700, MB.gain).fixedSize(horizontal: false, vertical: true) }
            }
            .padding(MB.Space.m)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(shape.fill(chosen ? MB.brass.opacity(0.12) : MB.well))
            .overlay(shape.strokeBorder(chosen ? MB.brass : Color.clear, lineWidth: 2))
            .contentShape(shape)
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(chosen ? .isSelected : [])
        .accessibilityIdentifier("build-kind-\(card.kind.rawValue)")
    }

    @ViewBuilder private func groupRow(_ group: BuildGroup, _ s: BuildWhatSummary) -> some View {
        let list: [BuildCard] = group.kinds.compactMap { s.card($0) }
        if !list.isEmpty {
            let shown: Bool = opened == group || list.contains { $0.kind == kind }
            row(title: group.title, detail: group.detail(s.open), identifier: "build-group-\(group.rawValue)") {
                opened = opened == group ? nil : group
            }
            if shown { cards(list, s) }
        }
    }

    @ViewBuilder private func refusedRow(_ s: BuildWhatSummary) -> some View {
        if !s.refused.isEmpty {
            row(title: "Not on this plot", detail: s.refused.map(\.title).joined(separator: ", "), identifier: "build-refused") { whyShown.toggle() }
            if whyShown {
                ForEach(s.refused) { (line: LandUseLine) in
                    VStack(alignment: .leading, spacing: 0) {
                        Text(line.title).mbFace(13, 700, MB.ink)
                        BuildNote(text: line.value)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    private func row(title: String, detail: String, identifier: String, action: @escaping () -> Void) -> some View {
        VStack(spacing: 0) {
            Rectangle().fill(MB.hair).frame(height: MB.Stroke.hair)
            Button {
                MBHaptics.play(.tick)
                action()
            } label: {
                HStack(spacing: MB.Space.m) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(title).mbFace(16, 800, MB.ink)
                        Text(detail).mbFace(13, 500, MB.inkSoft).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: MB.Space.s)
                    MBIconView(.chevron, size: MB.Icon.s, color: MB.inkSoft)
                }
                .padding(.vertical, MB.Space.s)
                .frame(minHeight: MB.Space.touch)
                .contentShape(Rectangle())
            }
            .buttonStyle(MBPressStyle())
            .accessibilityIdentifier(identifier)
        }
    }

    @ViewBuilder private var size: some View {
        let s: DesignFigures = figures
        if let art = store.buildingPicture(ref, kind: s.kind, floors: s.floors) {
            BuildingPicture(art: art, height: 210)
        } else {
            TowerDrawing(floors: s.floors, look: .design(finish: luxury))
        }
        Text(BuildHereWords.headline(s.kind, capacity: s.capacity, unit: s.unit, floors: s.floors))
            .mbFace(24, 800, MB.ink, .title)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
        if let size = s.size { BuildNote(text: "\(size.footprintText), \(size.heightText). \(size.areaText)") }
        if s.floorsHigh > s.floorsLow {
            DesignCountRow(title: "Floors",
                           value: Binding(get: { Double(s.floors) }, set: { (v: Double) in floors = Int(v.rounded()) }),
                           range: Double(s.floorsLow)...Double(s.floorsHigh))
        }
        DesignFinishPicker(luxury: $luxury)
        let looks: [HouseLook] = store.houseLooks(ref, kind: s.kind, floors: s.floors)
        if !LaterFeatures.offers(.buildingCustomising) {
            EmptyView()
        } else if looks.count > 1 {
            HouseLookPicker(plotID: plotID, looks: looks, shown: store.buildingPicture(ref, kind: s.kind, floors: s.floors)?.name ?? "")
        } else if s.kind != .house && s.kind != .mansion && !styleName.isEmpty {
            row(title: "Style", detail: styleName, identifier: "build-style") { styling = true }
        }
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: MB.Space.m) { sizeFigures(s) }
            VStack(alignment: .leading, spacing: MB.Space.s) { sizeFigures(s) }
        }
        if let why = s.refusal { BuildNote(text: why, color: MB.caution) }
        Button("Next: how to pay") { go(.pay) }
            .buttonStyle(BuildButtonStyle())
            .disabled(s.price == nil)
            .accessibilityIdentifier("build-next")
    }

    @ViewBuilder private func sizeFigures(_ s: DesignFigures) -> some View {
        figure(s.price.map { store.buildMoney($0) } ?? "No price", "to build", "design-price")
        if let worth = s.worth {
            figure(store.buildMoney(worth.monthlyRent), worth.income == .townTenants ? "earned a month" : "a month if let whole", "design-worth")
        }
        figure(BuildHereWords.ready(days: s.days), "until it is ready", "design-months")
    }

    private func figure(_ value: String, _ label: String, _ identifier: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(value).mbFace(19, 800, MB.ink, .figure).lineLimit(1).minimumScaleFactor(0.6)
            Text(label).mbFace(12, 500, MB.inkSoft).lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(identifier)
    }

    @ViewBuilder private var paying: some View {
        let s: DesignFigures = figures
        let plot: Int = plotID
        let chosen: BuildingKind = s.kind
        let count: Int = s.floors
        let finish: Int = luxury
        let money: BuildPaySummary = store.summary("build.pay.\(plot).\(chosen.rawValue).\(count).\(finish)") { (e: GameEngine) -> BuildPaySummary in
            BuildPaySummary.make(e, plot: plot, kind: chosen, floors: count, luxury: finish)
        } ?? BuildPaySummary()
        let lend: Bool = spot != nil && (money.once?.cashPrice ?? 0) >= FundingPlan.smallestLoanBuild
        let way: BuildPayWay = pay == .lend && !lend ? .daily : pay
        HStack(spacing: MB.Space.m) {
            if let art = store.buildingPicture(ref, kind: chosen, floors: count) {
                BuildingPicture(art: art, height: 76).frame(width: 90)
            }
            VStack(alignment: .leading, spacing: 0) {
                Text("\(BuildHereWords.name(chosen)), \(BuildText.floors(count))").mbFace(17, 800, MB.ink)
                if let price = money.once?.cashPrice { Text(store.buildMoney(price)).mbFace(13, 500, MB.inkSoft) }
                Text("Ready in \(BuildHereWords.ready(days: s.days))").mbFace(13, 500, MB.inkSoft)
            }
            Spacer(minLength: MB.Space.s)
            Button("Change") { go(.size) }
                .mbFace(14, 700, MB.brass)
                .frame(minHeight: MB.Space.touch)
                .accessibilityIdentifier("build-change")
        }
        runners
        if runner == .you {
            ownSite(money.who, days: s.days, target: .construction(plot: plot, kind: chosen, floors: count, luxury: finish))
        } else {
            companyPays(money, way: way, lend: lend, days: s.days, chosen: chosen, count: count, finish: finish)
        }
        if let spot {
            row(title: "Build with two friends", detail: "You give the land, a friend builds and a friend lends", identifier: "build-friends") {
                store.push(.sharedBuild(.ventureStart(countryCode: spot.key.countryCode, cityID: spot.key.cityID, placeID: spot.placeID)))
            }
        }
    }

    private var runners: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text("Who builds it?").mbFace(15, 800, MB.brass).accessibilityAddTraits(.isHeader)
            HStack(spacing: MB.Space.s) {
                BuildChip(title: "A building company", selected: runner == .company, identifier: "build-runner-company") { runner = .company }
                BuildChip(title: "You", selected: runner == .you, identifier: "build-runner-you") { runner = .you }
            }
        }
    }

    @ViewBuilder private func ownSite(_ who: WhoBuildsSummary, days: Int, target: ContractPurchase) -> some View {
        if who.ownTotal != nil {
            VStack(spacing: 0) {
                BuildLine(label: "Due today", value: store.buildMoney(who.ownUpfront))
                BuildLine(label: "Materials you buy", value: store.buildMoney(who.ownMaterials))
                BuildLine(label: "Your own builders, \(who.ownCrew)", value: store.buildMoney(who.ownCrewCost))
                BuildLine(label: "Ready in", value: BuildHereWords.ready(days: who.ownDays), ruled: false)
            }
            if who.saving > 0 { BuildNote(text: "Saves \(store.buildMoney(who.saving)) on a building company. Work stops when something is missing.") }
        }
        if let why = who.ownWhy { BuildNote(text: why, color: MB.caution) }
        Button("Start building") {
            guard !starting else { return }
            starting = true
            Task { @MainActor in
                defer { starting = false }
                await store.startOwnSite(target)
            }
        }
        .buttonStyle(BuildButtonStyle())
        .disabled(starting || who.ownWhy != nil || who.ownTotal == nil)
        .accessibilityIdentifier("build-continue")
    }

    @ViewBuilder private func companyPays(_ money: BuildPaySummary, way: BuildPayWay, lend: Bool, days: Int, chosen: BuildingKind, count: Int, finish: Int) -> some View {
        let plot: Int = plotID
        if let q = money.daily {
            option(.daily, chosen: way, title: "Pay a bit each day",
                   lines: ["\(store.buildMoney(q.dueAtSigning)) today", "then \(store.buildMoney(q.minimumDaily)) a day for \(ContractWords.term(days: q.termDays))"],
                   warning: q.signBlock?.message)
        }
        if way == .daily, let outlook = money.outlook {
            if let lasting = outlook.daysLasting {
                BuildNote(text: "\(store.buildMoney(outlook.daily)) a day in all. If nothing else comes in, your money lasts \(ContractWords.term(days: lasting)). The building is ready in \(BuildHereWords.ready(days: days)).", color: MB.caution)
            } else {
                BuildNote(text: "\(store.buildMoney(outlook.daily)) a day in all your payments.")
            }
        }
        if let q = money.once {
            option(.once, chosen: way, title: "Pay it all now",
                   lines: ["\(store.buildMoney(q.cashPrice)), a little cheaper"],
                   warning: q.signBlock == .notEnoughCash ? "You do not have enough yet" : q.signBlock?.message)
        }
        if lend {
            option(.lend, chosen: way, title: "Ask others to lend",
                   lines: ["Friends or anyone in the city", "up to \(RealTimeWords.days(FundingPlan.collectDays)), from \(store.amount(FundingPlan.smallestLoanBuild))"], warning: nil)
        }
        if let why = money.why { BuildNote(text: why, color: MB.caution) }
        let quote: ContractQuote? = way == .once ? money.once : money.daily
        if way == .lend, let spot {
            NavigationLink {
                FundingStartScreen(countryCode: spot.key.countryCode, cityID: spot.key.cityID, placeID: spot.placeID, wantedKind: chosen, wantedFloors: count)
            } label: {
                Text("Collect money")
            }
            .buttonStyle(BuildButtonStyle())
            .accessibilityIdentifier("build-continue")
        } else {
            Button("Go to signing") {
                MBHaptics.play(.pressMain)
                store.push(.contractDeal(.construction(plot: plot, kind: chosen, floors: count, luxury: finish, atOnce: way == .once)))
            }
            .buttonStyle(BuildButtonStyle())
            .disabled(quote == nil || quote?.signBlock != nil)
            .accessibilityIdentifier("build-continue")
            if let quote, quote.signBlock == nil {
                BuildNote(text: "You have \(store.buildMoney(money.cash)). \(store.buildMoney(money.cash - quote.dueAtSigning)) will be left.")
            }
        }
    }

    private func option(_ way: BuildPayWay, chosen: BuildPayWay, title: String, lines: [String], warning: String?) -> some View {
        let selected: Bool = way == chosen
        let shape = RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous)
        return Button {
            MBHaptics.play(.select)
            pay = way
        } label: {
            HStack(alignment: .top, spacing: MB.Space.m) {
                Circle()
                    .strokeBorder(selected ? MB.brass : MB.inkSoft, lineWidth: selected ? 7 : 2)
                    .frame(width: 22, height: 22)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(title).mbFace(16, 800, MB.ink)
                    ForEach(lines, id: \.self) { (line: String) in
                        Text(line).mbFace(13, 500, MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                    }
                    if let warning { Text(warning).mbFace(13, 700, MB.loss).fixedSize(horizontal: false, vertical: true) }
                }
                Spacer(minLength: 0)
            }
            .multilineTextAlignment(.leading)
            .padding(MB.Space.l)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(shape.fill(selected ? MB.brass.opacity(0.12) : Color.clear))
            .overlay(shape.strokeBorder(selected ? MB.brass : MB.hair, lineWidth: selected ? 2 : MB.Stroke.hair))
            .contentShape(shape)
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("build-pay-\(way)")
    }
}
