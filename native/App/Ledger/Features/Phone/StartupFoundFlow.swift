import SwiftUI
import GameCore
import Countries
import Businesses
import Finance
import Events
import Simulation

enum FoundStep: Int, CaseIterable {
    case sector, product, model, builders, seed, share, pitch, summary

    var title: String {
        switch self {
        case .sector: return "Which sector?"
        case .product: return "What do you sell?"
        case .model: return "How do customers pay?"
        case .builders: return "Who builds it?"
        case .seed: return "How much seed money?"
        case .share: return "How much do you fund?"
        case .pitch: return "Your pitch"
        case .summary: return "Check and open"
        }
    }
}

struct FoundProgressLine: View {
    let step: FoundStep

    var body: some View {
        let total: Int = FoundStep.allCases.count
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text("Step \(step.rawValue + 1) of \(total)").mbText(.caption, color: MB.inkSoft)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(MB.hair)
                    Capsule().fill(MB.brass).frame(width: geo.size.width * CGFloat(step.rawValue + 1) / CGFloat(total))
                        .animation(MBMotion.timed(.easeOut, 0.2), value: step)
                }
            }
            .frame(height: 4)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Step \(step.rawValue + 1) of \(total)")
        .accessibilityIdentifier("startups-found-progress")
    }
}

struct PitchCardPreview: View {
    var sectorName: String
    var tradeKey: String
    var productName: String
    var modelName: String
    var builders: Int
    var cost: Double
    var currency: Currency
    var pitch: String

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            HStack(alignment: .top, spacing: MB.Space.m) {
                MBCrestWell(art: EmpireArt.trade(tradeKey), size: .s44, label: sectorName)
                    .id(tradeKey)
                    .transition(.opacity)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(productName).mbText(.cardTitle, color: MB.ink).id(productName).transition(.opacity)
                    Text(modelName).mbText(.caption, color: MB.inkSoft).id(modelName).transition(.opacity)
                }
                Spacer(minLength: MB.Space.s)
            }
            HStack(spacing: MB.Space.xs) {
                ForEach(0..<max(1, builders), id: \.self) { n in
                    MBPortrait(face: nil, mood: nil, size: .xs, label: "Builder \(n + 1)", ring: .none)
                }
                Spacer()
                MBRollingFigure(value: cost, currency: currency, role: .cardFigure, feedback: false)
            }
            Text(pitch.isEmpty ? "Your pitch shows here" : pitch)
                .mbText(.body, color: pitch.isEmpty ? MB.inkFaint : MB.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(MB.Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .animation(MBMotion.timed(.easeInOut, 0.15), value: tradeKey)
        .animation(MBMotion.timed(.easeInOut, 0.15), value: productName)
        .animation(MBMotion.timed(.easeInOut, 0.15), value: modelName)
    }
}


struct FoundStartupSheet: View {
    @Environment(GameStore.self) var store
    @Environment(OnlineSession.self) private var online
    @Environment(\.dismiss) private var systemDismiss
    @Environment(\.popupClose) private var popupClose
    private func dismiss() { if let close = popupClose { close() } else { systemDismiss() } }
    private let market = StartupMarketStore.shared
    @State private var step: FoundStep = .sector
    @State private var sectorID = StartupProducts.sectors.first?.id ?? ""
    @State private var productID = ""
    @State private var modelID = ""
    @State private var who = "c2"
    @State private var seed = 1.0
    @State private var factor = 3.0
    @State private var pitch = ""

    var body: some View {
        Group {
            if let e = store.engine, let sec = StartupProducts.sector(sectorID) {
                content(e, sec)
            }
        }
        .mbSheetTitle("Open a startup")
        .onChange(of: sectorID) { _, _ in productID = ""; modelID = "" }
    }

