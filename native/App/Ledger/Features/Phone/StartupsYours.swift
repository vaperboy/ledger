import SwiftUI
import GameCore
import Countries
import Businesses
import Finance
import Events
import Simulation

/// The player's own startups: each one is built and launched here, and its funding from other players shows on the same card.
struct YourStartupsSection: View {
    @Environment(GameStore.self) var store
    @ObservedObject private var market = StartupMarketStore.shared
    var engine: GameEngine
    @Binding var sheet: StartupSheet?
    @State private var open: Int?
    @State private var showPast = false
    @State private var pending: PendingAction?

    var body: some View {
        let all: [Startups.Founded] = engine.foundedStartups
        let live: [Startups.Founded] = all.filter { (f: Startups.Founded) -> Bool in f.live }
        let past: [Startups.Founded] = all.filter { (f: Startups.Founded) -> Bool in !f.live }
        let r = engine.founderRecord
        return LedgerSection(title: "Your startups", trailing: { Text("\(r.exits) exit\(r.exits == 1 ? "" : "s") \u{00B7} \(r.fails) failure\(r.fails == 1 ? "" : "s")").textStyle(.caption, tint: Theme.inkFaint) }) {
            VStack(alignment: .leading, spacing: 0) {
                if live.isEmpty {
                    EmptyState(glyph: Glyph.ventures, title: "You run no startup",
                               message: "Put in the seed money and pick who builds it. Other players can back it in three stages; their money waits in escrow until each milestone. Most startups fail.",
                               centered: false)
                        .padding(.vertical, Theme.Space.s)
                }
                ForEach(Array(live.enumerated()), id: \.element.id) { item in
                    if item.offset > 0 { Hairline() }
                    row(item.element)
                }
                if !past.isEmpty {
                    Button(showPast ? "Hide past startups" : "Past startups (\(past.count))") { showPast.toggle() }
                        .buttonStyle(TertiaryButtonStyle(size: .compact)).padding(.top, Theme.Space.s)
                    if showPast {
                        ForEach(past) { (f: Startups.Founded) in
                            LedgerRow(title: f.name, subtitle: "\(f.sectorName) \u{00B7} \(f.stageName)",
                                      value: f.exited ? engine.homeCurrency.tidyShort(f.exitValue) : "",
                                      pill: f.exited ? "Sold" : "Closed", pillTone: f.exited ? .good : .neutral)
                        }
                    }
                }
            }
        }
        .mbConfirm($pending)
    }

    private func row(_ f: Startups.Founded) -> some View {
        let cur: Currency = engine.homeCurrency
        let isOpen: Bool = open == f.id
        let status: (String, AcctPill.Tone) = statusPill(f)
        return VStack(alignment: .leading, spacing: 0) {
            LedgerRow(leading: .thumb(ThumbSpec(kind: .trade, key: f.sectorName, glyph: Glyph.ventures, initials: f.name, shape: .square)),
                      title: f.name,
                      subtitle: "\(f.productName.isEmpty ? f.sectorName : f.productName) \u{00B7} \(f.stageName) \u{00B7} \(Int(saturating: f.ownership.rounded()))% yours",
                      value: cur.tidyShort(f.valuation * f.ownership / 100),
                      valueNote: "cash \(cur.tidyShort(f.cash))",
                      pill: status.0, pillTone: status.1,
                      chevron: false, identifier: "startups-own-\(f.id)") { open = isOpen ? nil : f.id }
            if isOpen {
                StartupPanel(engine: engine, f: f, sheet: $sheet, pending: $pending)
                    .padding(.bottom, Theme.Space.m)
            }
        }
    }

    private func statusPill(_ f: Startups.Founded) -> (String, AcctPill.Tone) {
        if f.runwayWeeks < 8 { return ("\(f.runwayWeeks) wk runway", .bad) }
        if f.product?.phase == "ready" { return ("Ready to launch", .good) }
        if f.product?.phase == "live" { return ("On sale", .good) }
        if let s = market.listing(companyID: f.id), s.openStage != nil { return ("Raising", .neutral) }
        return ("\(f.runwayWeeks) wk runway", .neutral)
    }
}

