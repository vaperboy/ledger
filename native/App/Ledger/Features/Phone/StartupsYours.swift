import SwiftUI
import GameCore
import Countries
import Businesses
import Finance
import Events
import Simulation

enum EmpireArt {
    static func trade(_ key: String) -> MBArtKey { .file(key.hasPrefix("trade.") ? key : "trade." + key) }
}

struct StartupCardModel: Equatable {
    var id: Int
    var name: String
    var tradeKey: String
    var productLine: String
    var worth: Double
    var cash: Double
    var currency: Currency
    var progress: Double
    var phaseWord: String
    var runwayWeeks: Int
    var ready: Bool
    var live: Bool
    var raising: Bool
    var escrowStages: Int?

    var pill: (text: String, state: MBStatusPill.State) {
        if runwayWeeks < 8 { return ("\(runwayWeeks) wk runway", .tight) }
        if ready { return ("Ready to launch", .live) }
        if live { return ("On sale", .ok) }
        if raising { return ("Raising", .closed) }
        return ("\(runwayWeeks) wk runway", .closed)
    }

    static func == (a: StartupCardModel, b: StartupCardModel) -> Bool {
        a.id == b.id && a.name == b.name && a.productLine == b.productLine && a.worth == b.worth && a.cash == b.cash
            && a.progress == b.progress && a.phaseWord == b.phaseWord && a.runwayWeeks == b.runwayWeeks && a.ready == b.ready
            && a.live == b.live && a.raising == b.raising && a.escrowStages == b.escrowStages
    }
}

struct StartupObjectCard<Panel: View>: View {
    var model: StartupCardModel
    var isOpen: Bool
    var toggle: () -> Void
    private let panel: Panel

    init(model: StartupCardModel, isOpen: Bool, toggle: @escaping () -> Void, @ViewBuilder panel: () -> Panel) {
        self.model = model
        self.isOpen = isOpen
        self.toggle = toggle
        self.panel = panel()
    }

