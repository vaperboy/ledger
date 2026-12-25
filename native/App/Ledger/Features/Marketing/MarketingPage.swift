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
    var art: MBArtKey
    var tradeID: String
    var daysToNumbers: Int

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
                             art: TradeArt.crest(logoID: e.companyLogoID(companyID: companyID), tradeID: co.type),
                             tradeID: co.type, daysToNumbers: e.daysToMarketingResults(companyID: companyID))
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

    static func showsTotal(rows: Int) -> Bool { rows > 1 }

    static func rowLine(amount: String, note: String, byManager: Bool) -> String {
        "\(amount) a week. \(note)" + (byManager ? " Started by your manager." : "")
    }

    var body: some View {
        if let m = store.memo("marketing-agencies-\(companyID)", { (e: GameEngine) -> MarketingLoad? in MarketingLoad.make(e, companyID: companyID) }) ?? nil {
            MBScroll {
                VStack(alignment: .leading, spacing: MB.Space.xl) {
                    content(m)
                }
                .frame(maxWidth: .infinity, alignment: .topLeading)
                .padding(.bottom, MB.Space.xl)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) { bar(m) }
            .mbScreen(title: "Marketing", subtitle: m.companyName)
            .mbBack(offers == nil ? nil : { backToRequest() })
            .swipeBackEnabled(canStep: { offers != nil }, step: { backToRequest() })
            .mbConfirm($pending)
            .modifier(CompanyColours(companyID: companyID))
        } else {
            MBEmptyState(drawing: .emptyCompanyGone, title: "This company no longer exists.", actionTitle: "Back", action: { dismiss() })
                .frame(maxWidth: .infinity, minHeight: 360)
                .padding(.top, MB.Space.xxl)
                .accessibilityIdentifier("empty-companyGone")
                .mbScreen(title: "Marketing")
        }
    }

    private func briefing(_ m: MarketingLoad) -> Bool {
        offers == nil && !(m.campaign.map { !$0.done } ?? false) && m.running.isEmpty && (m.campaign == nil || asking)
    }

    @ViewBuilder private func content(_ m: MarketingLoad) -> some View {
        if let offers {
            offerPage(offers, m)
        } else if let c = m.campaign, !c.done {
            let own: [MarketingLoad.Row] = m.running.filter { c.channels.contains($0.id) }
            street(m)
            CampaignRunning(campaign: c, week: m.week, currency: m.currency, channels: own.map(\.name),
                            weekly: own.reduce(0) { $0 + $1.weekly }, daysToNumbers: m.daysToNumbers,
                            onExtend: { extend(c, m) }, onStop: { stop(c) })
                .coachAnchor(.marketingRunning)
            others(m.running.filter { !c.channels.contains($0.id) }, m, title: "Also running", role: .cardTitle)
        } else if !m.running.isEmpty {
            street(m)
            others(m.running, m, title: "Your ads are running", role: .pageTitle)
                .coachAnchor(.marketingRunning)
        } else {
            if let c = m.campaign, !asking {
                CampaignResult(campaign: c, week: m.week, currency: m.currency, companyName: m.companyName, art: m.art, onRate: { stars in rate(stars, c) }) {
                    goal = c.goal
                    crowd = c.crowd
                    asking = true
                }
                .coachAnchor(.marketingRunning)
            } else {
                brief(m)
            }
        }
    }

    private func street(_ m: MarketingLoad) -> some View {
        CompanyTradeScene(tradeID: m.tradeID, fallback: .file("trade." + m.tradeID), height: 240)
    }

    @ViewBuilder private func bar(_ m: MarketingLoad) -> some View {
        if let offers, let o = offers.first(where: { $0.id == shown }) ?? offers.first {
            VStack(spacing: MB.Space.xs) {
                Button("Go with this one") { choose(o, m) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .coachAnchor(.marketingChoose)
                    .accessibilityIdentifier("marketing-offer-\(o.id)")
                Button("Change what you asked for") { MBHaptics.play(.tick); backToRequest() }
                    .buttonStyle(MBQuietButtonStyle(role: .cancel))
                    .accessibilityIdentifier("marketing-back")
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

    private func brief(_ m: MarketingLoad) -> some View {
        let budgets: [Double] = m.budgets
        let step: Int = min(budgetStep, max(0, budgets.count - 1))
        return VStack(alignment: .leading, spacing: MB.Space.xl) {
            phrase("I want", "marketing-goal", goal.words, Agencies.Goal.allCases.map(\.words)) { i in goal = Agencies.Goal.allCases[i] }
            phrase("from", "marketing-crowd", crowd.words, Agencies.Crowd.allCases.map(\.words)) { i in crowd = Agencies.Crowd.allCases[i] }
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text("for").mbText(.momentTitle, color: MB.inkSoft)
                Text(m.companyName).mbText(.pageTitle).fixedSize(horizontal: false, vertical: true)
            }
            if !budgets.isEmpty {
                phrase("and spend at most", "marketing-budget", m.currency.amount(budgets[step]), budgets.map { m.currency.amount($0) }) { i in budgetStep = i }
            }
        }
        .padding(.top, MB.Space.xxl)
    }

    private func phrase(_ lead: String, _ id: String, _ value: String, _ choices: [String], pick: @escaping (Int) -> Void) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(lead).mbText(.momentTitle, color: MB.inkSoft)
            Button { MBHaptics.play(.tick); withAnimation(MBMotion.enter) { open = open == id ? nil : id } } label: {
                Text(value).mbText(.pageTitle, color: MB.brass).underline()
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.leading)
                    .frame(minHeight: MB.Space.touch, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Change")
            .accessibilityIdentifier(id)
            if open == id {
                WrapRow(spacing: MB.Space.s) {
                    ForEach(choices.indices, id: \.self) { (i: Int) in
                        MBChip(title: choices[i], isSelected: choices[i] == value) {
                            pick(i)
                            withAnimation(MBMotion.enter) { open = nil }
                        }
                        .accessibilityIdentifier("\(id)-\(i)")
                    }
                }
            }
        }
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
            store.show("Your franchise brand does not allow adverts of your own.", tone: "warn")
            return
        }
        shown = found.first?.id
        withAnimation(MBMotion.enter) { offers = found }
        askPlayers(brief, found)
    }

    private func askPlayers(_ brief: Agencies.Brief, _ found: [Agencies.Offer]) {
        let id: Int = companyID
        guard let name: String = store.engine?.state.company(id)?.name else { return }
        Task {
            let bids: [Agencies.Bid] = await PlayerMarketGateway.shared.agencyBids(companyID: id, companyName: name, brief: brief)
            guard !bids.isEmpty, offers == found, let e = store.engine else { return }
            var answers: [Agencies.Offer] = found
            for bid in bids {
                guard let i = answers.firstIndex(where: { $0.nerve == bid.nerve && $0.ownCompanyID == nil && $0.orderID == nil }),
                      let offer = e.agencyOffer(companyID: id, brief: brief, bid: bid, slot: answers[i].id) else { continue }
                answers[i] = offer
            }
            withAnimation(MBMotion.enter) { offers = answers }
        }
    }

    private func offerPage(_ found: [Agencies.Offer], _ m: MarketingLoad) -> some View {
        let o: Agencies.Offer? = found.first(where: { $0.id == shown }) ?? found.first
        return VStack(alignment: .leading, spacing: MB.Space.l) {
            Text("Three ideas for you").mbText(.pageTitle).fixedSize(horizontal: false, vertical: true)
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: MB.Space.m) {
                    ForEach(found) { (o: Agencies.Offer) in
                        CampaignPoster(headline: o.headline, name: m.companyName, colour: o.colour, art: m.art, height: 300)
                            .containerRelativeFrame(.horizontal) { w, _ in w * 0.82 }
                            .id(o.id)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.viewAligned)
            .scrollPosition(id: $shown)
            .scrollIndicators(.hidden)
            if let o { offerWords(o, m) }
        }
    }

    private func offerWords(_ o: Agencies.Offer, _ m: MarketingLoad) -> some View {
        let names: String = o.channels.keys.sorted().compactMap { store.engine?.marketing.channels[$0]?.name }.joined(separator: " and ")
        return VStack(alignment: .leading, spacing: MB.Space.xs) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                    Text(o.agency).mbText(.cardTitle)
                    Spacer(minLength: MB.Space.s)
                    Text(m.currency.amount(o.price)).mbText(.cardTitle)
                }
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(o.agency).mbText(.cardTitle)
                    Text(m.currency.amount(o.price)).mbText(.cardTitle)
                }
            }
            Text("\(o.person), over \(o.weeks.weeksText)").mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            Text(names).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            Text(o.nerve.hint).mbText(.body, color: o.nerve == .risky ? MB.caution : MB.ink).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    private func others(_ rows: [MarketingLoad.Row], _ m: MarketingLoad, title: String, role: MBTextRole) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if !rows.isEmpty {
                Text(title).mbText(role).fixedSize(horizontal: false, vertical: true)
                if Self.showsTotal(rows: rows.count) {
                    Text("\(m.currency.amount(rows.reduce(0) { $0 + $1.weekly })) a week in all").mbText(.caption, color: MB.inkSoft)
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