private struct StartupPanel: View {
    @Environment(GameStore.self) var store
    @ObservedObject private var market = StartupMarketStore.shared
    var engine: GameEngine
    var f: Startups.Founded
    @Binding var sheet: StartupSheet?
    @Binding var pending: PendingAction?

    var body: some View {
        let cur: Currency = engine.homeCurrency
        let monthlyBurn: Double = f.burn * 52 / 12
        let short: Bool = f.runwayWeeks < 8
        let ready: Bool = f.product?.phase == "ready"
        return VStack(alignment: .leading, spacing: Theme.Space.s) {
            FigureCard(items: [
                .init(label: "You own", value: "\(Int(saturating: f.ownership.rounded()))%", sub: "worth \(cur.tidyShort(f.valuation * f.ownership / 100))"),
                .init(label: "Cash", value: cur.tidyShort(f.cash), tint: short ? Theme.loss : Theme.ink, sub: "\(f.runwayWeeks) weeks of runway"),
                .init(label: "Burn", value: cur.tidyShort(monthlyBurn), sub: "a month"),
            ])
            if let p = f.product { Text(productLine(p, cur)).textStyle(.caption, tint: Theme.inkFaint) }
            if short { Text("Runway is short: cut the team, put more money in from the company screen, or reach the next milestone so investors' money is released.").textStyle(.caption, tint: Theme.warn) }
            funding(cur)
            WrapRow {
                Group {
                    if ready {
                        Button("Launch it") { sheet = .launch(f.id) }.buttonStyle(PrimaryButtonStyle(size: .compact))
                    }
                    if let p = f.product, p.phase == "live" {
                        Button("Change the price") { sheet = .launch(f.id) }.buttonStyle(SecondaryButtonStyle(size: .compact))
                    }
                }
            }
            if let p = f.product { team(p) }
            if let p = f.product, p.ready { useInCompanies(p) }
            Button("Shut down") { askShutDown() }.buttonStyle(TertiaryButtonStyle(size: .compact))
        }
        .padding(.top, Theme.Space.xs)
    }

    /// Money from other players: the open stage, what waits in escrow, or the way to open the startup to them.
    @ViewBuilder private func funding(_ cur: Currency) -> some View {
        Text("Funding from players").capsLabel(Theme.inkFaint).padding(.top, Theme.Space.xs)
        if let s = market.listing(companyID: f.id) {
            VStack(alignment: .leading, spacing: Theme.Space.xs) {
                Text(StartupText.stageName(s) + " \u{00B7} " + StartupText.raiseWords(s)).textStyle(.caption)
                if s.openStage != nil { ProgressLine(fraction: StartupText.fraction(s), tint: Theme.accent, height: 4) }
                Text(s.escrowHeld > 0 ? "\(cur.tidyShort(s.escrowHeld)) waits in escrow until \(CrowdStartupRules.milestoneNames[min(2, s.milestones)].lowercased())."
                                      : "\(cur.tidyShort(s.releasedTotal)) released so far.")
                    .textStyle(.caption, tint: Theme.inkFaint).fixedSize(horizontal: false, vertical: true)
                NavigationLink { StartupPageView(startupID: s.id).environment(\.outsidePalette, OutsidePalette.game) } label: {
                    Text("See it as investors do").textStyle(.body, tint: Theme.accent, weight: .medium)
                }
                .buttonStyle(PressableStyle())
                .accessibilityIdentifier("startups-own-page-\(f.id)")
            }
        } else {
            Text("Not open to other players yet. Opening costs an entry fee; their money then waits in escrow and reaches the company at each milestone.")
                .textStyle(.caption, tint: Theme.inkFaint).fixedSize(horizontal: false, vertical: true)
            Button("Open to investors") { sheet = .open(f.id) }.buttonStyle(SecondaryButtonStyle(size: .compact))
                .accessibilityIdentifier("startups-open-\(f.id)")
        }
    }

    private func askShutDown() {
        let listed: Bool = market.listing(companyID: f.id) != nil
        pending = PendingAction(title: "Shut down \(f.name)?",
                                message: "The team goes and the product stops. Your stake is lost and it counts as a failure." + (listed ? " Money still in escrow goes back to the investors." : ""),
                                button: "Shut down", destructive: true, tone: .danger, icon: "power") {
            let done = store.act { $0.shutDownStartup(startupID: f.id) } ?? false
            store.show(done ? "Shut down." : "It was already closed.", tone: "n")
            if done { market.sync(store) }
        }
    }