    @ViewBuilder private func content(_ e: GameEngine, _ sec: StartupProducts.Sector) -> some View {
        let cur: Currency = e.homeCurrency
        let product = sec.products.first { $0.id == productID } ?? sec.products[0]
        let model = sec.models.first { $0.id == modelID } ?? sec.models[0]
        let whoNow: String = who == "self" && !sec.canBuildYourself ? "c2" : who
        let quote: CrowdStartups.FoundQuote? = CrowdStartups.foundQuote(e.state, sector: sec.id, who: whoNow, seedMultiple: seed, planFactor: factor, context: e.context)
        VStack(alignment: .leading, spacing: MB.Space.l) {
            FoundProgressLine(step: step)
            Text(step.title).mbText(.screenTitle, color: MB.ink).accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: MB.Space.m) {
                stepBody(e, sec, product, model, whoNow, quote, cur)
            }
            .id(step)
            .transition(.opacity)
        }
        .padding(.horizontal, MB.Space.page)
        .padding(.bottom, MB.Space.l)
        .animation(MBMotion.timed(.easeInOut, 0.15), value: step)
        .mbSheetFooter { footer(e, quote, cur) }
    }

    @ViewBuilder private func stepBody(_ e: GameEngine, _ sec: StartupProducts.Sector, _ product: (id: String, name: String), _ model: (id: String, name: String), _ whoNow: String,
                                       _ quote: CrowdStartups.FoundQuote?, _ cur: Currency) -> some View {
        switch step {
        case .sector:
            WrapRow(spacing: MB.Space.s) {
                ForEach(StartupProducts.sectors) { (s: StartupProducts.Sector) in
                    MBChip(title: s.name, isSelected: s.id == sectorID) { sectorID = s.id }
                }
            }
            Text("Capital need \(sec.capitalNeed) of 4 \u{00B7} built by \(sec.builders)" + (sec.canBuildYourself ? " \u{00B7} you can build it yourself" : "")).mbText(.caption, color: MB.inkFaint)
        case .product:
            WrapRow(spacing: MB.Space.s) {
                ForEach(sec.products, id: \.id) { p in MBChip(title: p.name, isSelected: p.id == product.id) { productID = p.id } }
            }
        case .model:
            WrapRow(spacing: MB.Space.s) {
                ForEach(sec.models, id: \.id) { m in MBChip(title: m.name, isSelected: m.id == model.id) { modelID = m.id } }
            }
        case .builders:
            let choices: [String] = sec.canBuildYourself ? ["self", "c2", "c4"] : ["c2", "c4"]
            MBSegmented(selection: Binding(get: { whoNow }, set: { who = $0 }), items: choices,
                        title: { $0 == "self" ? "You" : $0 == "c2" ? "2 builders" : "4 builders" }, style: .range, label: "Who builds it")
            if let p = e.startupPlan(sector: sec.id, who: whoNow, seedMultiple: seed) {
                row("Builders", p.builders == 0 ? "You, in your free hours" : "\(p.builders) at \(cur.short(p.buildersMonthly)) a month")
            }
        case .seed:
            MBSegmented(selection: $seed, items: [1.0, 2.0, 4.0], title: { $0 == 1.0 ? "Lean" : $0 == 2.0 ? "Double" : "Four times" }, style: .range, label: "Seed money")
            if let p = e.startupPlan(sector: sec.id, who: whoNow, seedMultiple: seed) {
                row("Runway", "\(p.runwayWeeks) weeks")
                row("On sale", p.weeksToSell.map { "\($0) weeks" } ?? "Never")
            }
        case .share:
            MBSegmented(selection: $factor, items: CrowdStartupRules.planFactors,
                        title: { (v: Double) -> String in v == 3.0 ? "A third" : v == 2.0 ? "Half" : "Two thirds" }, style: .range, label: "Your share of the plan")
            if let q = quote {
                row("Plan cost", cur.short(q.plan.cost))
                row("Players are asked for", cur.short(q.plan.investorTarget))
                Text("Raised in three stages: " + CrowdStartupRules.stageNames.joined(separator: ", ").lowercased() + ". Each stage waits in escrow until its milestone. The share price comes from a fixed rule, not from you.")
                    .mbText(.caption, color: MB.inkFaint).fixedSize(horizontal: false, vertical: true)
            }
        case .pitch:
            MBField(text: $pitch, placeholder: "What it does and why it will sell", lines: 2...5)
                .onChange(of: pitch) { _, v in if v.count > CrowdStartupRules.pitchLimit { pitch = String(v.prefix(CrowdStartupRules.pitchLimit)) } }
                .accessibilityIdentifier("startups-found-pitch")
            Text("\(pitch.count) of \(CrowdStartupRules.pitchLimit). Other players read this before they back you.").mbText(.caption, color: MB.inkFaint)
        case .summary:
            PitchCardPreview(sectorName: sec.name, tradeKey: StartupText.tradeKey(sec.name, e), productName: product.name, modelName: model.name,
                             builders: whoNow == "self" ? 0 : whoNow == "c4" ? 4 : 2, cost: quote?.plan.cost ?? 0, currency: cur, pitch: pitch)
            if let q = quote { summary(e, q, cur) }
        }
    }

    private func row(_ title: String, _ value: String) -> some View {
        MBRow(title: title, trailing: { Text(value).mbText(.body, color: MB.inkSoft) })
    }

    @ViewBuilder private func footer(_ e: GameEngine, _ quote: CrowdStartups.FoundQuote?, _ cur: Currency) -> some View {
        if step == .summary {
            if let q = quote, let sec = StartupProducts.sector(sectorID) {
                let blocked: String? = blockedReason(e, q, cur)
                MBHoldButton(title: "Hold to open it \u{00B7} \(cur.short(q.total))", doneTitle: "Opened", tone: .gold, identifier: "startups-found-go") {
                    commit(sec, productChoice(sec), modelChoice(sec), whoChoice(sec), q, cur)
                }
                .disabled(blocked != nil)
                backButton
            }
        } else {
            Button("Next") { MBHaptics.play(.tick); advance(1) }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .accessibilityIdentifier("startups-found-next")
            if step != .sector { backButton }
        }
    }

    private var backButton: some View {
        Button("Back") { MBHaptics.play(.tick); advance(-1) }
            .buttonStyle(MBQuietButtonStyle())
            .accessibilityIdentifier("startups-found-back")
    }

    private func advance(_ by: Int) {
        guard let next = FoundStep(rawValue: step.rawValue + by) else { return }
        step = next
    }

    private func productChoice(_ sec: StartupProducts.Sector) -> String { (sec.products.first { $0.id == productID } ?? sec.products[0]).id }
    private func modelChoice(_ sec: StartupProducts.Sector) -> String { (sec.models.first { $0.id == modelID } ?? sec.models[0]).id }
    private func whoChoice(_ sec: StartupProducts.Sector) -> String { who == "self" && !sec.canBuildYourself ? "c2" : who }

    private func blockedReason(_ e: GameEngine, _ q: CrowdStartups.FoundQuote, _ cur: Currency) -> String? {
        let cash: Double = Payments.liquid(e.state)
        let gate: CrowdStartupRules.FoundGate = CrowdStartupRules.foundGate(accountWeeks: market.accountWeeks(e), level: PlayerLevel.info(e.state).level)
        if !gate.allowed { return gate.reasons.joined(separator: " ") }
        return cash >= q.total ? nil : "You need \(cur.short(q.total - cash)) more in cash."
    }

    @ViewBuilder private func summary(_ e: GameEngine, _ q: CrowdStartups.FoundQuote, _ cur: Currency) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            MBRow(title: "Seed money, into the company", trailing: { MBMoney(amount: q.founderPutIn, currency: cur, role: .rowFigure) })
            MBRow(title: "Entry cost (not refunded)", trailing: { MBMoney(amount: q.entryCost, currency: cur, role: .rowFigure) })
            MBRow(title: "Registration", trailing: { MBMoney(amount: q.registration, currency: cur, role: .rowFigure) })
            Text("Leaves your cash now").mbText(.caption, color: MB.inkSoft)
            MBMoney(amount: q.total, currency: cur, role: .bigFigure)
            Text("Most startups fail and the money is lost. Money from other players makes your share smaller.").mbText(.caption, color: MB.inkFaint)
            if let b = blockedReason(e, q, cur) { Text(b).mbText(.caption, color: MB.loss) }
        }
    }

    private func commit(_ sec: StartupProducts.Sector, _ productID: String, _ modelID: String, _ whoNow: String, _ q: CrowdStartups.FoundQuote, _ cur: Currency) {
        let seedNow: Double = seed, factorNow: Double = factor, text: String = pitch
        let crest: MBArtKey? = store.engine.map { (e: GameEngine) -> MBArtKey in EmpireArt.trade(StartupText.tradeKey(sec.name, e)) }
        Task { @MainActor in
            let r: StartupMarketResult = await market.found(store, online: online, sector: sec.id, product: productID, model: modelID, who: whoNow,
                                                            seed: seedNow, planFactor: factorNow, pitch: text)
            switch r {
            case .done(let words):
                store.post(MBEvent(id: "startup-founded-\(sec.name)", level: .moment, family: .dealSigned, title: "Startup founded", text: words, amount: q.total,
                                   currencyCode: cur.country.currencyCode, companyID: nil, face: nil, crest: crest, layout: .contract, seal: "Founded",
                                   painting: "moment.launch", feel: .sealThud, sound: .stamp, link: nil, choices: [], messageID: nil))
                dismiss()
            case .refused(let why):
                store.show(why, tone: "warn")
            }
        }
    }
}
