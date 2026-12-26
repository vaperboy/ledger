import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

private struct MarketingLoad: Equatable {
    var currency: Currency
    var companyName: String
    var week: Int
    var campaign: Agencies.Campaign?
    var running: [Row]
    var budgets: [Double]
    var weekRevenue: Double
    var logoID: String
    var tradeID: String
    var daysToNumbers: Int
    var backdropID: String

    struct Row: Equatable, Identifiable {
        var id: String
        var name: String
        var note: String
        var weekly: Double
        var byManager: Bool
    }

    static func make(_ e: GameEngine, companyID: Int) -> MarketingLoad? {
        guard let co = e.state.company(companyID) else { return nil }
        return MarketingLoad(currency: e.currency(for: co), companyName: co.name, week: e.state.week, campaign: e.agencyCampaign(companyID: companyID),
                             running: e.runningMarketing(companyID: companyID).map { Row(id: $0.channel.id, name: $0.channel.name, note: $0.channel.note, weekly: $0.weekly, byManager: Marketing.startedByManager(co, channel: $0.channel.id)) },
                             budgets: e.agencyBudgets(companyID: companyID),
                             weekRevenue: max(co.lastWeekRevenue, (co.activityHistory.last?.revenue ?? 0) / 4.33),
                             logoID: e.companyLogoID(companyID: companyID),
                             tradeID: co.type, daysToNumbers: e.daysToMarketingResults(companyID: companyID),
                             backdropID: e.companyBackdrop(companyID: companyID))
    }
}