    @ViewBuilder private func team(_ p: Startups.Product) -> some View {
        Text("Team and product").capsLabel(Theme.inkFaint).padding(.top, Theme.Space.xs)
        WrapRow {
            Group {
                Button("\u{2212} builder") {
                    store.settle(store.act { $0.changeBuilders(startupID: f.id, by: -1) }, "One builder let go (notice and severance paid by the company): slower work, lower wages.")
                }.buttonStyle(SecondaryButtonStyle(size: .compact)).disabled(f.developers == 0)
                Button("+ builder") {
                    store.settle(store.act { $0.changeBuilders(startupID: f.id, by: 1) }, "A builder hired at market pay: faster work, higher payroll.")
                }.buttonStyle(SecondaryButtonStyle(size: .compact)).disabled(f.developers >= 10)
                Button(p.selfHours > 0 ? "Stop working on it" : "Work on it yourself") {
                    let ok = store.act { $0.toggleOwnerHoursOnProduct(startupID: f.id) } ?? false
                    store.show(ok ? (p.selfHours > 0 ? "You stopped working on the product." : "You now put your free hours into the product.") : "You cannot build this product yourself.", tone: ok ? "good" : "warn")
                }.buttonStyle(SecondaryButtonStyle(size: .compact))
            }
        }
    }

    @ViewBuilder private func useInCompanies(_ p: Startups.Product) -> some View {
        let users = engine.companiesThatCanUseProduct(startupID: f.id)
        if !users.isEmpty {
            Text("Use it in your companies").capsLabel(Theme.inkFaint).padding(.top, Theme.Space.xs)
            ForEach(users, id: \.company.id) { c in
                let using: Bool = p.usedBy.contains(c.company.id)
                HStack {
                    VStack(alignment: .leading, spacing: Theme.Space.xxs) {
                        Text(c.company.name).textStyle(.body)
                        Text(c.effect.summary.tidyMoney).textStyle(.caption, tint: Theme.inkFaint)
                    }
                    Spacer()
                    Button(using ? "Stop" : "Use") {
                        let ok = store.act { $0.toggleProductUse(startupID: f.id, companyID: c.company.id) } ?? false
                        store.show(ok ? (using ? "\(c.company.name) stopped using it." : "\(c.company.name) now uses it.") : "Not possible right now.", tone: ok ? "good" : "warn")
                    }.buttonStyle(SecondaryButtonStyle(size: .compact))
                }
            }
        }
        if !users.isEmpty || !p.usedBy.isEmpty {
            HStack(spacing: Theme.Space.m) {
                Text("Your companies pay").textStyle(.caption)
                Spacer(minLength: Theme.Space.s)
                SegmentedPill(items: [0, 50, 100], title: { (pct: Int) -> String in "\(pct)%" },
                              selection: Binding<Int>(get: { Int(saturating: p.internalPrice.rounded()) }, set: { (pct: Int) in
                                  store.act { $0.setProductInternalPrice(startupID: f.id, percent: Double(pct)) }
                                  store.show("Your own companies pay \(pct)% of the list price for \(f.productName.isEmpty ? "the product" : f.productName).", tone: "n")
                              }))
                    .frame(maxWidth: 200)
            }
        }
    }

    private func productLine(_ p: Startups.Product, _ cur: Currency) -> String {
        let phase: String = p.phase == "live" ? "On sale" : p.phase == "ready" ? "Finished, waiting for your launch decision" : p.phase == "beta" ? "Being tested" : "Being built"
        var parts: [String] = ["\(phase) \(Int(saturating: (p.progress * 100).rounded()))%", "\(f.developers) builder\(f.developers == 1 ? "" : "s") on the payroll"]
        if f.teamWanted > f.developers && p.phase != "live" { parts.append("you asked for \(f.teamWanted)") }
        if p.phase == "live" && f.price > 0 { parts.append("\(cur.tidyDisplay(f.price)) each") }
        if p.selfHours > 0 { parts.append("you help") }
        if p.customers > 0 { parts.append("\(Int(p.customers)) customers") }
        if p.revenueWeekly > 0 { parts.append("\(cur.tidyShort(p.revenueWeekly)) a week") }
        return parts.joined(separator: " \u{00B7} ")
    }
}

