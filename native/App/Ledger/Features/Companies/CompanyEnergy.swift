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
    @Environment(\.outsidePalette) private var palette
    var body: some View {
        VStack(spacing: 0) {
            if rule { Hairline() }
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(label.tidyText).mbText(.body, color: palette.ink)
                    if !sub.isEmpty { Text(sub.tidyText).mbText(.caption, color: palette.inkFaint).fixedSize(horizontal: false, vertical: true) }
                }
                Spacer(minLength: MB.Space.s)
                Text(value.tidyText).mbText(.rowFigure, color: tint ?? palette.ink).multilineTextAlignment(.trailing)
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

private struct EnergyFigure: View {
    let label: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(value).mbText(.cardFigure, color: MB.inkBright).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
            Text(label).mbText(.caption, color: MB.inkSoft).lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private extension View {
    func energyCard() -> some View {
        frame(maxWidth: .infinity, alignment: .leading).mbCard()
    }
}

private let energyColumns = [GridItem(.flexible(), spacing: MB.Space.m), GridItem(.flexible(), spacing: MB.Space.m)]

struct CompanyEnergy: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var company: Company
    @State private var blocks = 2.0
    @State private var stakeKbbl = 2000.0
    @State private var pending: PendingAction?
    @State private var knownFields: Set<Int>?

    var body: some View {
        ScrollViewReader { proxy in
            VStack(alignment: .leading, spacing: MB.Space.l) {
                if company.type == "power" {
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
    HStack(spacing: MB.Space.m) {
        MBIconView(.chartUp, size: MB.Icon.m, color: MB.brass)
        Text("Plant").mbText(.cardTitle)
    }
    Text("Your turbines, what they produce at the power price, and building more capacity.").mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
}
                    plant(proxy)
                } else {
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
    HStack(spacing: MB.Space.m) {
        MBIconView(.chartUp, size: MB.Icon.m, color: MB.brass)
        Text("Fields").mbText(.cardTitle)
    }
    Text("Oil and gas fields, what they produce, and how to buy or find more.").mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
}
                    oil
                }
            }
        }
        .mbConfirm($pending)
    }

    private func isLarge(_ cost: Double, _ cur: Currency) -> Bool {
        cost > 10 * ConfirmThreshold.limit(step: ConfirmThreshold.step, currency: cur)
    }

    private func order(_ mw: Double, cost: Double, _ cur: Currency) {
        if store.act({ $0.orderTurbines(companyID: company.id, megawatts: mw) }) == true {
            MBHaptics.play(.sealThud)
            MBSound.play(.stamp)
            store.show("Ordered \(Int(mw)) MW. Construction has started.", tone: "good")
        } else {
            MBHaptics.play(.refuse)
            store.show("The company does not have \(cur.tidyShort(cost)) in cash. Put money in under Finances.", tone: "warn")
        }
    }

    private func plant(_ proxy: ScrollViewProxy) -> some View {
        let p = engine.powerPlant(companyID: company.id)
        let cur = engine.currency(for: company)
        let perMW = engine.turbinePrice(companyID: company.id)
        let lw = company.value("lastW")
        let share: Double = lw["cap"].double > 0 ? min(1, lw["units"].double / lw["cap"].double) : 0
        let mw = blocks * 5
        let cost = perMW * mw
        let index = engine.state.economy.power
        let empty = p == nil || ((p?.megawatts ?? 0) <= 0 && (p?.building ?? 0) <= 0)
        return VStack(alignment: .leading, spacing: MB.Space.l) {
            if empty {
                MBEmptyState(drawing: .nothingYet, title: "No generation yet", actionTitle: "Order capacity") {
                    withAnimation(MBMotion.enter) { proxy.scrollTo("buildMore", anchor: .top) }
                }
            } else if let p {
                VStack(alignment: .leading, spacing: MB.Space.m) {
                    HStack(spacing: MB.Space.l) {
                        VStack(spacing: MB.Space.xs) {
                            MBRingGauge(value: share, label: "Output", tone: .brass, size: .s96, centre: "\(Int((share * 100).rounded()))%")
                            Text("\(Int(saturating: p.megawatts.rounded())) MW installed").mbText(.caption, color: MB.inkSoft)
                        }
                        if p.building > 0 {
                            let weeks = p.weeksToReady ?? 0
                            VStack(spacing: MB.Space.xs) {
                                MBRingGauge(value: min(1, max(0, 1 - Double(weeks) / 8)), label: "Being built", tone: .brass, size: .s64, style: .segments(8))
                                Text("ready in \(weeks) weeks").mbText(.caption, color: MB.inkSoft)
                            }
                            .transition(.mbCard)
                        }
                    }
                    HStack(alignment: .top, spacing: MB.Space.m) {
                        EnergyFigure(label: "Producing", value: "\(Int(saturating: p.megawatts.rounded())) MW")
                        EnergyFigure(label: "Being built", value: "\(Int(saturating: p.building.rounded())) MW")
                        EnergyFigure(label: "Output last week", value: "\(Int(saturating: p.outputMWh.rounded())) MWh")
                    }
                    MBRow(title: "Average price", subtitle: "Sold at the power market price, less what is hedged.") {
                        Text(cur.tidyShort(p.averagePrice) + " / MWh").mbText(.rowFigure, color: MB.inkBright).monospacedDigit()
                    }
                    MBRow(title: "Market price index") {
                        Text(String(format: "%.0f%% of normal", index * 100))
                            .mbText(.rowFigure, color: index < 0.85 ? MB.caution : index > 1.15 ? MB.gain : MB.inkBright).monospacedDigit()
                    }
                }
                .energyCard()
                .animation(MBMotion.enter, value: p.building > 0)
            }
            VStack(alignment: .leading, spacing: MB.Space.m) {
                Text("Build more").mbText(.cardTitle, color: MB.ink)
                HStack {
                    Text("\(Int(mw)) MW").mbText(.rowFigure, color: MB.inkBright).monospacedDigit()
                    Spacer()
                    MBStepper(value: $blocks, range: 1...20, label: "Megawatts to order, in blocks of 5")
                }
                MBMoney(amount: cost, currency: cur, role: .bigFigure, kind: .cost)
                Text("\(cur.tidyShort(perMW)) per MW. New capacity takes \(buildWeeks) weeks to build and only then produces. Output follows the weather and the season.")
                    .mbText(.caption, color: MB.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
                if isLarge(cost, cur) {
                    MBHoldButton(title: "Hold to order \(Int(mw)) MW", doneTitle: "Ordered") { order(mw, cost: cost, cur) }
                } else {
                    Button("Order \(Int(mw)) MW") {
                        pending = PendingAction(title: "Order \(Int(mw)) MW?", message: "About \(cur.tidyDisplay(cost)) is paid from your account (it has \(cur.tidyShort(company.cash))). Nothing is produced for \(buildWeeks) weeks, and output then follows the weather and the power price.", button: "Order", amount: cost, currency: cur, tone: .investment, icon: "bolt") {
                            order(mw, cost: cost, cur)
                        }
                    }
                    .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                }
            }
            .energyCard()
            .id("buildMore")
        }
    }

    private var buildWeeks: Int { EnergyModel.source(of: company).buildWeeks }

    private func fieldStatus(_ f: EnergyModel.FieldInfo) -> (text: String, state: MBStatusPill.State) {
        switch f.state {
        case "dev": return (text: "Developing", state: .live)
        case "prod": return (text: "Producing", state: .ok)
        default: return (text: "Depleted", state: .closed)
        }
    }

    private func fieldCard(_ f: EnergyModel.FieldInfo, peak: Double) -> some View {
        let state: String = f.state == "dev" ? "in \(f.weeksToProduction) weeks" : f.state == "prod" ? "producing" : "depleted"
        let fraction: Double = peak > 0 ? f.weeklyBarrels / peak : 0
        let isNew = knownFields.map { !$0.contains(f.id) } ?? false
        let st: (text: String, state: MBStatusPill.State) = fieldStatus(f)
        return MBObjectCard(picture: nil, icon: .factory, name: f.name,
                            detail: String(format: "%.1f M bbl left", f.millionBarrelsLeft) + " · " + state,
                            gauge: MBObjectGauge(value: fraction, label: "Output", tone: .brass),
                            statusText: st.text, statusState: st.state)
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
            store.show("The company needs \(cur.tidyShort(cost)) in cash.", tone: "warn")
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

    private var oil: some View {
        let cur = engine.currency(for: company)
        let fields = engine.oilFields(companyID: company.id)
        let price = engine.oilPricePerBarrel(companyID: company.id)
        let drillCost = engine.explorationCost()
        let peak = fields.map(\.weeklyBarrels).max() ?? 0
        let index = engine.state.economy.oil
        let stakeCost = engine.oilStakePrice(thousandBarrels: stakeKbbl)
        return VStack(alignment: .leading, spacing: MB.Space.l) {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                HStack(alignment: .top, spacing: MB.Space.m) {
                    EnergyFigure(label: "Fields", value: "\(fields.filter { $0.state != "depleted" }.count)")
                    EnergyFigure(label: "Last week", value: "\(Int(saturating: company.lastWeekUnits.rounded())) kbbl")
                    EnergyFigure(label: "Oil price per barrel", value: cur.tidyShort(price))
                }
                MBRow(title: "Market index", subtitle: "Taxes on oil are very high. Term contracts take part of the swing out.") {
                    Text(String(format: "%.0f%% of normal", index * 100))
                        .mbText(.rowFigure, color: index < 0.85 ? MB.caution : index > 1.15 ? MB.gain : MB.inkBright).monospacedDigit()
                }
            }
            .energyCard()
            if fields.isEmpty {
                MBEmptyState(drawing: .nothingYet, title: "No fields yet")
            } else {
                LazyVGrid(columns: energyColumns, spacing: MB.Space.m) {
                    ForEach(fields, id: \.id) { (f: EnergyModel.FieldInfo) in fieldCard(f, peak: peak) }
                }
                .animation(MBMotion.enter, value: fields.map(\.id))
            }
            VStack(alignment: .leading, spacing: MB.Space.m) {
                Text("Buy a stake").mbText(.cardTitle, color: MB.ink)
                Text("A stake in a producing field gives income right away, and the barrels run out over time.")
                    .mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: MB.Space.s) {
                    ForEach([2000.0, 5000, 10000], id: \.self) { (k: Double) in
                        MBChip(title: "\(Int(k / 1000)) M bbl · " + cur.tidyShort(engine.oilStakePrice(thousandBarrels: k)), isSelected: stakeKbbl == k) { stakeKbbl = k }
                    }
                }
                if isLarge(stakeCost, cur) {
                    MBHoldButton(title: "Hold to buy a stake", doneTitle: "Bought") { buyStake(stakeKbbl, cost: stakeCost, cur) }
                } else {
                    Button("Buy stake") {
                        let k = stakeKbbl
                        pending = PendingAction(title: "Buy a stake with \(Int(k / 1000)) M barrels left?", message: "\(cur.tidyDisplay(stakeCost)) from your account (it has \(cur.tidyShort(company.cash))). The field produces right away, and the barrels run out over time.", button: "Buy stake", amount: stakeCost, currency: cur, tone: .investment, icon: "drop") {
                            buyStake(k, cost: stakeCost, cur)
                        }
                    }
                    .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                }
            }
            .energyCard()
            VStack(alignment: .leading, spacing: MB.Space.m) {
                HStack(spacing: MB.Space.m) {
                    MBIconView(.factory, size: 22, color: MB.brass)
                    Text("Drill an exploration well").mbText(.cardTitle, color: MB.ink)
                }
                MBMoney(amount: drillCost, currency: cur, role: .bigFigure, kind: .cost)
                Text("Most wells find nothing; a hit takes about three years to produce.")
                    .mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                MBHoldButton(title: "Hold to drill", doneTitle: "Drilled", duration: 1.6) { drill() }
            }
            .energyCard()
        }
        .task(id: fields.map(\.id)) {
            let ids = Set(fields.map(\.id))
            if knownFields == nil { knownFields = ids; return }
            try? await Task.sleep(for: .milliseconds(1600))
            knownFields = ids
        }
    }
}

