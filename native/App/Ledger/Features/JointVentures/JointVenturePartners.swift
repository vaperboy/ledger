import SwiftUI
import GameCore
import Countries
import Events
import Businesses
import Simulation

private func jvFirstName(_ name: String) -> String {
    name.split(separator: " ").first.map(String.init) ?? name
}

struct JointVenturePartnersCard: View {
    @Environment(GameStore.self) var store
    @Environment(OnlineSession.self) private var online
    var engine: GameEngine
    var company: Company
    @State private var inviteOpen = false
    @State private var meetingsOpen = false
    @State private var rulesOpen = false
    @State private var buyTarget: BuyTarget?
    @State private var syncedRevision = -1

    private struct BuyTarget: Identifiable { var id: String }

    static func applies(_ co: Company, _ e: GameEngine) -> Bool { e.jvCanStart(companyID: co.id) }

    var body: some View {
        let st: JointVenture.State? = engine.jointVenture(companyID: company.id)
        let stakes: [JointVenture.Stake] = engine.jvStakes(companyID: company.id)
        let cur: Currency = engine.currency(for: company)
        let waiting: Int = st?.meetings.filter { JVClock.votingOpen($0, week: engine.state.week) && $0.items.contains { $0.votes[JointVenture.Member.me] == nil } }.count ?? 0
        let offers: [JointVenture.Buyback] = engine.jvBuyBackOffers(companyID: company.id)
        let sent: [JointVenture.Invite] = st?.invites.filter { $0.status == "sent" } ?? []
        let solo: Bool = stakes.count < 2 && sent.isEmpty
        let others: Double = engine.hasBoard(companyID: company.id) ? max(0, 100 - company.ownership) : 0
        VStack(alignment: .leading, spacing: MB.Space.m) {
            HStack(alignment: .center) {
                Text("Partners").mbText(.cardTitle)
                Spacer(minLength: MB.Space.s)
                MBRoundButton(icon: .info, label: "How partners work", size: 32) { rulesOpen = true }
            }
            if solo {
                VStack(alignment: .leading, spacing: MB.Space.s) {
                    Text(others > 0.5 ? "Others own \(Figures.percentPoints(others, decimals: 0)) of it and vote with you. Invite a friend to take a share." : "You own it alone. Invite a friend to take a share.").mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                    Button { MBHaptics.play(.tick); inviteOpen = true } label: { Text("Invite a friend").frame(maxWidth: .infinity) }
                        .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                        .accessibilityIdentifier("jv-invite-first")
                }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("empty-partners")
            } else {
                OwnershipBar(segments: stakes.map { (s: JointVenture.Stake) -> OwnershipBar.Segment in
                    OwnershipBar.Segment(id: s.id, label: s.isYou ? "You" : jvFirstName(s.name), percent: s.pct, isYou: s.isYou)
                })
                MBRowStack {
                    ForEach(stakes) { (s: JointVenture.Stake) in stakeRow(s, offer: offers.first { $0.memberID == s.id }, cur: cur) }
                    ForEach(sent) { (inv: JointVenture.Invite) in
                        MBRow(title: inv.name,
                              subtitle: "Offered \(Figures.percentPoints(inv.pct, decimals: 0)) for \(cur.amount(inv.price)) · " + inviteEnd(inv),
                              leading: { Circle().strokeBorder(MBPageInk(MB.hairStrong), style: StrokeStyle(lineWidth: 1.5, dash: [3, 3])).frame(width: 36, height: 36) },
                              trailing: { MBStatusPill(text: "Invited", state: .live) })
                            .subtitleClock(inv.mock ? .game : .real)
                    }
                    if let st { meetingsRow(st, waiting: waiting) }
                }
            }
            if !solo && stakes.count - 1 + sent.count < JVRules.maxPartners {
                Button { MBHaptics.play(.tick); inviteOpen = true } label: { Text("Invite a friend").frame(maxWidth: .infinity) }
                    .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                    .accessibilityIdentifier("jv-invite")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .navigationDestination(isPresented: $inviteOpen) {
            JVInvitePage(companyID: company.id).environment(store).environment(online)
        }
        .mbSheet(isPresented: $rulesOpen, title: "How partners work", detent: .card) {
            PartnerRulesText()
                .mbText(.body, color: MB.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
        }
        .navigationDestination(isPresented: $meetingsOpen) { JointVentureMeetingsView(companyID: company.id) }
        .task(id: store.revision) {
            guard syncedRevision != store.revision else { return }
            syncedRevision = store.revision
            JointVentureCoordinator.shared.attach(online.service)
            await JointVentureCoordinator.shared.sync(store)
        }
        .mbSheet(item: $buyTarget, title: { _ in "Offer for their shares" }, detent: .page) { (t: BuyTarget) in JVBuybackSheet(companyID: company.id, memberID: t.id).environment(store) }
    }

    private func inviteEnd(_ inv: JointVenture.Invite) -> String {
        if inv.mock { return "until \(GameCalendar.dateString(week: inv.expires))" }
        if let ends = inv.endsAt { return "until \(JVClock.text(Date(timeIntervalSince1970: ends)))" }
        return "open for \(RealTimeWords.days(JVRules.inviteRealDays))"
    }

    private func stakeRow(_ s: JointVenture.Stake, offer: JointVenture.Buyback?, cur: Currency) -> some View {
        let until: String = s.lockAt.map { (t: Double) -> String in JVClock.text(Date(timeIntervalSince1970: t)) } ?? GameCalendar.dateString(week: s.lockUntil)
        var subtitle: String = "\(s.roleTitle) · \(Figures.percentPoints(s.pct, decimals: 1))"
        if s.locked { subtitle += " · Locked until \(until)" }
        if let offer { subtitle += " · Your offer of \(cur.amount(offer.price)) is open until \(JVClock.text(Date(timeIntervalSince1970: offer.expiresAt)))" }
        let id: Int = company.id
        return partnerLink(s) {
            MBRow(title: s.isYou ? "\(s.name) (you)" : s.name, subtitle: subtitle,
                  leading: { MBPortrait(face: nil, name: s.name, mood: nil, size: .s, label: s.name, ring: .none) },
                  trailing: {
                      if let offer {
                          Button("Withdraw") {
                              MBHaptics.play(.tick)
                              Task { @MainActor in
                                  if let why = await JointVentureCoordinator.shared.withdraw(store, companyID: id, offer: offer) {
                                      store.show(why, tone: "warn")
                                  } else {
                                      store.show("Offer withdrawn. \(s.name) keeps their shares.")
                                  }
                              }
                          }
                          .buttonStyle(MBSecondaryButtonStyle(size: .small))
                          .accessibilityIdentifier("jv-buyback-withdraw")
                      } else if !s.isYou && !s.locked {
                          Button("Buy back") { askBuyOut(s) }
                              .buttonStyle(MBSecondaryButtonStyle(size: .small))
                              .accessibilityIdentifier("jv-buyback")
                      }
                  })
                .subtitleClock(offer != nil || (s.locked && s.lockAt != nil) ? .real : (s.locked ? .game : nil))
        }
    }

    @ViewBuilder private func partnerLink<C: View>(_ s: JointVenture.Stake, @ViewBuilder content: @escaping () -> C) -> some View {
        if !s.isYou, s.id.hasPrefix("p:"), !RankLooks.isComputer(String(s.id.dropFirst(2))) {
            NavigationLink { PlayerProfileView(playerID: String(s.id.dropFirst(2)), knownName: s.name) } label: { content() }
                .buttonStyle(MBPressStyle())
        } else {
            content()
        }
    }

    private func askBuyOut(_ s: JointVenture.Stake) {
        guard let terms: JointVenture.ExitTerms = engine.jvExitTerms(companyID: company.id, memberID: s.id) else { return }
        if let why = terms.problem { MBHaptics.play(.refuse); store.show(why, tone: "warn"); return }
        MBHaptics.play(.tick)
        buyTarget = BuyTarget(id: s.id)
    }

    private func meetingsRow(_ st: JointVenture.State, waiting: Int) -> some View {
        let next: String = st.members.count > 1 ? "Next board meeting \(JVClock.text(engine.jvNextMeeting()))" : "The board meets every real Monday once a partner has joined"
        return Button { MBHaptics.play(.tick); meetingsOpen = true } label: {
            MBRow(title: "Meetings", subtitle: waiting > 0 ? "\(waiting) waiting for your vote" : next, chevron: true,
                  leading: { MBIconView(.team, size: 22, color: waiting > 0 ? MB.caution : MB.brass) },
                  trailing: { if waiting > 0 { MBBadge(count: waiting) } })
                .subtitleClock(waiting == 0 && st.members.count > 1 ? .real : nil)
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier("jv-meetings")
    }
}

struct JVInvitePage: View {
    @Environment(GameStore.self) var store
    @Environment(OnlineSession.self) private var online
    var companyID: Int
    @State private var friendsOpen = false

    var body: some View {
        MBTaskPage(title: "Invite a friend", subtitle: store.engine?.state.company(companyID)?.name ?? "") {
            JVInviteSheet(companyID: companyID, onFindFriends: { friendsOpen = true }).environment(store).environment(online)
        }
        .navigationDestination(isPresented: $friendsOpen) { FriendsScreen().environment(store).environment(online) }
    }
}

struct JVInviteSheet: View {
    @Environment(GameStore.self) var store
    @Environment(OnlineSession.self) private var online
    @Environment(\.dismiss) private var systemDismiss
    @Environment(\.popupClose) private var popupClose
    private func dismiss() { if let close = popupClose { close() } else { systemDismiss() } }
    var companyID: Int
    var onFindFriends: () -> Void = {}
    var fixedPercent: Double? = nil
    @State private var friends: [PlayerProfile] = []
    @State private var loaded = false
    @State private var picked: PlayerProfile?
    @State private var pct: Double = 20
    @State private var factor: Double = 1
    @State private var role: String = "Partner"
    @State private var search = ""
    @State private var pctText = "20"
    @State private var priceText = ""
    @State private var editingPct = false
    @State private var editingPrice = false

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            if let e = store.engine, let co = e.state.company(companyID) {
                let cur: Currency = e.currency(for: co)
                let fair: Double = e.jvFairPrice(companyID: companyID, pct: pct)
                let price: Double = privatePrice(e, fair: fair)
                form(e, cur, fair: fair, price: price)
            } else {
                MBEmptyState(drawing: .emptyCompanyGone, title: "This company no longer exists.", actionTitle: "Back", action: { dismiss() })
                    .frame(maxWidth: .infinity, minHeight: 360)
                    .padding(.top, MB.Space.xxl)
                    .accessibilityIdentifier("empty-companyGone")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, MB.Space.l)
        .mbSheetFooter { footer }
        .onChange(of: pct) { _, v in
            if !editingPct { pctText = Self.pctString(v) }
            syncPriceText()
        }
        .onChange(of: factor) { _, _ in syncPriceText() }
        .onChange(of: fixedPercent) { _, v in
            if let v { pct = v }
        }
        .task {
            if let fixedPercent { pct = fixedPercent }
            JointVentureCoordinator.shared.attach(online.service)
            syncPriceText()
            friends = await JointVentureCoordinator.shared.invitable()
            loaded = true
        }
    }

    private static let pctRange: ClosedRange<Double> = JVRules.smallestStakePercent...JVRules.largestInvitePercent

    private static func pctString(_ v: Double) -> String {
        abs(v - v.rounded()) < 0.05 ? String(Int(saturating: v.rounded())) : NumberStyle.home.number(v, decimals: 1)
    }

    private func syncPriceText() {
        guard !editingPrice, let e = store.engine, let co = e.state.company(companyID) else { return }
        let cur: Currency = e.currency(for: co)
        priceText = PriceInput.text(privatePrice(e, fair: e.jvFairPrice(companyID: companyID, pct: pct)), currency: cur)
    }

    private func typedPct() -> Double? {
        let t: String = pctText.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces)
        guard let v = Double(t), v.isFinite else { return nil }
        return min(max((v * 10).rounded() / 10, Self.pctRange.lowerBound), Self.pctRange.upperBound)
    }

    private func commitPct() {
        editingPct = false
        if let v = typedPct() { pct = v }
        pctText = Self.pctString(pct)
    }

    private func typedPrice(_ e: GameEngine, _ cur: Currency, fair: Double) -> Double? {
        let b: ClosedRange<Double> = band(e)
        return PriceInput.parse(priceText, currency: cur, range: (fair * b.lowerBound)...(fair * b.upperBound))?.value
    }

    private func commitPrice(_ e: GameEngine, _ cur: Currency, fair: Double) {
        editingPrice = false
        if fair > 0, let v = typedPrice(e, cur, fair: fair) { factor = v / fair }
        syncPriceText()
    }

    private func band(_ e: GameEngine) -> ClosedRange<Double> {
        let wide: ClosedRange<Double> = e.state.worldRules.ventureBand
        return wide.lowerBound...min(1, wide.upperBound)
    }

    private func privatePrice(_ e: GameEngine, fair: Double) -> Double {
        let b: ClosedRange<Double> = band(e)
        return min(max((fair * factor).rounded(), (fair * b.lowerBound).rounded(.up)), (fair * b.upperBound).rounded(.down))
    }

    private var hasFriends: Bool { !loaded || !friends.isEmpty }

    @ViewBuilder private func form(_ e: GameEngine, _ cur: Currency, fair: Double, price: Double) -> some View {
        if !loaded {
            MBSkeletonCard(kind: .fit)
        } else if friends.isEmpty {
            MBEmptyState(drawing: .emptyPartners, title: "Add a friend first.", actionTitle: "Find friends", action: { onFindFriends() })
                .accessibilityIdentifier("empty-partners")
        } else {
            JVSection(title: "Who") { friendPicker }
            shareSection(e)
            priceSection(e, cur, fair: fair, price: price)
            JVSection(title: "Role") {
                MBSegmented(selection: $role, items: ["Partner", "CFO"], title: { $0 }, style: .tabs, label: "Role")
            }
            if (e.jointVenture(companyID: companyID)?.members.count ?? 1) > 1 {
                Text("Your partners vote on it first.").mbText(.caption, color: MB.caution)
            }
        }
    }

    @ViewBuilder private var friendPicker: some View {
        if friends.count > 8 {
            MBField(text: $search, placeholder: "Search friends")
                .accessibilityIdentifier("jv-friend-search")
        }
        let q: String = search.trimmingCharacters(in: .whitespaces)
        let shown: [PlayerProfile] = friends.filter { (p: PlayerProfile) -> Bool in q.isEmpty || p.displayName.localizedCaseInsensitiveContains(q) }
        ScrollView(.horizontal) {
            HStack(spacing: MB.Space.s) {
                ForEach(shown) { (p: PlayerProfile) in friendChip(p) }
            }
            .padding(.vertical, MB.Space.xxs)
        }
        .scrollIndicators(.hidden)
    }

    private func friendChip(_ p: PlayerProfile) -> some View {
        let on: Bool = picked?.id == p.id
        let look: AvatarLook? = ProfileLookCode.decode(p.avatarLook)?.avatar
        return HStack(spacing: MB.Space.s) {
            if let look {
                MBPortrait(look: look, mood: nil, size: .xs, label: p.displayName, ring: .none)
            } else {
                MBPortrait(face: nil, name: p.displayName, mood: nil, size: .xs, label: p.displayName, ring: .none)
            }
            MBChip(title: jvFirstName(p.displayName), isSelected: on) { MBHaptics.play(.tick); picked = p }
        }
        .animation(MBMotion.pill, value: on)
    }

    private func shareSection(_ e: GameEngine) -> some View {
        let stakes: [JointVenture.Stake] = e.jvStakes(companyID: companyID)
        let kept: Double = (100 - pct) / 100
        var segments: [OwnershipBar.Segment] = stakes.map { (s: JointVenture.Stake) -> OwnershipBar.Segment in
            OwnershipBar.Segment(id: s.id, label: s.isYou ? "You" : jvFirstName(s.name), percent: s.pct * kept, isYou: s.isYou)
        }
        segments.append(OwnershipBar.Segment(id: "new", label: picked.map { jvFirstName($0.displayName) } ?? "Friend", percent: pct, isYou: false))
        return JVSection(title: "Share", trailing: {
            if fixedPercent == nil {
                valueEntry(shown: Figures.percentPoints(pct, decimals: 1), text: $pctText, editing: $editingPct, suffix: "%", prefix: "", identifier: "jv-pct",
                           onBegin: { pctText = Self.pctString(pct) }, onCommit: { commitPct() })
                    .onChange(of: pctText) { _, _ in if editingPct, let v = typedPct() { pct = v } }
            }
        }) {
            if fixedPercent == nil { MBSlider(value: $pct, range: Self.pctRange, step: 1, marks: [], label: "Share") }
            OwnershipBar(segments: segments, highlight: "new")
        }
    }

    private func priceSection(_ e: GameEngine, _ cur: Currency, fair: Double, price: Double) -> some View {
        let b: ClosedRange<Double> = band(e)
        let marks: [MBSliderMark] = b.contains(1) ? [MBSliderMark(value: 1, label: "Fair")] : []
        return JVSection(title: "Price", trailing: {
            valueEntry(shown: cur.amount(price), text: $priceText, editing: $editingPrice, suffix: "", prefix: cur.country.currencySymbol, identifier: "jv-price",
                       onBegin: {}, onCommit: { commitPrice(e, cur, fair: fair) })
                .onChange(of: priceText) { _, _ in
                    if editingPrice, fair > 0, let v = typedPrice(e, cur, fair: fair) { factor = v / fair }
                }
        }) {
            MBSlider(value: $factor, range: b, step: 0.05, marks: marks, label: "Price")
        }
    }

    @ViewBuilder private func valueEntry(shown: String, text: Binding<String>, editing: Binding<Bool>, suffix: String, prefix: String, identifier: String,
                                         onBegin: @escaping () -> Void, onCommit: @escaping () -> Void) -> some View {
        if editing.wrappedValue {
            HStack(spacing: MB.Space.xs) {
                MBField(text: text, prefix: prefix, suffix: suffix, isAmount: true)
                    .frame(width: 130)
                    .accessibilityIdentifier(identifier)
                    .onSubmit { onCommit() }
                MBRoundButton(icon: .check, label: "Done", size: 32) { onCommit() }
            }
        } else {
            Button { MBHaptics.play(.tick); onBegin(); editing.wrappedValue = true } label: {
                Text(shown).mbText(.rowFigure).frame(minHeight: MB.Space.touch)
            }
            .buttonStyle(MBPressStyle())
            .accessibilityIdentifier(identifier)
            .accessibilityHint("Double tap to type a value")
        }
    }

    private var summaryLine: String {
        guard let e = store.engine, let f = picked, let co = e.state.company(companyID) else { return "Pick a friend" }
        let fair: Double = e.jvFairPrice(companyID: companyID, pct: pct)
        return "\(jvFirstName(f.displayName)) gets \(Figures.percentPoints(pct, decimals: 1)) for \(e.currency(for: co).amount(privatePrice(e, fair: fair)))"
    }

    @ViewBuilder private var footer: some View {
        if hasFriends {
            VStack(spacing: MB.Space.s) {
                Text(summaryLine)
                    .mbText(.bodyStrong, color: picked == nil ? MB.inkSoft : MB.ink)
                    .frame(maxWidth: .infinity)
                Button("Send offer") { if let f = picked { send(f) } }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .disabled(picked == nil)
                    .accessibilityIdentifier("jv-send")
            }
        }
    }

    private func send(_ friend: PlayerProfile) {
        guard let e = store.engine else { return }
        let fair: Double = e.jvFairPrice(companyID: companyID, pct: pct)
        let price: Double = privatePrice(e, fair: fair)
        let id: Int = companyID
        let p: Double = pct
        let cfo: Bool = role == "CFO"
        let mine: Set<String> = Set(["me"] + [online.profile?.id].compactMap { $0 })
        let sample: Bool = !JointVentureCoordinator.shared.isReal(friend.id)
        let result = store.act { (g: inout GameEngine) -> JointVenture.InviteResult in
            g.jvInvite(companyID: id, playerID: friend.id, name: friend.displayName, linkKey: friend.id, role: cfo ? "cfo" : "partner", mock: sample, pct: p, price: price, myLinkKeys: mine)
        }
        switch result {
        case .sent(let inviteID)?:
            MBHaptics.play(.stamp)
            if !sample {
                Task { @MainActor in await JointVentureCoordinator.shared.sync(store) }
            } else if let g = store.engine, let offer = JointVentureCoordinator.shared.offer(engine: g, companyID: id, inviteID: inviteID, friendName: friend.displayName, friendID: friend.id, pct: p, price: price) {
                Task { await JointVentureCoordinator.shared.service.send(offer) }
            }
            dismiss()
            store.show("Offer sent to \(friend.displayName).", tone: "good")
        case .needsVote?:
            MBHaptics.play(.stamp)
            Task { @MainActor in await JointVentureCoordinator.shared.sync(store) }
            dismiss()
            store.show("Put to your partners. \(friend.displayName) is invited if the vote passes.", tone: "good")
        case .refused(let why)?:
            MBHaptics.play(.refuse)
            store.show(why, tone: "warn")
        case nil:
            break
        }
    }
}

struct JVBuybackSheet: View {
    @Environment(GameStore.self) var store
    @Environment(\.dismiss) private var systemDismiss
    @Environment(\.popupClose) private var popupClose
    private func dismiss() { if let close = popupClose { close() } else { systemDismiss() } }
    var companyID: Int
    var memberID: String
    @State private var factor: Double = 1

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            if let e = store.engine, let co = e.state.company(companyID), let terms = e.jvExitTerms(companyID: companyID, memberID: memberID) {
                let cur: Currency = e.currency(for: co)
                let band: ClosedRange<Double> = e.state.worldRules.ventureBand
                let price: Double = offerPrice(terms.price, band)
                MBRowStack {
                    ForEach(Array(terms.lines.enumerated()), id: \.offset) { pair in
                        MBRow(title: pair.element)
                    }
                }
                HStack {
                    Text("Your offer").mbText(.name)
                    Spacer(minLength: MB.Space.s)
                    Text(cur.amount(price)).mbText(.rowFigure)
                }
                MBSlider(value: $factor, range: band, step: 0.05, marks: band.contains(1) ? [MBSliderMark(value: 1, label: "Fair")] : [], label: "Your offer")
                Text("Their shares are worth \(cur.amount(terms.price)) now. A higher offer is more likely to be accepted. The offer stays open for a week unless you withdraw it.")
                    .mbText(.caption, color: MB.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
                Color.clear.frame(height: 0)
                    .mbSheetFooter {
                        Button("Send offer of \(cur.amount(price))") { send(price, terms.name) }
                            .buttonStyle(MBPrimaryButtonStyle(size: .large))
                            .accessibilityIdentifier("jv-buyback-send")
                    }
            } else {
                Text("That partner is no longer here.").mbText(.body, color: MB.inkSoft)
            }
        }
    }

    private func offerPrice(_ fair: Double, _ band: ClosedRange<Double>) -> Double {
        min(max((fair * factor).rounded(), (fair * band.lowerBound).rounded(.up)), (fair * band.upperBound).rounded(.down))
    }

    private func send(_ price: Double, _ name: String) {
        let id: Int = companyID
        let member: String = memberID
        let problem: String? = store.act { (g: inout GameEngine) -> String? in g.jvOfferBuyBack(companyID: id, memberID: member, price: price) } ?? nil
        if let problem { MBHaptics.play(.refuse); store.show(problem, tone: "warn"); return }
        MBHaptics.play(.stamp)
        dismiss()
        store.show("Offer sent to \(name).", tone: "good")
        Task { @MainActor in await JointVentureCoordinator.shared.sync(store) }
    }
}

private struct JVSection<Trailing: View, Content: View>: View {
    var title: String
    @ViewBuilder var trailing: () -> Trailing
    @ViewBuilder var content: () -> Content

    init(title: String, @ViewBuilder trailing: @escaping () -> Trailing, @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        self.trailing = trailing
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(alignment: .center) {
                Text(title).mbText(.overline, color: MB.inkSoft)
                Spacer(minLength: MB.Space.s)
                trailing()
            }
            .frame(minHeight: 28)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard(lift: .flat)
    }
}

extension JVSection where Trailing == EmptyView {
    init(title: String, @ViewBuilder content: @escaping () -> Content) {
        self.init(title: title, trailing: { EmptyView() }, content: content)
    }
}