/// Opening a startup: one sheet for the idea, who builds it, the money and the pitch other players read.
struct FoundStartupSheet: View {
    @Environment(GameStore.self) var store
    @Environment(OnlineSession.self) private var online
    @ObservedObject private var market = StartupMarketStore.shared
    @Environment(\.dismiss) private var systemDismiss
    @Environment(\.popupClose) private var popupClose
    private func dismiss() { if let close = popupClose { close() } else { systemDismiss() } }
    @State private var sectorID = StartupProducts.sectors.first?.id ?? ""
    @State private var productID = ""
    @State private var modelID = ""
    @State private var who = "c2"
    @State private var seed = 1.0
    @State private var factor = 3.0
    @State private var pitch = ""
    @State private var pending: PendingAction?

    var body: some View {
        VStack(spacing: 0) {
            Group {
                if let e = store.engine, let sec = StartupProducts.sector(sectorID) {
                    content(e, sec)
                }
            }
        }
        .mbConfirm($pending)
        .mbSheetTitle("Open a startup")
        .onChange(of: sectorID) { _, _ in productID = ""; modelID = "" }
    }

    @ViewBuilder private func content(_ e: GameEngine, _ sec: StartupProducts.Sector) -> some View {
        let cur: Currency = e.homeCurrency
        let product = sec.products.first { $0.id == productID } ?? sec.products[0]
        let model = sec.models.first { $0.id == modelID } ?? sec.models[0]
        let whoNow: String = who == "self" && !sec.canBuildYourself ? "c2" : who
        let plan = e.startupPlan(sector: sec.id, who: whoNow, seedMultiple: seed)
        let quote: CrowdStartups.FoundQuote? = CrowdStartups.foundQuote(e.state, sector: sec.id, who: whoNow, seedMultiple: seed, planFactor: factor, context: e.context)
        VStack(alignment: .leading, spacing: PopupSpace.card) {
            CardSection("Sector") {
                Picker("Sector", selection: $sectorID) { ForEach(StartupProducts.sectors) { Text($0.name).tag($0.id) } }.pickerStyle(.menu)
                Text("Capital need \(sec.capitalNeed) of 4 \u{00B7} built by \(sec.builders)" + (sec.canBuildYourself ? " \u{00B7} you can build it yourself" : "")).popupText(.caption)
            }
            CardSection("Product and how customers pay") {
                Picker("Product", selection: Binding(get: { product.id }, set: { productID = $0 })) { ForEach(sec.products, id: \.id) { Text($0.name).tag($0.id) } }.pickerStyle(.menu)
                Picker("Model", selection: Binding(get: { model.id }, set: { modelID = $0 })) { ForEach(sec.models, id: \.id) { Text($0.name).tag($0.id) } }.pickerStyle(.menu)
            }
            CardSection("Who builds it, and how much seed money") {
                let builderChoices: [String] = sec.canBuildYourself ? ["self", "c2", "c4"] : ["c2", "c4"]
                SegmentedPill(items: builderChoices, title: { $0 == "self" ? "You" : $0 == "c2" ? "2 builders" : "4 builders" }, selection: Binding(get: { whoNow }, set: { who = $0 }))
                SegmentedPill(items: [1.0, 2.0, 4.0], title: { $0 == 1.0 ? "Lean" : $0 == 2.0 ? "Double" : "Four times" }, selection: $seed)
                if let p = plan {
                    PopupRow(label: "Builders", value: p.builders == 0 ? "You, in your free hours" : "\(p.builders) at \(cur.tidyShort(p.buildersMonthly)) a month")
                    PopupRow(label: "Runway", value: "\(p.runwayWeeks) weeks")
                    PopupRow(label: "On sale", value: p.weeksToSell.map { "\($0) weeks" } ?? "Never")
                }
            }
            CardSection("How much other players are asked for") {
                SegmentedPill(items: CrowdStartupRules.planFactors, title: { (v: Double) -> String in v == 3.0 ? "You fund a third" : v == 2.0 ? "You fund half" : "You fund two thirds" }, selection: $factor)
                if let q = quote {
                    PopupRow(label: "Plan cost", value: cur.tidyShort(q.plan.cost))
                    PopupRow(label: "Players are asked for", value: cur.tidyShort(q.plan.investorTarget))
                    Text("Raised in three stages: " + CrowdStartupRules.stageNames.joined(separator: ", ").lowercased() + ". Each stage waits in escrow until its milestone. The share price comes from a fixed rule, not from you.").popupText(.caption)
                }
            }
            CardSection("Your pitch") {
                TextField("What it does and why it will sell", text: $pitch, axis: .vertical)
                    .lineLimit(2...5)
                    .popupField()
                    .onChange(of: pitch) { _, v in if v.count > CrowdStartupRules.pitchLimit { pitch = String(v.prefix(CrowdStartupRules.pitchLimit)) } }
                    .accessibilityIdentifier("startups-found-pitch")
                Text("Other players read this before they back you.").popupText(.caption)
            }
            if let q = quote { summary(e, sec, product.id, model.id, whoNow, q, cur) }
        }
    }

