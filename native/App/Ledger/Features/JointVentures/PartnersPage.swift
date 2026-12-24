import SwiftUI
import GameCore
import Countries
import Businesses
import Events
import Simulation

struct PartnersSummary: ScreenSummary {
    struct Shared: Equatable, Sendable, Identifiable {
        var id: Int
        var name: String
        var tradeID: String
        var trade: String
        var premisesKind: String?
        var squareMetres: Double
        var friends: [String]
        var invited: [String]
        var myPercent: Double
        var value: Double
        var monthProfit: Double
        var waitingVotes: Int
    }

    struct Choice: Equatable, Sendable, Identifiable {
        var id: Int
        var name: String
        var trade: String
    }

    var shared: [Shared]
    var canInvite: [Choice]

    static func make(_ e: GameEngine) -> PartnersSummary {
        var shared: [Shared] = []
        var canInvite: [Choice] = []
        for co in e.state.companies where co.status.isLive {
            let stakes: [JointVenture.Stake] = e.jvStakes(companyID: co.id)
            let state: JointVenture.State? = e.jointVenture(companyID: co.id)
            let friends: [String] = stakes.filter { (s: JointVenture.Stake) -> Bool in !s.isYou }.map { (s: JointVenture.Stake) -> String in s.name }
            let invited: [String] = (state?.invites ?? []).filter { (i: JointVenture.Invite) -> Bool in i.status == "sent" }.map { (i: JointVenture.Invite) -> String in i.name }
            let trade: String = e.data.catalog[co.type]?.name ?? ""
            if e.jvCanStart(companyID: co.id) && friends.count + invited.count < JVRules.maxPartners {
                canInvite.append(Choice(id: co.id, name: co.name, trade: trade))
            }
            if friends.isEmpty && invited.isEmpty { continue }
            let premises = e.state.premises(of: co)
            let info = e.tradeInfo(companyID: co.id)
            let waiting: Int = (state?.meetings ?? []).filter { (m: JointVenture.Meeting) -> Bool in
                JVClock.votingOpen(m, week: e.state.week) && m.items.contains { $0.votes[JointVenture.Member.me] == nil }
            }.count
            shared.append(Shared(id: co.id, name: co.name, tradeID: co.type, trade: trade,
                                 premisesKind: premises.kind ?? info?.premisesKind,
                                 squareMetres: premises.squareMetres > 0 ? premises.squareMetres : (info?.premisesM2 ?? 0),
                                 friends: friends, invited: invited,
                                 myPercent: stakes.first { (s: JointVenture.Stake) -> Bool in s.isYou }?.pct ?? 100,
                                 value: Valuation.companyValue(co, state: e.state, trades: e.data.catalog),
                                 monthProfit: e.businessResults(companyID: co.id)?.month.estimatedProfit ?? 0,
                                 waitingVotes: waiting))
        }
        shared.sort { (a: Shared, b: Shared) -> Bool in (a.friends.isEmpty ? 1 : 0, a.id) < (b.friends.isEmpty ? 1 : 0, b.id) }
        return PartnersSummary(shared: shared, canInvite: canInvite)
    }

    static func headline(friends: Int, thing: String) -> String {
        if friends <= 0 { return "No partners yet" }
        let words: [String] = ["One", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight", "Nine"]
        let count: String = friends <= words.count ? words[friends - 1] : "\(friends)"
        return "\(count) \(friends == 1 ? "friend" : "friends"), one \(thing.isEmpty ? "company" : thing.lowercased())"
    }
}

private enum PartnersRoute: Hashable {
    case detail(PartnerSheet)
    case company(Int)
    case meetings(Int)
    case pick
    case invite(Int)
    case friends
}

struct PartnersPage: View {
    @Environment(GameStore.self) var store
    @Environment(OnlineSession.self) private var online
    @Environment(\.dynamicTypeSize) private var type
    @ObservedObject private var model = PartnerSharesModel.shared
    @State private var route: PartnersRoute?
    @State private var rulesOpen = false
    @State private var syncedRevision = -1

    private struct Feature {
        var picture: MBArtKey
        var headline: String
        var name: String
        var line: String
        var people: [String]
        var figures: [MBFigureItem]
        var target: PartnersRoute
    }

    private struct Ask: Identifiable {
        var id: String
        var icon: MBIcon
        var title: String
        var subtitle: String
        var button: String
        var identifier: String
        var route: PartnersRoute
    }

