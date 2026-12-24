import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

struct FlatRow: View {
    var label: String
    var value: String
    var sub: String = ""
    var tint: Color? = nil
    var rule = true
    var body: some View {
        VStack(spacing: 0) {
            if rule { MBHairline() }
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(label).mbText(.body, color: MB.ink)
                    if !sub.isEmpty { Text(sub).mbText(.caption, color: MB.inkFaint).fixedSize(horizontal: false, vertical: true) }
                }
                Spacer(minLength: MB.Space.s)
                Text(value).mbText(.rowFigure, color: tint ?? MB.ink).multilineTextAlignment(.trailing)
            }
            .padding(.vertical, MB.Space.s)
        }
    }
}

private struct FreshFieldFlash: ViewModifier {
    let isNew: Bool
    @State private var lit = false

    func body(content: Content) -> some View {
        content
            .overlay {
                RoundedRectangle(cornerRadius: MB.Radius.card)
                    .strokeBorder(MB.brassHi, lineWidth: 1.5)
                    .opacity(lit ? 1 : 0)
                    .allowsHitTesting(false)
            }
            .task(id: isNew) {
                guard isNew else { return }
                withAnimation(MBMotion.flashIn) { lit = true }
                try? await Task.sleep(for: .milliseconds(1500))
                withAnimation(MBMotion.flashOut) { lit = false }
            }
    }
}

struct PlantPageSummary: ScreenSummary {
    var plant: EnergyModel.PlantSummary
    var outputShare: Double
    var weekProfit: Double?
    var priceHistory: [Double]
    var priceWeekChange: Double
    var marketIndex: Double
    var hedge: Int
    var turbinePrice: Double
    var buildWeeks: Int
    var spotPrice: Double
    var fixedPrice: Double
    var fixedWeeksLeft: Int?
    var priceNow: Double

    static func make(_ e: GameEngine, companyID: Int) -> PlantPageSummary? {
        guard let co = e.state.company(companyID), let plant = e.powerPlant(companyID: companyID) else { return nil }
        let last = co.value("lastW")
        let capacity: Double = last["cap"].double
        let days: [Double] = Array(e.companyDayProfits(companyID: companyID).suffix(7))
        return PlantPageSummary(
            plant: plant,
            outputShare: capacity > 0 ? min(1, last["units"].double / capacity) : 0,
            weekProfit: days.isEmpty ? nil : days.reduce(0, +),
            priceHistory: e.energyPriceHistory("power"),
            priceWeekChange: EnergyMarket.snapshot(e.state).weekChange,
            marketIndex: e.state.economy.power,
            hedge: co.value("knob")["hedge"].int,
            turbinePrice: e.turbinePrice(companyID: companyID),
            buildWeeks: EnergyModel.source(of: co).buildWeeks,
            spotPrice: e.powerPrice(hedge: 0),
            fixedPrice: e.powerPrice(hedge: 2),
            fixedWeeksLeft: e.powerFixedWeeksLeft(companyID: companyID),
            priceNow: e.powerPriceNow(companyID: companyID))
    }

    var isEmpty: Bool { plant.megawatts <= 0 && plant.building <= 0 }

    var headline: String {
        let running: Int = Int(saturating: plant.megawatts.rounded())
        let building: Int = Int(saturating: plant.building.rounded())
        if isEmpty { return "No generation yet" }
        if running <= 0 { return "\(building) MW being built" }
        if building > 0 { return "\(running) MW, \(building) MW on the way" }
        return "\(running) MW running"
    }

    var story: String {
        var out: [String] = []
        if let weeks = plant.weeksToReady, plant.building > 0 { out.append("New capacity in \(Figures.counted(weeks, "week", "weeks")).") }
        if plant.megawatts > 0 {
            if plant.season >= 1.15 { out.append("A strong season for \(plant.source.lowercased()).") }
            if plant.season <= 0.85 { out.append("A weak season for \(plant.source.lowercased()).") }
            out.append("Output was \(Figures.percent(outputShare, decimals: 0)) of full.")
        }
        let move: Double = abs(priceWeekChange)
        if move < 0.005 {
            out.append("The power price is steady at \(Figures.percent(marketIndex, decimals: 0)) of normal.")
        } else {
            out.append("The power price is \(priceWeekChange > 0 ? "up" : "down") \(Figures.percent(move, decimals: 0)), at \(Figures.percent(marketIndex, decimals: 0)) of normal.")
        }
        return out.joined(separator: " ")
    }
}