    @ViewBuilder private func summary(_ e: GameEngine, _ sec: StartupProducts.Sector, _ productID: String, _ modelID: String, _ whoNow: String,
                                      _ q: CrowdStartups.FoundQuote, _ cur: Currency) -> some View {
        let cash: Double = Payments.liquid(e.state)
        let enough: Bool = cash >= q.total
        let gate: CrowdStartupRules.FoundGate = CrowdStartupRules.foundGate(accountWeeks: market.accountWeeks(e), level: PlayerLevel.info(e.state).level)
        let blocked: String? = !gate.allowed ? gate.reasons.joined(separator: " ") : (enough ? nil : "You need \(cur.tidyShort(q.total - cash)) more in cash.")
        CardSection("What it costs first") {
            VStack(alignment: .leading, spacing: PopupSpace.row) {
                PopupRow(label: "Seed money, into the company", value: cur.tidyShort(q.founderPutIn))
                PopupRow(label: "Entry cost (not refunded)", value: cur.tidyShort(q.entryCost))
                PopupRow(label: "Registration", value: cur.tidyShort(q.registration))
                PopupRow(label: "Leaves your cash now", value: cur.tidyShort(q.total))
            }
            Text("Most startups fail and the money is lost. Money from other players makes your share smaller.").popupText(.caption)
            if let b = blocked { Text(b).popupText(.risk) }
        }
        Button("Open it for \(cur.tidyShort(q.total))") { ask(sec, productID, modelID, whoNow, q, cur) }
            .buttonStyle(PrimaryButtonStyle(fullWidth: true))
            .disabled(blocked != nil || market.busy)
            .accessibilityIdentifier("startups-found-go")
    }

    private func ask(_ sec: StartupProducts.Sector, _ productID: String, _ modelID: String, _ whoNow: String, _ q: CrowdStartups.FoundQuote, _ cur: Currency) {
        let seedNow: Double = seed, factorNow: Double = factor, text: String = pitch
        pending = PendingAction(title: "Open a \(sec.name) startup?",
                                message: "\(cur.tidyDisplay(q.total)) leaves your cash now; \(cur.tidyShort(q.entryCost)) of it is the entry cost and is gone for good. Other players are asked for \(cur.tidyShort(q.plan.investorTarget)) in three stages, held in escrow until each milestone.",
                                button: "Open it for \(cur.tidyShort(q.total))", alwaysAsk: true, amount: q.total, currency: cur,
                                risk: "Most startups fail and your own money is lost.", tone: .investment, icon: "lightbulb", waitsForAnswer: true) {
            Task { @MainActor in
                let r: StartupMarketResult = await market.found(store, online: online, sector: sec.id, product: productID, model: modelID, who: whoNow,
                                                                seed: seedNow, planFactor: factorNow, pitch: text)
                switch r {
                case .done(let words): MBHaptics.play(.sealThud); MBSound.play(.stamp); store.tell("Your startup is open", words, tone: "good"); dismiss()
                case .refused(let why): MBHaptics.play(.refuse); MBSound.play(.refuse); store.tell("Not opened", why, tone: "warn")
                }
            }
        }
    }
}