    var body: some View {
        MBTaskPage(title: "Partners", subtitle: store.engine?.groupName ?? "") {
            if let e = store.engine, let sum = store.summary("partners", { (g: GameEngine) -> PartnersSummary in PartnersSummary.make(g) }) {
                page(e, sum)
                    .mbSheetFooter { start(sum) }
            }
        }
        .navigationDestination(item: $route) { (r: PartnersRoute) in destination(r) }
        .mbSheet(isPresented: $rulesOpen, title: "How partners work", detent: .card) {
            Text(PartnersPage.rules)
                .mbText(.body, color: MB.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
        }
        .task(id: store.revision) {
            guard syncedRevision != store.revision else { return }
            syncedRevision = store.revision
            JointVentureCoordinator.shared.attach(online.service)
            await JointVentureCoordinator.shared.sync(store)
            await model.refresh(online)
        }
    }

    static var rules: String {
        "A proposal passes only with yes votes from more than half of all shares; an owner who does not vote abstains. The dividend policy, group rules, payouts and a sale all go to the board. A new partner cannot sell or leave for \(JVRules.lockUpWeeks) weeks; after that you can offer to buy their shares, and they accept or decline."
    }

    private func page(_ e: GameEngine, _ sum: PartnersSummary) -> some View {
        let feature: Feature? = featured(e, sum)
        let list: [Ask] = asks(e, sum, skipping: feature?.target)
        return VStack(alignment: .leading, spacing: MB.Space.l) {
            MBArt(feature?.picture ?? TradeArt.hero(tradeID: "", premisesKind: "industrial", squareMetres: 500, companyID: 0))
                .frame(height: type.isAccessibilitySize ? 220 : 380)
                .frame(maxWidth: .infinity)
                .clipped()
                .mask(LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.7), .init(color: .clear, location: 1)],
                                     startPoint: .top, endPoint: .bottom))
                .padding(.horizontal, -MB.Space.page)
                .accessibilityHidden(true)
            Text(feature?.headline ?? PartnersSummary.headline(friends: 0, thing: ""))
                .mbText(.storyTitle)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            if let feature {
                featureBlock(feature)
            } else {
                Text("Share a company with a friend: you share the cost, the profit and the votes.")
                    .mbText(.body, color: MB.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("empty-partners")
            }
            if !list.isEmpty {
                MBRowStack {
                    ForEach(list) { (a: Ask) in askRow(a) }
                }
            }
            if model.loadFailed {
                VStack(alignment: .leading, spacing: MB.Space.s) {
                    Text("Some of this could not be refreshed. It will try again by itself.").mbText(.caption, color: MB.inkFaint)
                    Button("Try again") { Task { await model.refresh(online) } }
                        .buttonStyle(MBQuietButtonStyle())
                }
            }
            Button("How partners work") { MBHaptics.play(.tick); rulesOpen = true }
                .buttonStyle(MBQuietButtonStyle())
                .accessibilityIdentifier("partners-how")
        }
    }