struct MarketingPage: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(GameStore.self) var store
    let companyID: Int
    @State private var pending: PendingAction?
    @State private var goal: Agencies.Goal = .newCustomers
    @State private var crowd: Agencies.Crowd = .everyone
    @State private var budgetStep = 1
    @State private var offers: [Agencies.Offer]?
    @State private var shown: Int?
    @State private var asking = false
    @State private var open: String?
    @State private var offering = false

    static func showsTotal(rows: Int) -> Bool { rows > 0 }

    static func rowLine(amount: String, note: String, byManager: Bool) -> String {
        "\(amount) a week. \(note)" + (byManager ? " Started by your manager." : "")
    }

    private func face(_ m: MarketingLoad) -> CampaignFace {
        CampaignFace(name: m.companyName, tradeID: m.tradeID, logoID: m.logoID)
    }

    var body: some View {
        if let m = store.memo("marketing-agencies-\(companyID)", { (e: GameEngine) -> MarketingLoad? in MarketingLoad.make(e, companyID: companyID) }) ?? nil {
            MBScroll {
                VStack(alignment: .leading, spacing: MB.Space.xl) {
                    content(m)
                    if m.tradeID == Agencies.trade && offers == nil { offerRow }
                }
                .frame(maxWidth: .infinity, alignment: .topLeading)
                .padding(.bottom, MB.Space.xl)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) { bar(m) }
            .mbScreen(title: offers == nil ? "Marketing" : "Three ideas", subtitle: m.companyName)
            .mbBack(offers == nil ? nil : { backToRequest() })
            .swipeBackEnabled(canStep: { offers != nil }, step: { backToRequest() })
            .mbConfirm($pending)
            .navigationDestination(isPresented: $offering) {
                AgencyOfferPage(companyID: companyID).modifier(CompanyColours(companyID: companyID))
            }
            .modifier(CompanyColours(companyID: companyID))
        } else {
            MBEmptyState(drawing: .emptyCompanyGone, title: "This company no longer exists.", actionTitle: "Back", action: { dismiss() })
                .frame(maxWidth: .infinity, minHeight: 360)
                .padding(.top, MB.Space.xxl)
                .accessibilityIdentifier("empty-companyGone")
                .mbScreen(title: "Marketing")
        }
    }

    private var offerRow: some View {
        Button { MBHaptics.play(.tick); offering = true } label: {
            MBRow(title: "Your ad offer", subtitle: "What other players can book from you", chevron: true,
                  leading: { MBIconView(.handshake, size: MB.Icon.m, color: MB.brass) },
                  trailing: { EmptyView() })
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityIdentifier("marketing-own-offer")
    }

    private func active(_ m: MarketingLoad) -> Agencies.Campaign? {
        m.campaign.flatMap { (c: Agencies.Campaign) -> Agencies.Campaign? in c.done ? nil : c }
    }

    private func briefing(_ m: MarketingLoad) -> Bool {
        offers == nil && active(m) == nil && (m.campaign == nil || asking)
    }

    @ViewBuilder private func content(_ m: MarketingLoad) -> some View {
        if let offers {
            offerPage(offers, m)
        } else if let c = active(m) {
            let own: [MarketingLoad.Row] = m.running.filter { c.channels.contains($0.id) }
            CampaignRunning(campaign: c, week: m.week, currency: m.currency, face: face(m), backdropID: m.backdropID, channels: own.map(\.name),
                            weekly: own.reduce(0) { $0 + $1.weekly }, daysToNumbers: m.daysToNumbers,
                            onExtend: { extend(c, m) }, onStop: { stop(c) })
                .coachAnchor(.marketingRunning)
            others(m.running.filter { !c.channels.contains($0.id) }, m, title: "Also running")
        } else if let c = m.campaign, !asking {
            CampaignResult(campaign: c, week: m.week, currency: m.currency, face: face(m), backdropID: m.backdropID, onRate: { stars in rate(stars, c) }) {
                goal = c.goal
                crowd = c.crowd
                asking = true
            }
            .coachAnchor(.marketingRunning)
            others(m.running, m, title: "Running now")
        } else {
            wish(m)
            others(m.running, m, title: "Running now")
                .coachAnchor(.marketingRunning, enabled: !m.running.isEmpty)
        }
    }

    @ViewBuilder private func bar(_ m: MarketingLoad) -> some View {
        if let offers, let o = offers.first(where: { $0.id == shown }) ?? offers.first {
            HStack(spacing: MB.Space.s) {
                Button("Change my wish") { MBHaptics.play(.tick); backToRequest() }
                    .buttonStyle(MBSecondaryButtonStyle(size: .large))
                    .accessibilityIdentifier("marketing-back")
                Button("Go with this one") { choose(o, m) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .coachAnchor(.marketingChoose)
                    .accessibilityIdentifier("marketing-offer-\(o.id)")
            }
            .padding(.horizontal, MB.Space.page)
            .padding(.vertical, MB.Space.s)
            .frame(maxWidth: .infinity)
        } else if briefing(m) {
            let budgets: [Double] = m.budgets
            Button("Ask agencies for ideas") { ask(budgets[min(budgetStep, max(0, budgets.count - 1))]) }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .disabled(budgets.isEmpty)
                .coachAnchor(.marketingAsk, enabled: !budgets.isEmpty)
                .accessibilityIdentifier("marketing-ask")
                .padding(.horizontal, MB.Space.page)
                .padding(.vertical, MB.Space.s)
                .frame(maxWidth: .infinity)
        }
    }

    private enum Blank: String {
        case goal = "marketing-goal", crowd = "marketing-crowd", budget = "marketing-budget"
    }

    private func wish(_ m: MarketingLoad) -> some View {
        let budgets: [Double] = m.budgets
        let step: Int = min(budgetStep, max(0, budgets.count - 1))
        let money: String = budgets.isEmpty ? "" : m.currency.amount(budgets[step])
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            line("I want") { blank(.goal, goal.words) }
            line("from") { blank(.crowd, crowd.words) }
            line("for") { Text(m.companyName).mbText(.momentTitle).fixedSize(horizontal: false, vertical: true).frame(minHeight: MB.Space.touch) }
            if !budgets.isEmpty { line("and spend at most") { blank(.budget, money) } }
            switch open.flatMap(Blank.init(rawValue:)) {
            case .goal?: choices(.goal, Agencies.Goal.allCases.map(\.words), chosen: goal.words) { i in goal = Agencies.Goal.allCases[i] }
            case .crowd?: choices(.crowd, Agencies.Crowd.allCases.map(\.words), chosen: crowd.words) { i in crowd = Agencies.Crowd.allCases[i] }
            case .budget?: choices(.budget, budgets.map { m.currency.amount($0) }, chosen: money) { i in budgetStep = i }
            case nil: EmptyView()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func line<Value: View>(_ lead: String, @ViewBuilder value: () -> Value) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(lead).mbText(.body, color: MB.inkSoft)
            value()
        }
    }

    private func blank(_ id: Blank, _ value: String) -> some View {
        Button {
            MBHaptics.play(.tick)
            withAnimation(MBMotion.enter) { open = open == id.rawValue ? nil : id.rawValue }
        } label: {
            Text(value).mbText(.momentTitle, color: MB.brass).underline()
                .lineLimit(2)
                .minimumScaleFactor(0.6)
                .frame(minHeight: MB.Space.touch)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Change")
        .accessibilityIdentifier(id.rawValue)
    }

    private func choices(_ id: Blank, _ all: [String], chosen: String, pick: @escaping (Int) -> Void) -> some View {
        WrapRow(spacing: MB.Space.s) {
            ForEach(all.indices, id: \.self) { (i: Int) in
                MBChip(title: all[i], isSelected: all[i] == chosen) {
                    pick(i)
                    withAnimation(MBMotion.enter) { open = nil }
                }
                .accessibilityIdentifier("\(id.rawValue)-\(i)")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func backToRequest() {
        offers = nil
        asking = true
    }

    private func ask(_ budget: Double) {
        MBHaptics.play(.tick)
        guard let e = store.engine else { return }
        let brief = Agencies.Brief(goal: goal, crowd: crowd, budget: budget)
        let found = e.agencyOffers(companyID: companyID, brief: brief)
        if found.isEmpty {
            store.show("The brand you trade under does not allow adverts of your own.", tone: "warn")
            return
        }
        shown = found.first?.id
        withAnimation(MBMotion.enter) { offers = found }
        askPlayers(brief, found)
    }

    private func askPlayers(_ brief: Agencies.Brief, _ shop: [Agencies.Offer]) {
        let id: Int = companyID
        guard let name: String = store.engine?.state.company(id)?.name else { return }
        Task {
            let bids: [Agencies.Bid] = await PlayerMarketGateway.shared.agencyBids(companyID: id, companyName: name, brief: brief)
            guard !bids.isEmpty, offers == shop, let e = store.engine else { return }
            let players: [Agencies.Offer] = bids.compactMap { e.agencyOffer(companyID: id, brief: brief, bid: $0, slot: 0) }
            let all: [Agencies.Offer] = Agencies.filled(shop: shop, players: players)
            withAnimation(MBMotion.enter) {
                offers = all
                shown = all.first?.id
            }
        }
    }

    private func offerPage(_ found: [Agencies.Offer], _ m: MarketingLoad) -> some View {
        let o: Agencies.Offer? = found.first(where: { $0.id == shown }) ?? found.first
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: MB.Space.m) {
                    ForEach(found) { (o: Agencies.Offer) in
                        CampaignPoster(headline: o.headline, face: face(m), colour: o.colour, height: 300)
                            .containerRelativeFrame(.horizontal) { w, _ in w * 0.82 }
                            .id(o.id)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.viewAligned)
            .scrollPosition(id: $shown)
            .scrollIndicators(.hidden)
            HStack(spacing: MB.Space.xs) {
                ForEach(found) { (f: Agencies.Offer) in
                    Circle().fill(f.id == o?.id ? MB.brass : MB.well).frame(width: MB.Space.s, height: MB.Space.s)
                }
            }
            .frame(maxWidth: .infinity)
            .accessibilityHidden(true)
            Text("Which ad do you like?").mbText(.cardTitle)
            if let o { offerWords(o, m) }
        }
    }

    private func offerWords(_ o: Agencies.Offer, _ m: MarketingLoad) -> some View {
        let places: [String] = o.channels.keys.sorted().compactMap { store.engine?.marketing.channels[$0]?.name }
        let names: String = places.joined(separator: " and ")
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            MBRow(title: o.agency, subtitle: o.person, leading: {
                MBPortrait(face: nil, name: o.agency, mood: nil, size: .m, label: o.agency, ring: .none)
            })
            HStack(alignment: .top, spacing: MB.Space.m) {
                fact(m.currency.amount(o.price), "for \(o.weeks.weeksText)")
                fact(places.first ?? names, places.count > 1 ? "and " + places.dropFirst().joined(separator: " and ").lowercased() : "where people see it")
                fact(Self.boldness(o.nerve).word, Self.boldness(o.nerve).line, tone: o.nerve == .risky ? MB.caution : MB.ink)
            }
        }
    }

    static func boldness(_ nerve: Agencies.Nerve) -> (word: String, line: String) {
        switch nerve {
        case .safe: return ("Safe", "little can go wrong")
        case .mixed: return ("Mixed", "could go either way")
        case .risky: return ("Bold", "can fly or flop")
        }
    }

    private func fact(_ value: String, _ label: String, tone: Color = MB.ink) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(value).mbText(.rowFigure, color: tone).lineLimit(2).minimumScaleFactor(0.7)
            Text(label).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func others(_ rows: [MarketingLoad.Row], _ m: MarketingLoad, title: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if !rows.isEmpty {
                HStack(alignment: .firstTextBaseline) {
                    Text(title).mbText(.cardTitle)
                    Spacer(minLength: MB.Space.s)
                    if Self.showsTotal(rows: rows.count) {
                        Text("\(m.currency.amount(rows.reduce(0) { $0 + $1.weekly })) a week").mbText(.caption, color: MB.inkSoft)
                    }
                }
                ForEach(rows) { (r: MarketingLoad.Row) in
                    HStack(spacing: MB.Space.s) {
                        VStack(alignment: .leading, spacing: MB.Space.xxs) {
                            Text(r.name).mbText(.name)
                            Text(Self.rowLine(amount: m.currency.amount(r.weekly), note: r.note, byManager: r.byManager)).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: MB.Space.s)
                        Button("Stop") { askStop(r) }
                            .buttonStyle(MBQuietButtonStyle(role: .cancel))
                            .accessibilityLabel("Stop " + r.name)
                            .accessibilityIdentifier("marketing-stop-" + r.id)
                    }
                    .frame(minHeight: MB.Space.touch)
                    .padding(.vertical, MB.Space.xs)
                    MBHairline()
                }
            }
        }
    }

    private func choose(_ o: Agencies.Offer, _ m: MarketingLoad) {
        let brief = Agencies.Brief(goal: goal, crowd: crowd, budget: m.budgets[min(budgetStep, max(0, m.budgets.count - 1))])
        let weekly: Double = o.channels.values.reduce(0, +)
        if o.orderID != nil {
            pending = PendingAction(title: "Pay \(m.currency.amount(o.price)) now?", message: "\(o.agency) is paid from the company account.",
                                    button: "Pay it", alwaysAsk: true, tone: .warning, icon: "megaphone") { launch(o, brief) }
            return
        }
        guard m.weekRevenue > 0, weekly > m.weekRevenue * 0.25 else { launch(o, brief); return }
        pending = PendingAction(title: "Spend \(m.currency.amount(weekly)) a week on this?",
                                message: "\(m.currency.amount(o.price)) over \(o.weeks.weeksText), from the company account.",
                                button: "Spend it", alwaysAsk: true, tone: .warning, icon: "megaphone") { launch(o, brief) }
    }

    private func launch(_ o: Agencies.Offer, _ brief: Agencies.Brief) {
        guard let order = o.orderID else { start(o, brief); return }
        guard var trial = store.engine else { return }
        if case .refused(let why) = trial.launchCampaign(companyID: companyID, brief: brief, offer: o) {
            MBHaptics.play(.refuse)
            store.show(why, tone: "warn")
            return
        }
        Task {
            if let why = await PlayerMarketGateway.shared.acceptAgencyBid(store: store, orderID: order) {
                MBHaptics.play(.refuse)
                store.show(why, tone: "warn")
                return
            }
            start(o, brief)
        }
    }

    private func start(_ o: Agencies.Offer, _ brief: Agencies.Brief) {
        let id: Int = companyID
        let res = store.act { $0.launchCampaign(companyID: id, brief: brief, offer: o) }
        if case .refused(let why)? = res {
            MBHaptics.play(.refuse)
            store.show(why, tone: "warn")
            return
        }
        guard res != nil else { return }
        offers = nil
        asking = false
        store.show("\(o.agency) is running your campaign.")
    }

    private func extend(_ c: Agencies.Campaign, _ m: MarketingLoad) {
        let id: Int = companyID
        if store.act({ (e: inout GameEngine) -> Bool in e.extendCampaign(companyID: id) }) == true { store.show("One more week booked.") }
    }

    private func stop(_ c: Agencies.Campaign) {
        pending = PendingAction(title: "Stop this campaign?", message: "Nothing more is spent. What you learned stays here.",
                                button: "Stop it", destructive: true, tone: .warning, icon: "megaphone") {
            let id: Int = companyID
            store.act { $0.stopCampaign(companyID: id) }
            store.show("The campaign is stopped.")
        }
    }

    private func rate(_ stars: Int, _ c: Agencies.Campaign) {
        guard let order: String = c.orderID else { keepRating(stars); return }
        Task {
            guard await reachedAgency(order, stars) else {
                MBHaptics.play(.refuse)
                store.show("The rating did not reach the agency. Try again.", tone: "warn")
                return
            }
            keepRating(stars)
        }
    }

    private func reachedAgency(_ order: String, _ stars: Int) async -> Bool {
        guard let service = ServerWorldStore.shared.service else { return false }
        do {
            try await service.rateAgency(orderID: order, stars: stars)
            return true
        } catch OnlineError.rejected {
            return true
        } catch {
            return false
        }
    }

    private func keepRating(_ stars: Int) {
        let id: Int = companyID
        if store.act({ (e: inout GameEngine) -> Bool in e.rateCampaign(companyID: id, stars: stars) }) == true { store.saved("agency rated") }
    }

    private func askStop(_ r: MarketingLoad.Row) {
        guard let q = store.engine?.channelStopQuestion(companyID: companyID, channel: r.id) else {
            stopChannel(r)
            return
        }
        MBHaptics.play(.tick)
        pending = PendingAction(title: q.title, message: q.message, button: "Stop it", alwaysAsk: true, tone: .warning, icon: "megaphone") { stopChannel(r) }
    }

    private func stopChannel(_ r: MarketingLoad.Row) {
        let id: Int = companyID
        let channel: String = r.id
        let res = store.act { $0.setCampaign(companyID: id, channel: channel, weeklyBudget: 0, weeks: nil) }
        if case .refused(let why)? = res {
            MBHaptics.play(.refuse)
            store.show(why.prefix(1).uppercased() + why.dropFirst(), tone: "warn")
            return
        }
        if res != nil { store.show(r.name + " stopped") }
    }
}