/// Opening an already founded startup to other players' money.
struct OpenToInvestorsSheet: View {
    @Environment(GameStore.self) var store
    @Environment(OnlineSession.self) private var online
    @ObservedObject private var market = StartupMarketStore.shared
    @Environment(\.dismiss) private var systemDismiss
    @Environment(\.popupClose) private var popupClose
    private func dismiss() { if let close = popupClose { close() } else { systemDismiss() } }
    var companyID: Int
    @State private var factor = 3.0
    @State private var pitch = ""
    @State private var pending: PendingAction?

    var body: some View {
        Group {
            if let e = store.engine, let f = Startups.founded(e.state, id: companyID), f.live { content(e, f) } else { Text("This startup is no longer running.").popupText(.body) }
        }
        .mbConfirm($pending)
        .mbSheetTitle("Open to investors")
    }

    @ViewBuilder private func content(_ e: GameEngine, _ f: Startups.Founded) -> some View {
        let cur: Currency = e.homeCurrency
        let plan = CrowdStartupRules.Plan(cost: max(1, f.invested) * factor, founderPutIn: max(1, f.invested))
        let entry: Double = StartupMarketStore.entryCost(e, plan: plan)
        let enough: Bool = Payments.liquid(e.state) >= entry
        VStack(alignment: .leading, spacing: PopupSpace.card) {
            Text(f.name).popupText(.figure)
            CardSection("How much other players are asked for") {
                SegmentedPill(items: CrowdStartupRules.planFactors, title: { (v: Double) -> String in v == 3.0 ? "You fund a third" : v == 2.0 ? "You fund half" : "You fund two thirds" }, selection: $factor)
                PopupRow(label: "Your money in it", value: cur.tidyShort(plan.founderPutIn))
                PopupRow(label: "Players are asked for", value: cur.tidyShort(plan.investorTarget))
                PopupRow(label: "Entry cost (not refunded)", value: cur.tidyShort(entry))
            }
            CardSection("Your pitch") {
                TextField("What it does and why it will sell", text: $pitch, axis: .vertical)
                    .lineLimit(2...5)
                    .popupField()
                    .onChange(of: pitch) { _, v in if v.count > CrowdStartupRules.pitchLimit { pitch = String(v.prefix(CrowdStartupRules.pitchLimit)) } }
            }
            if !enough { Text("You need \(cur.tidyShort(entry - Payments.liquid(e.state))) more in cash.").popupText(.risk) }
            Button("Open it for \(cur.tidyShort(entry))") { ask(f, entry, cur) }
                .buttonStyle(PrimaryButtonStyle(fullWidth: true)).disabled(!enough || market.busy)
                .accessibilityIdentifier("startups-open-go")
        }
    }

    private func ask(_ f: Startups.Founded, _ entry: Double, _ cur: Currency) {
        let factorNow: Double = factor, text: String = pitch
        pending = PendingAction(title: "Open \(f.name) to investors?",
                                message: "\(cur.tidyDisplay(entry)) entry cost leaves your cash and is not refunded. Players' money waits in escrow and reaches the company at each milestone; their shares make yours smaller.",
                                button: "Open it", alwaysAsk: true, amount: entry, currency: cur, tone: .investment, icon: "lightbulb", waitsForAnswer: true) {
            Task { @MainActor in
                switch await market.open(store, online: online, companyID: f.id, planFactor: factorNow, pitch: text) {
                case .done(let words): MBHaptics.play(.sealThud); MBSound.play(.stamp); store.tell("Open to investors", words, tone: "good"); dismiss()
                case .refused(let why): MBHaptics.play(.refuse); MBSound.play(.refuse); store.tell("Not opened", why, tone: "warn")
                }
            }
        }
    }
}

struct StartupLaunchSheet: View {
    @Environment(GameStore.self) var store
    @Environment(\.dismiss) private var systemDismiss
    @Environment(\.popupClose) private var popupClose
    private func dismiss() { if let close = popupClose { close() } else { systemDismiss() } }
    var engine: GameEngine
    var f: Startups.Founded
    @State private var priceStep = 2
    @State private var campaign = 0