struct FieldsPageSummary: ScreenSummary {
    var fields: [EnergyModel.FieldInfo]
    var money: [Int: Double]
    var barrelPrice: Double
    var barrelsLastWeek: Double
    var profitTax: Double
    var priceHistory: [Double]
    var marketIndex: Double
    var onContract: Bool
    var marketPrice: Double
    var contractPrice: Double
    var drillCost: Double
    var odds: Double

    static func make(_ e: GameEngine, companyID: Int) -> FieldsPageSummary? {
        guard let co = e.state.company(companyID) else { return nil }
        let fields: [EnergyModel.FieldInfo] = e.oilFields(companyID: companyID)
        var money: [Int: Double] = [:]
        for f in fields where f.state == "prod" { money[f.id] = e.oilFieldMoneyNextYear(companyID: companyID, barrels: f.barrelsNextYear) }
        return FieldsPageSummary(
            fields: fields,
            money: money,
            barrelPrice: e.oilPricePerBarrel(companyID: companyID),
            barrelsLastWeek: co.lastWeekUnits * 1000,
            profitTax: e.oilTaxRate(companyID: companyID),
            priceHistory: e.energyPriceHistory("oil"),
            marketIndex: e.state.economy.oil,
            onContract: co.value("knob")["sell"].int == 1,
            marketPrice: e.oilPricePerBarrel(contracts: false),
            contractPrice: e.oilPricePerBarrel(contracts: true),
            drillCost: e.explorationCost(),
            odds: e.explorationOdds(companyID: companyID))
    }

    var headline: String {
        let producing: [EnergyModel.FieldInfo] = fields.filter { $0.state == "prod" }
        if let best = producing.max(by: { $0.weeklyBarrels < $1.weeklyBarrels }) {
            return producing.count > 1 ? "\(best.name) pays the bills" : "\(best.name) is producing"
        }
        if let next = fields.filter({ $0.state == "dev" }).min(by: { $0.weeksToProduction < $1.weeksToProduction }) {
            return "\(next.name) starts in \(Figures.counted(next.weeksToProduction, "week", "weeks"))"
        }
        return fields.isEmpty ? "No fields yet" : "Every field is used up"
    }

    var oddsText: String { odds > 0 ? "1 in \(Int(saturating: (1 / odds).rounded())) finds oil, then about 3 years" : "Takes about 3 years to produce" }
}

struct PensPageSummary: ScreenSummary {
    var pens: [SalmonModel.FishCohort]
    var weeksToRipe: [Int?]
    var biomass: Double
    var kiloPrice: Double
    var stockingCost: Double
    var stocking: Bool
    var harvesting: Bool
    var lice: SpecialRules.Lice = SpecialRules.values.lice

    static func make(_ e: GameEngine, companyID: Int) -> PensPageSummary? {
        guard let co = e.state.company(companyID) else { return nil }
        let flags = co.value("flags")
        return PensPageSummary(
            pens: e.salmonCohorts(companyID: companyID),
            weeksToRipe: e.salmonWeeksToRipe(companyID: companyID),
            biomass: co.value("fm")["bio"].double,
            kiloPrice: e.salmonPricePerKilo(),
            stockingCost: e.salmonStockingCost(companyID: companyID),
            stocking: flags["autoStock"].isNull || flags["autoStock"].double != 0,
            harvesting: flags["harvest"].isNull || flags["harvest"].double != 0)
    }

    var ripe: [SalmonModel.FishCohort] { pens.filter { $0.isRipe } }
    var readyTonnes: Double { ripe.reduce(0) { $0 + $1.harvestTonnes } }
    var readyValue: Double { readyTonnes * 1000 * kiloPrice }
    var lousiest: SalmonModel.FishCohort? { pens.filter { $0.illness >= lice.harmless && $0.weeksOut == 0 }.max { $0.illness < $1.illness } }
    var sellable: SalmonModel.FishCohort? { ripe.filter { $0.weeksOut == 0 }.max { $0.harvestTonnes < $1.harvestTonnes } }

    func weeks(_ pen: SalmonModel.FishCohort) -> Int? { weeksToRipe.indices.contains(pen.id) ? weeksToRipe[pen.id] : nil }