    private func featureBlock(_ f: Feature) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            Button { MBHaptics.play(.tick); route = f.target } label: {
                HStack(spacing: MB.Space.m) {
                    if !type.isAccessibilitySize {
                        HStack(spacing: -MB.Space.m) {
                            ForEach(Array(f.people.prefix(3).enumerated()), id: \.offset) { (p: (offset: Int, element: String)) in
                                MBPortrait(face: nil, name: p.element, mood: nil, size: .m, label: p.element, ring: .none)
                            }
                        }
                    }
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text(f.name).mbText(.name)
                        Text(f.line).mbText(.body, color: MB.inkSoft)
                    }
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: MB.Space.s)
                    MBIconView(.chevron, size: 14, color: MB.inkSoft)
                }
                .frame(minHeight: MB.Space.touch)
                .contentShape(Rectangle())
            }
            .buttonStyle(MBPressStyle())
            .accessibilityIdentifier("partner-featured")
            MBFigureGrid(items: f.figures)
        }
    }

    private func askRow(_ a: Ask) -> some View {
        MBRow(title: a.title, subtitle: a.subtitle,
              leading: { MBIconView(a.icon, size: 22, color: MB.brass) },
              trailing: {
                  Button(a.button) { MBHaptics.play(.tick); route = a.route }
                      .buttonStyle(MBPrimaryButtonStyle(size: .small))
                      .accessibilityIdentifier(a.identifier)
              })
    }

    private func weekday(_ d: Date) -> String { d.formatted(.dateTime.weekday(.wide)) }

    private func featured(_ e: GameEngine, _ sum: PartnersSummary) -> Feature? {
        let cur: Currency = e.homeCurrency
        if let c = sum.shared.first(where: { (s: PartnersSummary.Shared) -> Bool in !s.friends.isEmpty }) {
            return Feature(picture: TradeArt.hero(tradeID: c.tradeID, premisesKind: c.premisesKind, squareMetres: c.squareMetres, companyID: c.id),
                           headline: PartnersSummary.headline(friends: c.friends.count, thing: c.trade), name: c.name,
                           line: "You run it, you hold \(PartnerShareText.percent(c.myPercent))", people: ["You"] + c.friends,
                           figures: [MBFigureItem(label: "Worth", value: cur.amount(c.value)),
                                     MBFigureItem(label: "This month", value: cur.change(c.monthProfit, compact: true), tint: MB.change(c.monthProfit)),
                                     MBFigureItem(label: "Next meeting", value: weekday(e.jvNextMeeting()))],
                           target: .company(c.id))
        }
        guard let v = model.held.first else { return nil }
        let me: String? = online.accountID
        let pct: Double = v.partner(me)?.percent ?? 0
        let others: [String] = v.partners.filter { (p: VenturePartner) -> Bool in p.memberID != me }.map { (p: VenturePartner) -> String in p.name ?? "A partner" }
        var figures: [MBFigureItem] = [MBFigureItem(label: "Worth", value: PartnerShareText.money(v.value, v.currency)),
                                       MBFigureItem(label: "Your part", value: PartnerShareText.money(v.value * pct / 100, v.currency))]
        if let next = v.nextMeetingAt { figures.append(MBFigureItem(label: "Next meeting", value: weekday(next))) }
        return Feature(picture: TradeArt.hero(tradeID: "", premisesKind: "industrial", squareMetres: 500, companyID: 0),
                       headline: PartnersSummary.headline(friends: others.count, thing: ""), name: v.name,
                       line: "\(v.chairName ?? "A player") runs it, you hold \(PartnerShareText.percent(pct))", people: others + ["You"],
                       figures: figures, target: .detail(.holding(v.id)))
    }

    private func asks(_ e: GameEngine, _ sum: PartnersSummary, skipping shown: PartnersRoute?) -> [Ask] {
        var out: [Ask] = []
        let me: String? = online.accountID
        for b in model.buybacks.incoming {
            let selling: Bool = b.sellerID == me
            out.append(Ask(id: "b" + b.id, icon: .team,
                           title: selling ? "\(b.buyerName ?? "The owner") wants to buy your part" : "\(b.sellerName ?? "A partner") wants to sell their part",
                           subtitle: "\(b.companyName), \(PartnerShareText.money(b.price, b.currency)) · worth \(PartnerShareText.money(b.fair, b.currency)) · until \(JVClock.text(b.expiresAt))",
                           button: "Look", identifier: "partner-buyback", route: .detail(.buyback(b.id))))
        }
        for o in model.offers {
            out.append(Ask(id: "o" + o.id, icon: .handshake, title: "\(o.chairName ?? "A player") invites you",
                           subtitle: "\(o.companyName), \(PartnerShareText.percent(o.pct)) for \(PartnerShareText.money(o.price, o.currency)) · worth \(PartnerShareText.money(o.fair, o.currency)) · until \(JVClock.text(o.expiresAt))",
                           button: "Read", identifier: "partner-offer", route: .detail(.offer(o.id))))
        }
        for m in model.meetings {
            let name: String = model.venture(m.ventureID)?.name ?? "the company"
            let open: Bool = m.items.contains { (i: VentureMeetingItem) -> Bool in i.myVote == nil }
            out.append(Ask(id: "m" + m.id, icon: .calendar, title: m.planned ? "Board meeting of \(name)" : "Emergency vote at \(name)",
                           subtitle: "\(m.items.count == 1 ? "1 item" : "\(m.items.count) items") · \(PartnerShareText.countdown(to: m.deadline))",
                           button: open ? "Vote" : "Look", identifier: "partner-meeting", route: .detail(.meeting(m.id))))
        }
        for c in sum.shared {
            if c.waitingVotes > 0 {
                out.append(Ask(id: "w\(c.id)", icon: .calendar, title: "Board meeting of \(c.name)", subtitle: "\(c.waitingVotes) waiting for your vote",
                               button: "Vote", identifier: "jv-meetings", route: .meetings(c.id)))
            }
            if shown != .company(c.id) {
                let line: String = c.friends.isEmpty ? "Invited: \(c.invited.joined(separator: ", "))" : "You run it, you hold \(PartnerShareText.percent(c.myPercent))"
                out.append(Ask(id: "c\(c.id)", icon: .storefront, title: c.name, subtitle: line, button: "Open", identifier: "partner-company", route: .company(c.id)))
            }
        }
        for v in model.held where shown != .detail(.holding(v.id)) {
            out.append(Ask(id: "v" + v.id, icon: .team, title: v.name,
                           subtitle: "Run by \(v.chairName ?? "a player") · you hold \(PartnerShareText.percent(v.partner(me)?.percent ?? 0))",
                           button: "Open", identifier: "partner-holding", route: .detail(.holding(v.id))))
        }
        return out
    }

    @ViewBuilder private func start(_ sum: PartnersSummary) -> some View {
        if store.levelOpen(.jointVentures) {
            VStack(spacing: MB.Space.s) {
                if sum.canInvite.isEmpty {
                    Text("Open a company first, then invite a friend into it.").mbText(.caption, color: MB.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Button {
                    MBHaptics.play(.tick)
                    if sum.canInvite.count == 1, let only = sum.canInvite.first { route = .invite(only.id) } else { route = .pick }
                } label: { Text("Start one with a friend").frame(maxWidth: .infinity) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .disabled(sum.canInvite.isEmpty)
                    .accessibilityIdentifier("partners-start")
            }
        } else {
            LevelLockCard(feature: .jointVentures)
        }
    }

    private func findFriends() {
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(450))
            route = .friends
        }
    }

    @ViewBuilder private func destination(_ r: PartnersRoute) -> some View {
        switch r {
        case .detail(let s):
            PartnerDetailPage(sheet: s).environment(store).environment(online)
        case .company(let id):
            PartnerCompanyPage(companyID: id).environment(store).environment(online)
        case .meetings(let id):
            JointVentureMeetingsView(companyID: id)
        case .pick:
            PartnerPickPage().environment(store).environment(online)
        case .invite(let id):
            PartnerInvitePage(companyID: id, onFindFriends: { findFriends() }).environment(store).environment(online)
        case .friends:
            FriendsScreen().environment(store).environment(online)
        }
    }
}