    private var launched: Bool { f.product?.phase == "live" }
    private static let steps: [Double] = [0.5, 0.75, 1, 1.25, 1.5, 2, 3]

    var body: some View {
        let cur = engine.homeCurrency
        let steps: [Double] = Self.steps
        // Steps are taken from the sector's usual price, so changing the price again never compounds.
        let base: Double = f.listPrice > 0 ? f.listPrice : f.price
        let factor: Double = steps[min(max(0, priceStep), steps.count - 1)]
        let price: Double = base * factor
        let budgets: [Double] = [0, cur.scaledPrice(1000), cur.scaledPrice(3000), cur.scaledPrice(8000)]
        let weekly: Double = budgets[min(max(0, campaign), budgets.count - 1)]
        let funnel: StartupModel.Funnel? = engine.startupLaunchPreview(startupID: f.id, price: price)
        VStack(spacing: 0) {
            Group {
                VStack(alignment: .leading, spacing: PopupSpace.card) {
                    CardSection("Price per customer") {
                        SegmentedPill(items: Array(steps.indices), title: { "\(Int(saturating: (steps[$0] * 100).rounded()))%" }, selection: $priceStep)
                        Text("\(cur.tidyDisplay(price)) for each customer. 100% is the usual price in this sector; cheaper brings more customers, dearer fewer.").popupText(.caption)
                    }
                    if !launched {
                        CardSection("Marketing each week") {
                            SegmentedPill(items: Array(budgets.indices), title: { $0 == 0 ? "None" : cur.tidyShort(budgets[$0]) }, selection: $campaign)
                            Text("Paid by the company from its own cash, on the ordinary online channel. More awareness brings more customers; it is a real cost.").popupText(.caption)
                        }
                    }
                    if let funnel {
                        FigureCard(items: [
                            .init(label: "New customers", value: String(Int(saturating: funnel.newCustomersWeekly.rounded())), sub: "a week, without luck"),
                            .init(label: "Can look after", value: String(Int(funnel.capacity)), sub: "customers with today's team"),
                            .init(label: "Revenue", value: cur.tidyShort(funnel.weeklyRevenueAt), sub: "a week once they join"),
                            .init(label: "Your cash", value: cur.tidyShort(f.cash), sub: "\(f.runwayWeeks) weeks of runway"),
                        ])
                    }
                    Text("Customers beyond what the team can serve leave faster. Support staff serve far more than builders; hire one under Team.").popupText(.caption)
                    Button(launched ? "Set this price" : "Launch at \(cur.tidyDisplay(price))") { decide(price, weekly) }
                        .buttonStyle(PrimaryButtonStyle(fullWidth: true))
                }
            }
        }
        .mbSheetTitle(launched ? "Change the price" : "Launch")
        .onAppear { priceStep = Self.nearestStep(current: f.price, base: f.listPrice > 0 ? f.listPrice : f.price) }
    }

    /// The step closest to the price set now, so the sheet opens on it.
    static func nearestStep(current: Double, base: Double) -> Int {
        guard base > 0 else { return 2 }
        let ratio: Double = current / base
        return steps.indices.min { (a: Int, b: Int) -> Bool in abs(steps[a] - ratio) < abs(steps[b] - ratio) } ?? 2
    }

    private func decide(_ price: Double, _ weekly: Double) {
        if launched {
            let ok = store.act { $0.setStartupPrice(startupID: f.id, price: price) } ?? false
            store.show(ok ? "New price set. Customers answer over the coming weeks." : "That price could not be set.", tone: ok ? "good" : "warn")
            if ok { dismiss() }
            return
        }
        switch store.act({ $0.launchStartup(startupID: f.id, price: price, marketingChannel: weekly > 0 ? "google" : nil, marketingWeekly: weekly) }) {
        case .ok?: store.show("\(f.name) is launched. Sales start next week.", tone: "good"); dismiss()
        case .notReady?: store.show("The product is not finished yet.", tone: "warn")
        default: store.show("That price does not work.", tone: "warn")
        }
    }
}