    static func time(_ weeks: Int) -> String {
        if weeks >= 104 { return "\(weeks / 52) years" }
        if weeks >= 9 { return "\(Int((Double(weeks) / 4.35).rounded())) months" }
        return Figures.counted(weeks, "week", "weeks")
    }

    var headline: String {
        if ripe.count > 1 { return "\(ripe.count) pens are ready" }
        if let pen = ripe.first { return "Pen \(pen.id + 1) is ready" }
        let waiting: [(pen: Int, weeks: Int)] = pens.compactMap { (p: SalmonModel.FishCohort) -> (pen: Int, weeks: Int)? in weeks(p).map { (pen: p.id + 1, weeks: $0) } }
        if let next = waiting.min(by: { $0.weeks < $1.weeks }) { return "Pen \(next.pen) is ready in \(Self.time(next.weeks))" }
        return pens.isEmpty ? "No fish in the pens" : "The fish are growing"
    }

    var story: String {
        if pens.isEmpty { return "Stock a pen and the fish grow week by week." }
        let fish: Int = Int(saturating: pens.reduce(0) { $0 + $1.fish }.rounded())
        var out: [String] = ["\(fish.formatted()) fish, \(Int(saturating: biomass.rounded()).formatted()) t in the sea."]
        if !ripe.isEmpty { out.append(harvesting ? "Sold at the end of the week." : "Turn on harvesting to sell.") }
        return out.joined(separator: " ")
    }

    func penText(_ pen: SalmonModel.FishCohort) -> String {
        let kilos: String = String(format: "%.1f kg", pen.kilosEach)
        if pen.weeksOut > 0 { return kilos + ", treated, " + Self.time(pen.weeksOut) + " out" }
        if pen.isRipe { return kilos + ", ready" }
        guard let left = weeks(pen) else { return kilos }
        return kilos + ", " + Self.time(left) + " left"
    }
}

private struct PlantPicture: View {
    let tradeID: String

    var body: some View {
        MBArt(.file("trade." + tradeID), contentMode: .fit)
            .frame(maxWidth: .infinity)
            .frame(height: 210)
            .accessibilityHidden(true)
    }
}

private struct PlantHeadline: View {
    let title: String
    var story: String = ""

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text(title).mbText(.pageTitle).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            if !story.isEmpty { Text(story).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct PlantFact: Identifiable {
    var value: String
    var label: String
    var id: String { label }
}

private struct PlantFacts: View {
    let facts: [PlantFact]
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let layout: AnyLayout = type.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: MB.Space.s))
            : AnyLayout(HStackLayout(alignment: .top, spacing: MB.Space.m))
        layout {
            ForEach(facts) { (f: PlantFact) in
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(f.value).mbText(.cardFigure, color: MB.inkBright).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
                    Text(f.label).mbText(.caption, color: MB.inkSoft).lineLimit(2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
            }
        }
    }
}

private struct PlantRow<Trailing: View>: View {
    let icon: MBIcon
    let title: String
    let subtitle: String
    @ViewBuilder var trailing: Trailing
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        VStack(spacing: 0) {
            MBHairline()
            let layout: AnyLayout = type.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: MB.Space.s))
                : AnyLayout(HStackLayout(spacing: MB.Space.m))
            layout {
                HStack(spacing: MB.Space.m) {
                    MBIconView(icon, size: MB.Icon.m, color: MB.brass).frame(width: MBRowMetrics.slot)
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text(title).mbText(.name, color: MB.ink)
                        Text(subtitle).mbText(.caption, color: MB.inkSoft)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: MB.Space.s)
                }
                .accessibilityElement(children: .combine)
                trailing
            }
            .padding(.vertical, MB.Space.m)
            .frame(minHeight: MB.Space.touch)
        }
    }
}

private struct PlantButton: View {
    let title: String
    let spoken: String
    let action: () -> Void

    var body: some View {
        Button(title, action: action)
            .buttonStyle(MBPrimaryButtonStyle(size: .compact))
            .frame(minHeight: MB.Space.touch)
            .accessibilityLabel(spoken)
            .accessibilityIdentifier("confirm-open")
    }
}