private struct PartnerCompanyPage: View {
    @Environment(GameStore.self) var store
    var companyID: Int

    var body: some View {
        MBTaskPage(title: store.engine?.state.company(companyID)?.name ?? "Company", subtitle: "Partners") {
            if let e = store.engine, let co = e.state.company(companyID) {
                JointVenturePartnersCard(engine: e, company: co)
            }
        }
    }
}

struct PartnerInvitePage: View {
    var companyID: Int
    var onFindFriends: () -> Void

    var body: some View {
        MBTaskPage(title: "Invite a friend") {
            JVInviteSheet(companyID: companyID, onFindFriends: onFindFriends)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct PartnerPickPage: View {
    @Environment(GameStore.self) var store
    @Environment(OnlineSession.self) private var online
    @State private var picked: Int?
    @State private var friendsOpen = false

    var body: some View {
        MBTaskPage(title: "Which company?") {
            if let sum = store.summary("partners", { (g: GameEngine) -> PartnersSummary in PartnersSummary.make(g) }) {
                MBRowStack {
                    ForEach(sum.canInvite) { (c: PartnersSummary.Choice) in
                        Button { MBHaptics.play(.tick); picked = c.id } label: {
                            MBRow(title: c.name, subtitle: c.trade, chevron: true,
                                  leading: { MBIconView(.storefront, size: 22, color: MB.brass) })
                        }
                        .buttonStyle(MBPressStyle())
                        .accessibilityIdentifier("partner-pick-\(c.id)")
                    }
                }
            }
        }
        .navigationDestination(item: $picked) { (id: Int) in
            PartnerInvitePage(companyID: id, onFindFriends: { findFriends() }).environment(store).environment(online)
        }
        .navigationDestination(isPresented: $friendsOpen) { FriendsScreen().environment(store).environment(online) }
    }

    private func findFriends() {
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(450))
            friendsOpen = true
        }
    }
}