    var body: some View {
        let pill = model.pill
        VStack(alignment: .leading, spacing: MB.Space.m) {
            Button(action: toggle) {
                VStack(alignment: .leading, spacing: MB.Space.m) {
                    HStack(alignment: .top, spacing: MB.Space.m) {
                        MBCrestWell(art: EmpireArt.trade(model.tradeKey), size: .s44, label: model.name)
                        VStack(alignment: .leading, spacing: MB.Space.xxs) {
                            Text(model.name).mbText(.name, color: MB.ink).lineLimit(2)
                            Text(model.productLine).mbText(.caption, color: MB.inkSoft).lineLimit(2)
                        }
                        Spacer(minLength: MB.Space.s)
                        MBStatusPill(text: pill.text, state: pill.state)
                            .animation(MBMotion.resolved(.fade), value: pill.text)
                    }
                    HStack(alignment: .bottom, spacing: MB.Space.m) {
                        VStack(alignment: .leading, spacing: MB.Space.xxs) {
                            MBMoney(amount: model.worth, currency: model.currency, role: .cardFigure)
                            Text("cash \(model.currency.tidyShort(model.cash))").mbText(.caption, color: MB.inkFaint)
                        }
                        Spacer(minLength: MB.Space.s)
                        if let stages = model.escrowStages {
                            MBRingGauge(value: Double(stages) / 3, label: "Escrow", tone: .gain, size: .s28, style: .segments(3))
                        }
                        MBRingGauge(value: model.progress, label: model.phaseWord, tone: .brass, size: .s44)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(MBPressStyle())
            .accessibilityIdentifier("startups-own-\(model.id)")
            if isOpen {
                panel
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(MB.Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .animation(MBMotion.resolved(.enter), value: isOpen)
    }
}

struct YourStartupsSection: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var listings: [Int: CrowdStartup]
    @Binding var sheet: StartupSheet?
    @State private var open: Int?
    @State private var showPast = false

    var body: some View {
        let all: [Startups.Founded] = engine.foundedStartups
        let live: [Startups.Founded] = all.filter { (f: Startups.Founded) -> Bool in f.live }
        let past: [Startups.Founded] = all.filter { (f: Startups.Founded) -> Bool in !f.live }
        let r = engine.founderRecord
        VStack(alignment: .leading, spacing: MB.Space.gutter) {
            HStack(alignment: .firstTextBaseline) {
                Text("Your startups").mbText(.cardTitle, color: MB.ink)
                Spacer()
                Text("\(r.exits) exit\(r.exits == 1 ? "" : "s") \u{00B7} \(r.fails) failure\(r.fails == 1 ? "" : "s")").mbText(.caption, color: MB.inkFaint)
            }
            if live.isEmpty {
                MBEmptyState(drawing: .nothingYet,
                             title: "You run no startup. Put in the seed money and pick who builds it; other players can back it in three stages.",
                             actionTitle: "Open a startup", action: { sheet = .found })
            }
            ForEach(live) { (f: Startups.Founded) in
                StartupObjectCard(model: model(f), isOpen: open == f.id, toggle: {
                    MBHaptics.play(.tick)
                    open = open == f.id ? nil : f.id
                }) {
                    StartupPanel(engine: engine, f: f, listing: listings[f.id], sheet: $sheet)
                }
                .transition(.opacity.combined(with: .scale(scale: 0.96)))
            }
            if !past.isEmpty {
                Button(showPast ? "Hide past startups" : "Past startups (\(past.count))") { showPast.toggle() }
                    .buttonStyle(MBQuietButtonStyle())
                if showPast {
                    VStack(spacing: 0) {
                        ForEach(past) { (f: Startups.Founded) in
                            MBRow(title: f.name, subtitle: "\(f.sectorName) \u{00B7} \(f.stageName)", trailing: {
                                HStack(spacing: MB.Space.s) {
                                    if f.exited { MBMoney(amount: f.exitValue, currency: engine.homeCurrency, role: .rowFigure) }
                                    MBStatusPill(text: f.exited ? "Sold" : "Closed", state: f.exited ? .ok : .closed)
                                }
                            })
                        }
                    }
                    .padding(.horizontal, MB.Space.l)
                    .mbCard()
                }
            }
        }
        .animation(MBMotion.resolved(.exit), value: live.map { (f: Startups.Founded) -> Int in f.id })
    }

    private func model(_ f: Startups.Founded) -> StartupCardModel {
        let cur: Currency = engine.homeCurrency
        let p = f.product
        let phase: String = p?.phase ?? "building"
        let word: String = phase == "live" ? "On sale" : phase == "ready" ? "Ready" : phase == "beta" ? "Testing" : "Building"
        let listing = listings[f.id]
        return StartupCardModel(
            id: f.id, name: f.name, tradeKey: StartupBrowseSection.tradeKey(f.sectorName, engine),
            productLine: "\(f.productName.isEmpty ? f.sectorName : f.productName) \u{00B7} \(f.stageName) \u{00B7} \(Int(saturating: f.ownership.rounded()))% yours",
            worth: f.valuation * f.ownership / 100, cash: f.cash, currency: cur,
            progress: phase == "live" ? 1 : (p?.progress ?? 0), phaseWord: word, runwayWeeks: f.runwayWeeks,
            ready: phase == "ready", live: phase == "live", raising: listing?.openStage != nil,
            escrowStages: listing.map { (s: CrowdStartup) -> Int in min(3, s.milestones) })
    }
}

private struct StartupTile<Value: View>: View {
    var label: String
    var note: String
    var tint: Color = MB.inkFaint
    @ViewBuilder var value: Value

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(label).mbText(.caption, color: MB.inkFaint)
            value
            Text(note).mbText(.caption, color: tint).lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct StartupUseRow: View {
    @Environment(GameStore.self) var store
    var startupID: Int
    var companyID: Int
    var companyName: String
    var effect: String
    var using: Bool
    @State private var on: Bool

    init(startupID: Int, companyID: Int, companyName: String, effect: String, using: Bool) {
        self.startupID = startupID
        self.companyID = companyID
        self.companyName = companyName
        self.effect = effect
        self.using = using
        _on = State(initialValue: using)
    }

    var body: some View {
        MBRow(title: companyName, subtitle: effect, trailing: { MBSwitch(isOn: $on, label: companyName) })
            .onChange(of: on) { _, v in
                guard v != using else { return }
                let ok: Bool = store.act { $0.toggleProductUse(startupID: startupID, companyID: companyID) } ?? false
                if ok {
                    store.show(v ? "\(companyName) now uses it." : "\(companyName) stopped using it.", tone: "good")
                } else {
                    on = using
                    store.show("Not possible right now.", tone: "warn")
                }
            }
    }
}

private struct StartupPanel: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var f: Startups.Founded
    var listing: CrowdStartup?
    @Binding var sheet: StartupSheet?
    @State private var builders: Double
    @State private var selfOn: Bool
    @State private var internalPct: Int

    init(engine: GameEngine, f: Startups.Founded, listing: CrowdStartup?, sheet: Binding<StartupSheet?>) {
        self.engine = engine
        self.f = f
        self.listing = listing
        _sheet = sheet
        _builders = State(initialValue: Double(f.developers))
        _selfOn = State(initialValue: (f.product?.selfHours ?? 0) > 0)
        _internalPct = State(initialValue: Int(saturating: (f.product?.internalPrice ?? 100).rounded()))
    }

    var body: some View {
        let cur: Currency = engine.homeCurrency
        let monthlyBurn: Double = f.burn * 52 / 12
        let short: Bool = f.runwayWeeks < 8
        let ready: Bool = f.product?.phase == "ready"
        VStack(alignment: .leading, spacing: MB.Space.m) {
            HStack(alignment: .top, spacing: MB.Space.m) {
                StartupTile(label: "You own", note: "worth \(cur.tidyShort(f.valuation * f.ownership / 100))") {
                    Text("\(Int(saturating: f.ownership.rounded()))%").mbText(.rowFigure, color: MB.ink)
                }
                StartupTile(label: "Cash", note: "\(f.runwayWeeks) weeks of runway", tint: short ? MB.caution : MB.inkFaint) {
                    MBMoney(amount: f.cash, currency: cur, role: .rowFigure)
                }
                StartupTile(label: "Burn", note: "a month") {
                    MBRollingFigure(value: monthlyBurn, currency: cur, role: .rowFigure, feedback: false)
                }
            }
            .mbStagger(0)
            if let p = f.product { Text(productLine(p, cur)).mbText(.caption, color: MB.inkFaint).fixedSize(horizontal: false, vertical: true).mbStagger(1) }
            if short {
                Text("Runway is short: cut the team, put more money in from the company screen, or reach the next milestone so investors' money is released.")
                    .mbText(.caption, color: MB.caution).fixedSize(horizontal: false, vertical: true).mbStagger(2)
            }
            funding(cur).mbStagger(3)
            if ready {
                Button("Launch it") { sheet = .launch(f.id) }.buttonStyle(MBPrimaryButtonStyle(size: .regular)).mbStagger(4)
            }
            if let p = f.product, p.phase == "live" {
                Button("Change the price") { sheet = .launch(f.id) }.buttonStyle(MBSecondaryButtonStyle(size: .small)).mbStagger(4)
            }
            if let p = f.product { team(p).mbStagger(5) }
            if let p = f.product, p.ready { useInCompanies(p).mbStagger(6) }
            MBHoldButton(title: "Hold to shut down", doneTitle: "Shut down", tone: .danger, identifier: "startups-shutdown-\(f.id)") { shutDown() }
                .mbStagger(7)
        }
        .padding(.top, MB.Space.xs)
    }

    @ViewBuilder private func funding(_ cur: Currency) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Funding from players").mbText(.cardTitle, color: MB.ink)
            if let s = listing {
                Text(StartupText.stageName(s) + " \u{00B7} " + StartupText.raiseWords(s)).mbText(.caption, color: MB.inkSoft)
                if s.openStage != nil {
                    Capsule().fill(MB.hair).frame(height: 4)
                        .overlay(alignment: .leading) {
                            GeometryReader { geo in Capsule().fill(MB.brass).frame(width: geo.size.width * min(1, max(0, StartupText.fraction(s)))) }
                        }
                }
                Text(s.escrowHeld > 0 ? "\(cur.tidyShort(s.escrowHeld)) waits in escrow until \(CrowdStartupRules.milestoneNames[min(2, s.milestones)].lowercased())."
                                      : "\(cur.tidyShort(s.releasedTotal)) released so far.")
                    .mbText(.caption, color: MB.inkFaint).fixedSize(horizontal: false, vertical: true)
                NavigationLink { StartupPageView(startupID: s.id).environment(\.outsidePalette, OutsidePalette.game) } label: {
                    Text("See it as investors do")
                }
                .buttonStyle(MBQuietButtonStyle())
                .accessibilityIdentifier("startups-own-page-\(f.id)")
            } else {
                Text("Not open to other players yet. Opening costs an entry fee; their money then waits in escrow and reaches the company at each milestone.")
                    .mbText(.caption, color: MB.inkFaint).fixedSize(horizontal: false, vertical: true)
                Button("Open to investors") { sheet = .open(f.id) }.buttonStyle(MBSecondaryButtonStyle(size: .small))
                    .accessibilityIdentifier("startups-open-\(f.id)")
            }
        }
    }

    @ViewBuilder private func team(_ p: Startups.Product) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Team and product").mbText(.cardTitle, color: MB.ink)
            MBRow(title: "Builders", trailing: { MBStepper(value: $builders, range: 0...10, label: "Builders") })
                .onChange(of: builders) { _, v in changeBuilders(to: Int(v)) }
            MBRow(title: "Work on it yourself", trailing: { MBSwitch(isOn: $selfOn, label: "Work on it yourself") })
                .onChange(of: selfOn) { _, v in toggleSelf(v, p) }
        }
    }

    private func changeBuilders(to target: Int) {
        let delta: Int = target - f.developers
        guard delta != 0 else { return }
        let by: Int = delta > 0 ? 1 : -1
        let text: String = by < 0 ? "One builder let go (notice and severance paid by the company): slower work, lower wages." : "A builder hired at market pay: faster work, higher payroll."
        let ok: Bool = store.settle(store.act { $0.changeBuilders(startupID: f.id, by: by) }, text, tone: "good")
        if !ok { builders = Double(f.developers) }
    }

    private func toggleSelf(_ on: Bool, _ p: Startups.Product) {
        guard on != (p.selfHours > 0) else { return }
        let ok: Bool = store.act { $0.toggleOwnerHoursOnProduct(startupID: f.id) } ?? false
        if ok {
            store.show(on ? "You now put your free hours into the product." : "You stopped working on the product.", tone: "good")
        } else {
            selfOn = p.selfHours > 0
            store.show("You cannot build this product yourself.", tone: "warn")
        }
    }

    @ViewBuilder private func useInCompanies(_ p: Startups.Product) -> some View {
        let users = engine.companiesThatCanUseProduct(startupID: f.id)
        VStack(alignment: .leading, spacing: MB.Space.s) {
            if !users.isEmpty {
                Text("Use it in your companies").mbText(.cardTitle, color: MB.ink)
                ForEach(users, id: \.company.id) { c in
                    StartupUseRow(startupID: f.id, companyID: c.company.id, companyName: c.company.name, effect: c.effect.summary.tidyMoney, using: p.usedBy.contains(c.company.id))
                }
            }
            if !users.isEmpty || !p.usedBy.isEmpty {
                Text("Your companies pay").mbText(.caption, color: MB.inkSoft)
                MBSegmented(selection: $internalPct, items: [0, 50, 100], title: { (pct: Int) -> String in "\(pct)%" }, style: .range, label: "Your companies pay")
                    .onChange(of: internalPct) { _, pct in
                        _ = store.act { $0.setProductInternalPrice(startupID: f.id, percent: Double(pct)) }
                        store.show("Your own companies pay \(pct)% of the list price for \(f.productName.isEmpty ? "the product" : f.productName).", tone: "good")
                    }
            }
        }
    }

    private func shutDown() {
        let done: Bool = store.act { $0.shutDownStartup(startupID: f.id) } ?? false
        if done {
            MBHaptics.play(.dealLost)
            MBSound.play(.dealLost)
            store.show("\(f.name) is shut down.", tone: "n")
            StartupMarketStore.shared.sync(store)
        } else {
            store.show("It was already closed.", tone: "n")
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

private struct PitchCardPreview: View {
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
        .animation(.easeInOut(duration: 0.15), value: tradeKey)
        .animation(.easeInOut(duration: 0.15), value: productName)
        .animation(.easeInOut(duration: 0.15), value: modelName)
    }
}

struct FoundStartupSheet: View {
    @Environment(GameStore.self) var store
    @Environment(OnlineSession.self) private var online
    @Environment(\.dismiss) private var systemDismiss
    @Environment(\.popupClose) private var popupClose
    private func dismiss() { if let close = popupClose { close() } else { systemDismiss() } }
    private let market = StartupMarketStore.shared
    @State private var sectorID = StartupProducts.sectors.first?.id ?? ""
    @State private var productID = ""
    @State private var modelID = ""
    @State private var who = "c2"
    @State private var seed = 1.0
    @State private var factor = 3.0
    @State private var pitch = ""

    var body: some View {
        ScrollView {
            if let e = store.engine, let sec = StartupProducts.sector(sectorID) {
                content(e, sec)
            }
        }
        .scrollIndicators(.hidden)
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
        VStack(alignment: .leading, spacing: MB.Space.l) {
            PitchCardPreview(sectorName: sec.name, tradeKey: StartupBrowseSection.tradeKey(sec.name, e), productName: product.name, modelName: model.name,
                             builders: whoNow == "self" ? 0 : whoNow == "c4" ? 4 : 2, cost: quote?.plan.cost ?? 0, currency: cur, pitch: pitch)
            Text("Sector").mbText(.cardTitle, color: MB.ink)
            ScrollView(.horizontal) {
                HStack(spacing: MB.Space.s) {
                    ForEach(StartupProducts.sectors) { (s: StartupProducts.Sector) in
                        MBChip(title: s.name, isSelected: s.id == sectorID) { sectorID = s.id }
                    }
                }
            }
            .scrollIndicators(.hidden)
            Text("Capital need \(sec.capitalNeed) of 4 \u{00B7} built by \(sec.builders)" + (sec.canBuildYourself ? " \u{00B7} you can build it yourself" : "")).mbText(.caption, color: MB.inkFaint)
            Text("Product and how customers pay").mbText(.cardTitle, color: MB.ink)
            ScrollView(.horizontal) {
                HStack(spacing: MB.Space.s) {
                    ForEach(sec.products, id: \.id) { p in MBChip(title: p.name, isSelected: p.id == product.id) { productID = p.id } }
                }
            }
            .scrollIndicators(.hidden)
            ScrollView(.horizontal) {
                HStack(spacing: MB.Space.s) {
                    ForEach(sec.models, id: \.id) { m in MBChip(title: m.name, isSelected: m.id == model.id) { modelID = m.id } }
                }
            }
            .scrollIndicators(.hidden)
            Text("Who builds it, and how much seed money").mbText(.cardTitle, color: MB.ink)
            let builderChoices: [String] = sec.canBuildYourself ? ["self", "c2", "c4"] : ["c2", "c4"]
            MBSegmented(selection: Binding(get: { whoNow }, set: { who = $0 }), items: builderChoices,
                        title: { $0 == "self" ? "You" : $0 == "c2" ? "2 builders" : "4 builders" }, style: .range, label: "Who builds it")
            MBSegmented(selection: $seed, items: [1.0, 2.0, 4.0], title: { $0 == 1.0 ? "Lean" : $0 == 2.0 ? "Double" : "Four times" }, style: .range, label: "Seed money")
            if let p = plan {
                row("Builders", p.builders == 0 ? "You, in your free hours" : "\(p.builders) at \(cur.tidyShort(p.buildersMonthly)) a month")
                row("Runway", "\(p.runwayWeeks) weeks")
                row("On sale", p.weeksToSell.map { "\($0) weeks" } ?? "Never")
            }
            Text("How much other players are asked for").mbText(.cardTitle, color: MB.ink)
            MBSegmented(selection: $factor, items: CrowdStartupRules.planFactors,
                        title: { (v: Double) -> String in v == 3.0 ? "You fund a third" : v == 2.0 ? "You fund half" : "You fund two thirds" }, style: .range, label: "Your share of the plan")
            if let q = quote {
                MBRow(title: "Plan cost", trailing: { MBRollingFigure(value: q.plan.cost, currency: cur, role: .rowFigure, feedback: false) })
                MBRow(title: "Players are asked for", trailing: { MBRollingFigure(value: q.plan.investorTarget, currency: cur, role: .rowFigure, feedback: false) })
                Text("Raised in three stages: " + CrowdStartupRules.stageNames.joined(separator: ", ").lowercased() + ". Each stage waits in escrow until its milestone. The share price comes from a fixed rule, not from you.")
                    .mbText(.caption, color: MB.inkFaint).fixedSize(horizontal: false, vertical: true)
            }
            Text("Your pitch").mbText(.cardTitle, color: MB.ink)
            MBField(text: $pitch, lines: 2...5, placeholder: "What it does and why it will sell")
                .onChange(of: pitch) { _, v in if v.count > CrowdStartupRules.pitchLimit { pitch = String(v.prefix(CrowdStartupRules.pitchLimit)) } }
                .accessibilityIdentifier("startups-found-pitch")
            Text("\(pitch.count) of \(CrowdStartupRules.pitchLimit). Other players read this before they back you.").mbText(.caption, color: MB.inkFaint)
            if let q = quote { summary(e, sec, product.id, model.id, whoNow, q, cur) }
        }
        .padding(.horizontal, MB.Space.page)
        .padding(.bottom, MB.Space.l)
    }

    private func row(_ title: String, _ value: String) -> some View {
        MBRow(title: title, trailing: { Text(value).mbText(.body, color: MB.inkSoft) })
    }

    @ViewBuilder private func summary(_ e: GameEngine, _ sec: StartupProducts.Sector, _ productID: String, _ modelID: String, _ whoNow: String,
                                      _ q: CrowdStartups.FoundQuote, _ cur: Currency) -> some View {
        let cash: Double = Payments.liquid(e.state)
        let enough: Bool = cash >= q.total
        let gate: CrowdStartupRules.FoundGate = CrowdStartupRules.foundGate(accountWeeks: market.accountWeeks(e), level: PlayerLevel.info(e.state).level)
        let blocked: String? = !gate.allowed ? gate.reasons.joined(separator: " ") : (enough ? nil : "You need \(cur.tidyShort(q.total - cash)) more in cash.")
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("What it costs first").mbText(.cardTitle, color: MB.ink)
            MBRow(title: "Seed money, into the company", trailing: { MBMoney(amount: q.founderPutIn, currency: cur, role: .rowFigure) })
            MBRow(title: "Entry cost (not refunded)", trailing: { MBMoney(amount: q.entryCost, currency: cur, role: .rowFigure) })
            MBRow(title: "Registration", trailing: { MBMoney(amount: q.registration, currency: cur, role: .rowFigure) })
            Text("Leaves your cash now").mbText(.caption, color: MB.inkSoft)
            MBMoney(amount: q.total, currency: cur, role: .bigFigure)
            Text("Most startups fail and the money is lost. Money from other players makes your share smaller.").mbText(.caption, color: MB.inkFaint)
            if let b = blocked { Text(b).mbText(.caption, color: MB.loss) }
            MBHoldButton(title: "Hold to open it \u{00B7} \(cur.tidyShort(q.total))", doneTitle: "Opened", tone: .gold, identifier: "startups-found-go") {
                commit(sec, productID, modelID, whoNow, q, cur)
            }
            .disabled(blocked != nil)
        }
    }

    private func commit(_ sec: StartupProducts.Sector, _ productID: String, _ modelID: String, _ whoNow: String, _ q: CrowdStartups.FoundQuote, _ cur: Currency) {
        let seedNow: Double = seed, factorNow: Double = factor, text: String = pitch
        let crest: MBArtKey? = store.engine.map { (e: GameEngine) -> MBArtKey in EmpireArt.trade(StartupBrowseSection.tradeKey(sec.name, e)) }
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

struct OpenToInvestorsSheet: View {
    @Environment(GameStore.self) var store
    @Environment(OnlineSession.self) private var online
    @Environment(\.dismiss) private var systemDismiss
    @Environment(\.popupClose) private var popupClose
    private func dismiss() { if let close = popupClose { close() } else { systemDismiss() } }
    private let market = StartupMarketStore.shared
    var companyID: Int
    @State private var factor = 3.0
    @State private var pitch = ""

    var body: some View {
        Group {
            if let e = store.engine, let f = Startups.founded(e.state, id: companyID), f.live { content(e, f) } else { Text("This startup is no longer running.").mbText(.body, color: MB.inkSoft) }
        }
        .mbSheetTitle("Open to investors")
    }

    @ViewBuilder private func content(_ e: GameEngine, _ f: Startups.Founded) -> some View {
        let cur: Currency = e.homeCurrency
        let plan = CrowdStartupRules.Plan(cost: max(1, f.invested) * factor, founderPutIn: max(1, f.invested))
        let entry: Double = StartupMarketStore.entryCost(e, plan: plan)
        let enough: Bool = Payments.liquid(e.state) >= entry
        VStack(alignment: .leading, spacing: MB.Space.l) {
            Text(f.name).mbText(.cardTitle, color: MB.ink)
            MBSegmented(selection: $factor, items: CrowdStartupRules.planFactors,
                        title: { (v: Double) -> String in v == 3.0 ? "You fund a third" : v == 2.0 ? "You fund half" : "You fund two thirds" }, style: .range, label: "Your share of the plan")
            MBRow(title: "Your money in it", trailing: { MBMoney(amount: plan.founderPutIn, currency: cur, role: .rowFigure) })
            MBRow(title: "Players are asked for", trailing: { MBMoney(amount: plan.investorTarget, currency: cur, role: .rowFigure) })
            MBRow(title: "Entry cost (not refunded)", trailing: { MBMoney(amount: entry, currency: cur, role: .rowFigure) })
            MBField(text: $pitch, lines: 2...5, placeholder: "What it does and why it will sell")
                .onChange(of: pitch) { _, v in if v.count > CrowdStartupRules.pitchLimit { pitch = String(v.prefix(CrowdStartupRules.pitchLimit)) } }
            if !enough { Text("You need \(cur.tidyShort(entry - Payments.liquid(e.state))) more in cash.").mbText(.caption, color: MB.loss) }
            MBHoldButton(title: "Hold to open \u{00B7} \(cur.tidyShort(entry))", doneTitle: "Open", tone: .gold, identifier: "startups-open-go") { commit(f) }
                .disabled(!enough)
        }
    }

    private func commit(_ f: Startups.Founded) {
        let factorNow: Double = factor, text: String = pitch
        Task { @MainActor in
            switch await market.open(store, online: online, companyID: f.id, planFactor: factorNow, pitch: text) {
            case .done(let words):
                dismiss()
                store.show(words, tone: "good")
            case .refused(let why):
                store.show(why, tone: "warn")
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
    @State private var priceStepDouble = 2.0
    @State private var campaign = 0
    @State private var funnel: StartupModel.Funnel?

    private var launched: Bool { f.product?.phase == "live" }
    private static let steps: [Double] = [0.5, 0.75, 1, 1.25, 1.5, 2, 3]
    private var step: Int { min(max(0, Int(priceStepDouble.rounded())), Self.steps.count - 1) }
    private var base: Double { f.listPrice > 0 ? f.listPrice : f.price }
    private var price: Double { base * Self.steps[step] }

    var body: some View {
        let cur = engine.homeCurrency
        let budgets: [Double] = [0, cur.scaledPrice(1000), cur.scaledPrice(3000), cur.scaledPrice(8000)]
        let weekly: Double = budgets[min(max(0, campaign), budgets.count - 1)]
        let pct: Int = Int(saturating: (Self.steps[step] * 100).rounded())
        VStack(alignment: .leading, spacing: MB.Space.l) {
            Text("\(cur.tidyDisplay(price)) each \u{00B7} \(pct)%").mbText(.cardTitle, color: MB.ink)
            MBSlider(value: $priceStepDouble, range: 0...6, step: 1, marks: [MBSliderMark(value: 2, label: "Usual")], label: "Price per customer")
            Text("100% is the usual price in this sector; cheaper brings more customers, dearer fewer.").mbText(.caption, color: MB.inkFaint)
            if !launched {
                Text("Marketing each week").mbText(.cardTitle, color: MB.ink)
                MBSegmented(selection: $campaign, items: Array(budgets.indices), title: { $0 == 0 ? "None" : cur.tidyShort(budgets[$0]) }, style: .range, label: "Marketing each week")
                Text("Paid by the company from its own cash, on the ordinary online channel. More awareness brings more customers; it is a real cost.")
                    .mbText(.caption, color: MB.inkFaint).fixedSize(horizontal: false, vertical: true)
            }
            if let funnel {
                HStack(alignment: .top, spacing: MB.Space.m) {
                    StartupTile(label: "New customers", note: "a week, without luck") {
                        MBRollingFigure(value: funnel.newCustomersWeekly.rounded(), format: { String(Int(saturating: $0)) }, feedback: false)
                    }
                    StartupTile(label: "Can look after", note: "customers with today's team") {
                        MBRollingFigure(value: funnel.capacity, format: { String(Int(saturating: $0)) }, feedback: false)
                    }
                }
                HStack(alignment: .top, spacing: MB.Space.m) {
                    StartupTile(label: "Revenue", note: "a week once they join") {
                        MBRollingFigure(value: funnel.weeklyRevenueAt, currency: cur, role: .rowFigure, feedback: false)
                    }
                    StartupTile(label: "Your cash", note: "\(f.runwayWeeks) weeks of runway") {
                        MBMoney(amount: f.cash, currency: cur, role: .rowFigure)
                    }
                }
            }
            Text("Customers beyond what the team can serve leave faster. Support staff serve far more than builders; hire one under Team.")
                .mbText(.caption, color: MB.inkFaint).fixedSize(horizontal: false, vertical: true)
            if launched {
                Button("Set this price") { decide(price, weekly) }.buttonStyle(MBPrimaryButtonStyle(size: .large))
            } else {
                MBHoldButton(title: "Hold to launch at \(cur.tidyDisplay(price))", doneTitle: "Launched", tone: .gold, identifier: "startups-launch-go") { decide(price, weekly) }
            }
        }
        .mbSheetTitle(launched ? "Change the price" : "Launch")
        .onAppear { priceStepDouble = Double(Self.nearestStep(current: f.price, base: base)) }
        .task(id: step) {
            try? await Task.sleep(for: .milliseconds(150))
            guard !Task.isCancelled else { return }
            funnel = engine.startupLaunchPreview(startupID: f.id, price: price)
        }
    }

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
        case .ok?:
            store.post(MBEvent(id: "startup-launched-\(f.id)", level: .moment, family: .dealSigned, title: "Launched", text: "\(f.name) is on sale. Sales start next week.", amount: price,
                               currencyCode: engine.homeCurrency.country.currencyCode, companyID: f.id, face: nil,
                               crest: EmpireArt.trade(StartupBrowseSection.tradeKey(f.sectorName, engine)), layout: .contract, seal: "Launched",
                               painting: "moment.launch", feel: .sealThud, sound: .stamp, link: nil, choices: [], messageID: nil))
            dismiss()
        case .notReady?: store.show("The product is not finished yet.", tone: "warn")
        default: store.show("That price does not work.", tone: "warn")
        }
    }
}