@MainActor private func switchStrategy(_ store: GameStore, companyID: Int, knob: String, option: Int, title: String, currency: Currency) -> PendingAction? {
    guard let quote = store.engine?.knobChangeQuote(companyID: companyID, knob: knob, option: option) else { return nil }
    if let why = quote.blocked {
        MBHaptics.play(.refuse)
        store.show(why, tone: "warn")
        return nil
    }
    let message: String = quote.transitionWeeks > 0 ? "\(Figures.counted(quote.transitionWeeks, "week", "weeks")) at lower capacity while it changes over." : ""
    return PendingAction(title: title, message: message, button: title, alwaysAsk: true,
                         amount: quote.totalCost > 0 ? quote.totalCost : nil, currency: quote.totalCost > 0 ? currency : nil, run: {
        switch store.act({ $0.changeKnob(companyID: companyID, knob: knob, option: option) }) {
        case .done?:
            MBHaptics.play(.sealThud)
            MBSound.play(.stamp)
        case .refused(let why)?:
            MBHaptics.play(.refuse)
            store.show(why, tone: "warn")
        case nil:
            break
        }
    })
}

struct CompanyEnergy: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var company: Company
    @State private var blocks = 2.0
    @State private var stakeKbbl = 2000.0
    @State private var knownFields: Set<Int>?
    @State private var pending: PendingAction?

    var body: some View {
        ScrollViewReader { proxy in
            VStack(alignment: .leading, spacing: MB.Space.l) {
                if company.type == "power" {
                    plant(proxy)
                } else {
                    oil
                }
            }
        }
        .mbConfirm($pending)
    }

    private func order(_ mw: Double, cost: Double, _ cur: Currency) {
        if store.act({ $0.orderTurbines(companyID: company.id, megawatts: mw) }) == true {
            MBHaptics.play(.sealThud)
            MBSound.play(.stamp)
            store.show("Ordered \(Int(mw)) MW. Construction has started.", tone: "good")
        } else {
            MBHaptics.play(.refuse)
            store.show("You do not have \(cur.compact(cost)) in cash.", tone: "warn")
        }
    }

    @ViewBuilder private func plant(_ proxy: ScrollViewProxy) -> some View {
        let id: Int = company.id
        if let s: PlantPageSummary = store.summary("plant.\(id)", { PlantPageSummary.make($0, companyID: id) }) ?? nil {
            let cur = engine.currency(for: company)
            let mw: Double = blocks * 5
            let cost: Double = s.turbinePrice * mw
            PlantPicture(tradeID: company.type)
            PlantHeadline(title: s.headline, story: s.story)
            if s.isEmpty {
                MBEmptyState.nothingYet(title: "No generation yet", actionTitle: "Order capacity") {
                    withAnimation(MBMotion.enter) { proxy.scrollTo("buildMore", anchor: .top) }
                }
            } else {
                if s.priceHistory.count >= 2 {
                    MBGlowChart(points: s.priceHistory, range: .month, labels: [], valueLabels: [],
                                accessibilityValue: "\(Figures.percent(s.marketIndex, decimals: 0)) of normal", title: "Power price")
                }
                PlantFacts(facts: plantFacts(s, cur))
            }
            VStack(spacing: 0) {
                PlantRow(icon: .chartUp, title: "Build more", subtitle: "\(Int(mw)) MW, ready in \(Figures.counted(s.buildWeeks, "week", "weeks"))") {
                    PlantButton(title: cur.compact(cost), spoken: "Order \(Int(mw)) MW for \(cur.compact(cost))") {
                        pending = PendingAction(title: "Order \(Int(mw)) MW", message: "Ready in \(Figures.counted(s.buildWeeks, "week", "weeks")).",
                                                button: "Order \(Int(mw)) MW", alwaysAsk: true, amount: cost, currency: cur, run: { order(mw, cost: cost, cur) })
                    }
                }
                HStack {
                    Text("\(cur.compact(s.turbinePrice)) per MW").mbText(.caption, color: MB.inkSoft)
                    Spacer(minLength: MB.Space.s)
                    MBStepper(value: $blocks, range: 1...20, label: "Megawatts to order, in blocks of 5")
                }
                .padding(.bottom, MB.Space.m)
                if let left = s.fixedWeeksLeft {
                    PlantRow(icon: .lock, title: s.hedge == 1 ? "Half the price is fixed" : "The price is fixed", subtitle: "\(Figures.counted(left, "week", "weeks")) left") {
                        Text(cur.amount(s.priceNow)).mbText(.rowFigure, color: MB.inkBright).monospacedDigit()
                    }
                } else {
                    let price: String = cur.amount(s.fixedPrice)
                    PlantRow(icon: .lock, title: "Fix the price for a year", subtitle: "Safe, but no upside") {
                        PlantButton(title: price, spoken: "Fix the price for a year, \(price) per MWh") {
                            pending = switchStrategy(store, companyID: id, knob: "hedge", option: 2, title: "Fix the price", currency: cur)
                        }
                    }
                }
            }
            .id("buildMore")
        }
    }

    private func plantFacts(_ s: PlantPageSummary, _ cur: Currency) -> [PlantFact] {
        var out: [PlantFact] = [
            PlantFact(value: "\(Int(saturating: s.plant.outputMWh.rounded()).formatted()) MWh", label: "made last week"),
            PlantFact(value: cur.amount(s.plant.averagePrice), label: "per MWh"),
        ]
        if let profit = s.weekProfit { out.append(PlantFact(value: cur.change(profit, compact: true), label: "last week")) }
        return out
    }

    private func fieldRow(_ f: EnergyModel.FieldInfo, money: Double?, _ cur: Currency) -> some View {
        let left: String = String(format: "%.1f M bbl left", f.millionBarrelsLeft)
        let time: String = f.weeksLeft.map { PensPageSummary.time($0) + " left" } ?? ""
        let note: String = f.state == "dev" ? "Developing, \(Figures.counted(f.weeksToProduction, "week", "weeks")) to go" : f.state == "prod" ? time : "Used up"
        let title: String = f.share.map { "\(f.name), your part \(Figures.percent($0, decimals: 0))" } ?? f.name
        let isNew = knownFields.map { !$0.contains(f.id) } ?? false
        return PlantRow(icon: .factory, title: title, subtitle: [left, note].filter { !$0.isEmpty }.joined(separator: " \u{00B7} ")) {
            if let money {
                VStack(alignment: .trailing, spacing: MB.Space.xxs) {
                    Text(cur.change(money, compact: true)).mbText(.rowFigure, color: money < 0 ? MB.loss : MB.inkBright).monospacedDigit()
                    Text("a year").mbText(.caption, color: MB.inkSoft)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .modifier(FreshFieldFlash(isNew: isNew))
        .transition(.mbCard)
    }

    private func buyStake(_ k: Double, cost: Double, _ cur: Currency) {
        switch store.act({ $0.buyOilStake(companyID: company.id, thousandBarrels: k) }) {
        case .ok?:
            MBHaptics.play(.sealThud)
            MBSound.play(.stamp)
            store.show("Stake acquired.", tone: "good")
        default:
            MBHaptics.play(.refuse)
            store.show("You need \(cur.compact(cost)) in cash.", tone: "warn")
        }
    }

    private func drill() {
        switch store.act({ $0.exploreForOil(companyID: company.id) }) {
        case .hit?:
            MBHaptics.play(.rewardRise)
            MBSound.play(.reward)
            store.show("Oil found. The field is in your list.", tone: "good")
        case .dry?:
            MBHaptics.play(.outcomeBad)
            MBSound.play(.outcomeBad)
            store.show("A dry well.", tone: "n")
        default:
            MBHaptics.play(.refuse)
            store.show("Not enough cash.", tone: "warn")
        }
    }

    @ViewBuilder private var oil: some View {
        let id: Int = company.id
        if let s: FieldsPageSummary = store.summary("fields.\(id)", { FieldsPageSummary.make($0, companyID: id) }) ?? nil {
            let cur = engine.currency(for: company)
            let stake: Double = stakeKbbl
            let stakeCost: Double = engine.oilStakePrice(thousandBarrels: stake)
            PlantPicture(tradeID: company.type)
            PlantHeadline(title: s.headline)
            if s.priceHistory.count >= 2 {
                MBGlowChart(points: s.priceHistory, range: .month, labels: [], valueLabels: [],
                            accessibilityValue: "\(Figures.percent(s.marketIndex, decimals: 0)) of normal", title: "Oil price")
            }
            PlantFacts(facts: [
                PlantFact(value: cur.amount(s.barrelPrice), label: "a barrel today"),
                PlantFact(value: Int(saturating: s.barrelsLastWeek.rounded()).formatted(), label: "barrels last week"),
                PlantFact(value: Figures.percent(s.profitTax, decimals: 0), label: "goes to tax"),
            ])
            VStack(spacing: 0) {
                if s.fields.isEmpty {
                    MBEmptyState.nothingYet(title: "No fields yet")
                } else {
                    ForEach(s.fields) { (f: EnergyModel.FieldInfo) in fieldRow(f, money: s.money[f.id], cur) }
                }
                PlantRow(icon: .pin, title: "Drill a test well", subtitle: s.oddsText) {
                    PlantButton(title: cur.compact(s.drillCost), spoken: "Drill a test well for \(cur.compact(s.drillCost))") {
                        pending = PendingAction(title: "Drill a test well", message: "Most wells find nothing.", button: "Drill",
                                                alwaysAsk: true, amount: s.drillCost, currency: cur, run: { drill() })
                    }
                }
                PlantRow(icon: .plus, title: "Buy a stake", subtitle: "\(Int(stake / 1000)) M bbl, income right away") {
                    PlantButton(title: cur.compact(stakeCost), spoken: "Buy a stake for \(cur.compact(stakeCost))") {
                        pending = PendingAction(title: "Buy a stake", message: "The barrels run out over time.", button: "Buy a stake",
                                                alwaysAsk: true, amount: stakeCost, currency: cur, run: { buyStake(stake, cost: stakeCost, cur) })
                    }
                }
                HStack(spacing: MB.Space.s) {
                    ForEach([2000.0, 5000, 10000], id: \.self) { (k: Double) in
                        MBChip(title: "\(Int(k / 1000)) M bbl", isSelected: stakeKbbl == k) { stakeKbbl = k }
                    }
                    Spacer(minLength: 0)
                }
                .padding(.bottom, MB.Space.m)
                let option: Int = s.onContract ? 0 : 1
                let title: String = s.onContract ? "Sell at the market price" : "Sell on term contracts"
                let note: String = s.onContract ? "Every price swing is yours" : "Steadier, less upside"
                let price: String = cur.amount(s.onContract ? s.marketPrice : s.contractPrice)
                PlantRow(icon: .lock, title: title, subtitle: note) {
                    PlantButton(title: price, spoken: "\(title), \(price) a barrel") {
                        pending = switchStrategy(store, companyID: id, knob: "sell", option: option, title: title, currency: cur)
                    }
                }
            }
            .animation(MBMotion.enter, value: s.fields.map(\.id))
            .task(id: s.fields.map(\.id)) {
                let ids = Set(s.fields.map(\.id))
                if knownFields == nil { knownFields = ids; return }
                try? await Task.sleep(for: .milliseconds(1600))
                knownFields = ids
            }
        }
    }
}

struct CompanySalmon: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var company: Company
    @State private var pending: PendingAction?

    private func automation(stocking: Bool, harvesting: Bool) {
        if store.act({ $0.setSalmonAutomation(companyID: company.id, stocking: stocking, harvesting: harvesting) }) == nil {
            MBHaptics.play(.refuse)
            store.show("That setting could not be changed now.", tone: "warn")
        }
    }

    var body: some View {
        let id: Int = company.id
        let summary: PensPageSummary? = store.summary("pens.\(id)", { PensPageSummary.make($0, companyID: id) }) ?? nil
        let cur = engine.currency(for: company)
        VStack(alignment: .leading, spacing: MB.Space.l) {
            if let s = summary {
                PlantPicture(tradeID: company.type)
                PlantHeadline(title: s.headline, story: s.story)
                if s.pens.isEmpty {
                    MBEmptyState(drawing: .emptyPens, title: "No fish in the pens. Stock a pen and the fish grow week by week.")
                        .mbCard()
                        .accessibilityIdentifier("empty-pens")
                } else {
                    VStack(spacing: MB.Space.m) {
                        ForEach(s.pens) { (p: SalmonModel.FishCohort) in pen(p, s) }
                        if let bad = s.lousiest { liceLine(bad, s) }
                    }
                    .animation(MBMotion.enter, value: s.pens.count)
                }
                PlantFacts(facts: [
                    PlantFact(value: "\(Int(saturating: s.readyTonnes.rounded()).formatted()) t", label: "ready"),
                    PlantFact(value: cur.unitPrice(s.kiloPrice), label: "a kilo"),
                    PlantFact(value: cur.compact(s.readyValue), label: "if sold now"),
                ])
                .mbCard()
                penButtons(s, cur)
                VStack(alignment: .leading, spacing: 0) {
                    MBRow(title: "Stock new fish automatically", subtitle: "\(cur.compact(s.stockingCost)) a pen, then feed every week") {
                        MBSwitch(isOn: Binding(get: { s.stocking }, set: { v in automation(stocking: v, harvesting: s.harvesting) }), label: "Stock new fish automatically")
                    }
                    MBHairline()
                    MBRow(title: "Harvest when ripe") {
                        MBSwitch(isOn: Binding(get: { s.harvesting }, set: { v in automation(stocking: s.stocking, harvesting: v) }), label: "Harvest when ripe")
                    }
                }
            }
        }
        .mbConfirm($pending)
    }

    private func liceLine(_ p: SalmonModel.FishCohort, _ s: PensPageSummary) -> some View {
        let soon: Bool = p.illness >= s.lice.treatAt
        return VStack(alignment: .leading, spacing: MB.Space.xs) {
            HStack(alignment: .firstTextBaseline) {
                Text("Lice in pen \(p.id + 1)").mbText(.body, color: MB.ink)
                Spacer(minLength: MB.Space.s)
                Text(soon ? "Treat soon" : "Low").mbText(.rowFigure, color: MB.inkBright)
            }
            MBProgressBar(fraction: p.illness / (s.lice.treatAt * 2), tint: soon ? MB.loss : MB.brass, height: 8)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func penButtons(_ s: PensPageSummary, _ cur: Currency) -> some View {
        let id: Int = company.id
        HStack(spacing: MB.Space.m) {
            if let bad = s.lousiest {
                let cost: Double = engine.liceTreatmentCost(companyID: id, pen: bad.id)
                Button("Treat pen \(bad.id + 1)") {
                    pending = PendingAction(title: "Treat pen \(bad.id + 1)", message: "The pen is out for \(Figures.counted(s.lice.treatmentWeeks, "week", "weeks")) and does not grow.",
                                            button: "Treat", alwaysAsk: true, amount: cost, currency: cur, run: { treat(bad.id) })
                }
                .buttonStyle(MBSecondaryButtonStyle(size: .large))
                .accessibilityIdentifier("treat-pen")
            }
            if let ready = s.sellable {
                let value: Double = ready.harvestTonnes * 1000 * s.kiloPrice
                Button("Sell pen \(ready.id + 1)") {
                    pending = PendingAction(title: "Sell pen \(ready.id + 1)", message: "\(Int(saturating: ready.harvestTonnes.rounded()).formatted()) t for about \(cur.amount(value)).",
                                            button: "Sell", alwaysAsk: true, run: { sell(ready.id) })
                }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .accessibilityIdentifier("sell-pen")
            }
        }
    }

    private func treat(_ pen: Int) {
        switch store.act({ $0.treatPen(companyID: company.id, pen: pen) }) {
        case .done?:
            MBHaptics.play(.sealThud)
            MBSound.play(.stamp)
            store.show("Pen \(pen + 1) is being treated.", tone: "good")
        case .cash?:
            MBHaptics.play(.refuse)
            store.show("Not enough cash.", tone: "warn")
        default:
            MBHaptics.play(.refuse)
            store.show("That pen cannot be treated now.", tone: "warn")
        }
    }

    private func sell(_ pen: Int) {
        let cur = engine.currency(for: company)
        switch store.act({ $0.sellPen(companyID: company.id, pen: pen) }) {
        case .done(let revenue)?:
            MBHaptics.play(.rewardRise)
            MBSound.play(.reward)
            store.show("Sold for \(cur.amount(revenue)).", tone: "good")
        default:
            MBHaptics.play(.refuse)
            store.show("That pen cannot be sold now.", tone: "warn")
        }
    }

    private func pen(_ p: SalmonModel.FishCohort, _ s: PensPageSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            HStack(alignment: .firstTextBaseline) {
                Text("Pen \(p.id + 1)").mbText(.body, color: MB.ink)
                Spacer(minLength: MB.Space.s)
                Text(s.penText(p)).mbText(.rowFigure, color: MB.inkBright).monospacedDigit().multilineTextAlignment(.trailing)
            }
            MBProgressBar(fraction: p.readyShare, tint: p.isRipe ? MB.gain : MB.brass, height: 8)
        }
        .accessibilityElement(children: .combine)
    }
}