struct CompanySalmon: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var company: Company

    private func automation(stocking: Bool, harvesting: Bool) {
        if store.act({ $0.setSalmonAutomation(companyID: company.id, stocking: stocking, harvesting: harvesting) }) == nil {
            MBHaptics.play(.refuse)
            store.show("That setting could not be changed now.", tone: "warn")
        }
    }

    var body: some View {
        let cohorts = engine.salmonCohorts(companyID: company.id)
        let cur = engine.currency(for: company)
        let fm = company.value("fm")
        let stocking = company.value("flags")["autoStock"].isNull || company.value("flags")["autoStock"].double != 0
        let harvesting = company.value("flags")["harvest"].isNull || company.value("flags")["harvest"].double != 0
        return VStack(alignment: .leading, spacing: MB.Space.l) {
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
    HStack(spacing: MB.Space.m) {
        MBIconView(.globe, size: MB.Icon.m, color: MB.brass)
        Text("Fish").mbText(.cardTitle)
    }
    Text("The salmon in your pens, the price per kilo and whether to keep stocking and harvesting.").mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
}
            HStack(alignment: .top, spacing: MB.Space.m) {
                EnergyFigure(label: "Fish", value: String(format: "%.0f k", cohorts.reduce(0) { $0 + $1.fish } / 1000))
                EnergyFigure(label: "Biomass", value: "\(Int(saturating: fm["bio"].double.rounded())) t")
                EnergyFigure(label: "Price a kilo", value: cur.tidyShort(engine.salmonPricePerKilo()))
            }
            .energyCard()
            if cohorts.isEmpty {
                VStack(spacing: MB.Space.s) {
                    MBEmptyState(drawing: .nothingYet, title: "No fish in the pens")
                    Text("A new cohort is stocked when the cash allows. About 18 months to harvest.")
                        .mbText(.caption, color: MB.inkSoft).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                }
            } else {
                LazyVGrid(columns: energyColumns, spacing: MB.Space.m) {
                    ForEach(cohorts) { c in
                        MBObjectCard(picture: .cell(sheet: "items", cell: "fishing_gear"), icon: .factory, name: "Pen \(c.id + 1)",
                                     detail: "\(Int(saturating: c.fish.rounded())) fish · " + String(format: "%.1f kg each", c.kilosEach),
                                     gauge: MBObjectGauge(value: c.readyShare, label: "Ready", tone: .brass),
                                     statusText: c.readyShare >= 1 ? "Ready" : "Growing", statusState: c.readyShare >= 1 ? .ok : .live)
                            .transition(.mbCard)
                    }
                }
                .animation(MBMotion.enter, value: cohorts.count)
            }
            VStack(alignment: .leading, spacing: 0) {
                MBRow(title: "Stock new fish automatically") {
                    MBSwitch(isOn: Binding(get: { stocking }, set: { v in automation(stocking: v, harvesting: harvesting) }), label: "Stock new fish automatically")
                }
                MBRow(title: "Harvest when ripe") {
                    MBSwitch(isOn: Binding(get: { harvesting }, set: { v in automation(stocking: stocking, harvesting: v) }), label: "Harvest when ripe")
                }
                Text("A cohort costs a few million up front, then feed every week.").mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
            .energyCard()
        }
    }
}
