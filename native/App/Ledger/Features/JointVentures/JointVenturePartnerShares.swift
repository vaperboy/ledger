import Events
import GameCore
import OnlineLogic
import Simulation
import SwiftUI
import Countries

@MainActor
final class PartnerSharesModel: ObservableObject {
    static let shared = PartnerSharesModel()

    @Published private(set) var offers: [VentureOffer] = []
    @Published private(set) var held: [VentureInfo] = []
    @Published private(set) var meetings: [VentureMeetingInfo] = []
    @Published private(set) var buybacks: VentureBuybacks = .empty
    @Published var busy = false
    @Published private(set) var loadFailed = false

    private static let seenKey = "jv.partner.seenOffers"
    private var api: (any VentureBoardService)? { JointVentureCoordinator.shared.board }

    var asked: [VentureBuyback] { buybacks.outgoing.filter { (b: VentureBuyback) -> Bool in b.status == "pending" && b.proposedBy == b.sellerID } }
    var isEmpty: Bool { offers.isEmpty && held.isEmpty && buybacks.incoming.isEmpty }
    var waiting: Int {
        offers.count + buybacks.incoming.count + meetings.filter { (m: VentureMeetingInfo) -> Bool in m.items.contains { (i: VentureMeetingItem) -> Bool in i.myVote == nil } }.count
    }

    func venture(_ id: String) -> VentureInfo? { held.first { (v: VentureInfo) -> Bool in v.id == id } }

    func refresh(_ online: OnlineSession) async {
        guard let api, online.isSignedIn else {
            if !isEmpty || !meetings.isEmpty { offers = []; held = []; meetings = []; buybacks = .empty }
            loadFailed = false
            return
        }
        var failed = false
        do { let o = try await api.ventureOffers(); if o != offers { offers = o } } catch { failed = true }
        do {
            let all = try await api.ventures()
            let mine: [VentureInfo] = all.filter { (v: VentureInfo) -> Bool in !v.isChair }
            let ids: [String] = mine.flatMap { (v: VentureInfo) -> [String] in v.openMeetings ?? [] }
            let fetched: [VentureMeetingInfo] = await withTaskGroup(of: VentureMeetingInfo?.self) { (group: inout TaskGroup<VentureMeetingInfo?>) -> [VentureMeetingInfo] in
                for id in ids { group.addTask { try? await api.ventureMeeting(id: id) } }
                var collected: [VentureMeetingInfo] = []
                for await m in group { if let m { collected.append(m) } }
                return collected
            }
            var seen: Set<String> = []
            var open: [VentureMeetingInfo] = fetched.filter { (m: VentureMeetingInfo) -> Bool in m.closedAt == nil && m.deadline > Date() && seen.insert(m.id).inserted }
            open.sort { (a: VentureMeetingInfo, b: VentureMeetingInfo) -> Bool in a.deadline < b.deadline }
            if mine != held { held = mine }
            if open != meetings { meetings = open }
        } catch { failed = true }
        do { let b = try await api.ventureBuybacks(); if b != buybacks { buybacks = b } } catch { failed = true }
        if failed != loadFailed { loadFailed = failed }
    }

    func unseenOffers() -> [VentureOffer] {
        var seen: Set<String> = Set(UserDefaults.standard.stringArray(forKey: Self.seenKey) ?? [])
        let fresh: [VentureOffer] = offers.filter { (o: VentureOffer) -> Bool in !seen.contains(o.id) }
        guard !fresh.isEmpty else { return [] }
        seen.formUnion(fresh.map { (o: VentureOffer) -> String in o.id })
        UserDefaults.standard.set(Array(seen.suffix(200)), forKey: Self.seenKey)
        return fresh
    }

    private func text(_ error: Error) -> String { OnlineWords.friendly(error) }

    private func finish(_ store: GameStore, _ online: OnlineSession) async {
        await online.syncWorld(store: store)
        await refresh(online)
    }

    func answer(_ o: VentureOffer, accept: Bool, store: GameStore, online: OnlineSession) async -> String? {
        guard let api else { return "Sign in to use this." }
        if accept, let e = store.engine, e.state.cash < e.internalAmount(o.price, currency: o.currency) { return "You do not have the cash for this." }
        busy = true
        defer { busy = false }
        do {
            try await api.replyToVentureOffer(inviteID: o.id, accept: accept, currency: o.currency)
            await finish(store, online)
            return nil
        } catch { return text(error) }
    }

    func vote(_ picks: [String: String], store: GameStore, online: OnlineSession) async -> String? {
        guard let api else { return "Sign in to use this." }
        busy = true
        defer { busy = false }
        do {
            for (item, choice) in picks.sorted(by: { (a: (key: String, value: String), b: (key: String, value: String)) -> Bool in a.key < b.key }) {
                let spec = WriteSpec(op: "cast_venture_vote", args: ["item": .string(item), "choice": .string(choice)], label: "Your vote", scope: "vote:\(item)")
                if case .rolledBack(let voice) = await OnlineActions.shared.perform(spec) { await refresh(online); return voice.text }
            }
            await finish(store, online)
            return nil
        } catch {
            await refresh(online)
            return text(error)
        }
    }

    func answer(_ b: VentureBuyback, accept: Bool, store: GameStore, online: OnlineSession) async -> String? {
        guard let api else { return "Sign in to use this." }
        let buying: Bool = b.buyerID == online.accountID
        if accept, buying, let e = store.engine, e.state.cash < e.internalAmount(b.price, currency: b.currency) { return "You do not have the cash for this." }
        busy = true
        defer { busy = false }
        do {
            try await api.replyToVentureBuyback(offerID: b.id, accept: accept)
            await finish(store, online)
            return nil
        } catch { return text(error) }
    }

    func askExit(_ v: VentureInfo, price: Double, store: GameStore, online: OnlineSession) async -> String? {
        guard let api else { return "Sign in to use this." }
        busy = true
        defer { busy = false }
        do {
            _ = try await api.requestVentureExit(ventureID: v.id, price: price)
            await refresh(online)
            return nil
        } catch { return text(error) }
    }

    func withdraw(_ b: VentureBuyback, online: OnlineSession) async -> String? {
        guard let api else { return "Sign in to use this." }
        busy = true
        defer { busy = false }
        do {
            try await api.withdrawVentureBuyback(offerID: b.id)
            await refresh(online)
            return nil
        } catch {
            await refresh(online)
            return text(error)
        }
    }
}

enum PartnerShareText {
    static func money(_ v: Double, _ code: String) -> String { Currency.amount(v, code: code) }
    static func percent(_ p: Double) -> String { Figures.percentPoints(p, decimals: p < 10 && p != p.rounded() ? 1 : 0) }

    static func countdown(to end: Date, from now: Date = Date()) -> String {
        let left: Int = Int(end.timeIntervalSince(now))
        if left <= 0 { return "Voting has closed" }
        let hours: Int = left / 3600, minutes: Int = (left % 3600) / 60
        return "Closes in " + RealTimeWords.wait(Double(max(60, hours * 3600 + minutes * 60)))
    }

    static func policy(_ p: String?) -> String {
        switch p {
        case "low": return "25% of profit is paid out"
        case "mid": return "50% of profit is paid out"
        case "high": return "80% of profit is paid out"
        default: return "No payout to partners"
        }
    }

    static func effect(_ it: VentureMeetingItem, venture v: VentureInfo?, share pct: Double) -> String {
        let code: String = v?.currency ?? ""
        let amount: Double = it.params["amount"].double
        switch it.kind {
        case "dividend": return "\(money(amount, code)) is paid out to all owners by their shares. Your part is about \(money(amount * pct / 100, code))."
        case "capital": return "The owners put \(money(amount, code)) into the company by their shares. Your part, about \(money(amount * pct / 100, code)), is taken from your cash."
        case "price": return it.params["steps"].double < 0 ? "Prices go down one step: more customers, less money on each sale." : "Prices go up one step: fewer customers, more money on each sale."
        case "hire": return "A manager is hired and runs the company day to day. Their pay comes out of the company."
        case "sell": return "The company is put up for sale."
        case "partner": return "A new partner is invited for \(percent(it.params["pct"].double)) of the company, paying \(money(it.params["price"].double, code)). Every owner's share becomes a little smaller."
        case "dissolve": return "The company is closed and its value is paid out to the owners by their shares. Your part is about \(money((v?.value ?? 0) * pct / 100, code))."
        case "policy": return "From then on that share of the profit is paid each quarter to all owners by their shares."
        case "setting": return "It then holds for every store in the group."
        default: return ""
        }
    }
}

enum PartnerSheet: Identifiable, Hashable {
    case offer(String), holding(String), meeting(String), buyback(String)
    var id: String {
        switch self {
        case .offer(let s): return "offer-" + s
        case .holding(let s): return "holding-" + s
        case .meeting(let s): return "meeting-" + s
        case .buyback(let s): return "buyback-" + s
        }
    }
}

struct PartnerSharesSection: View {
    enum Part { case holdings, decisions }

    @Environment(GameStore.self) var store
    @Environment(OnlineSession.self) private var online
    @ObservedObject private var model = PartnerSharesModel.shared
    @State private var page: PartnerSheet?
    var part: Part
    var open: ((PartnerSheet) -> Void)? = nil

    private var title: String { "Shares in other players' companies" }

    static func waitingLine(_ count: Int) -> String {
        count == 1 ? "A friend waits for you." : (count == 2 ? "Two friends wait for you." : "\(count) friends wait for you.")
    }

    var body: some View {
        if open == nil {
            VStack(spacing: 0) { section }
                .navigationDestination(item: $page) { (s: PartnerSheet) in
                    PartnerDetailPage(sheet: s).environment(store).environment(online)
                }
                .onChange(of: store.topTap(.group)) { _, _ in page = nil }
        } else {
            section
        }
    }

    private func show(_ s: PartnerSheet) {
        if let open { open(s) } else { page = s }
    }

    @ViewBuilder private var section: some View {
        if part == .holdings { holdings } else { shared }
    }

    @ViewBuilder private var holdings: some View {
        let list: [Row] = rows
        if !list.isEmpty {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                Text(title).mbText(.cardTitle)
                if model.loadFailed {
                    Text("Some of this could not be refreshed. It will try again by itself.").mbText(.caption, color: MB.inkFaint)
                }
                MBRowStack {
                    ForEach(list) { (r: Row) in
                        Button { MBHaptics.play(.tick); r.action() } label: {
                            MBRow(title: r.title, subtitle: r.subtitle, chevron: true,
                                  leading: { MBIconView(r.icon, size: 22, color: MB.brass) },
                                  trailing: {
                                      VStack(alignment: .trailing, spacing: MB.Space.xs) {
                                          if !r.value.isEmpty { Text(r.value).mbText(.rowFigure) }
                                          if let pill = r.pill { MBStatusPill(text: pill, state: r.pillState) }
                                      }
                                  })
                                .subtitleClock(r.real ? .real : nil)
                        }
                        .buttonStyle(MBPressStyle())
                        .accessibilityIdentifier(r.identifier)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
        } else if model.loadFailed {
            MBEmptyState.error(title: "Could not be loaded.", retry: { Task { await model.refresh(online) } })
        }
    }

    @ViewBuilder private var shared: some View {
        let list: [Row] = rows
        let votes: [Row] = list.filter { (r: Row) -> Bool in r.identifier == "partner-meeting" }
        let asks: [Row] = list.filter { (r: Row) -> Bool in r.identifier != "partner-meeting" }
        if !list.isEmpty {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                if !asks.isEmpty { group(Self.waitingLine(asks.count), asks, role: .pageTitle) }
                if !votes.isEmpty { group("Shared with friends", votes, role: .cardTitle) }
                if model.loadFailed {
                    Text("Some of this could not be refreshed. It will try again by itself.").mbText(.caption, color: MB.inkFaint)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func group(_ heading: String, _ list: [Row], role: MBTextRole) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text(heading).mbText(role, color: MB.ink).fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            MBRowStack {
                ForEach(list) { (r: Row) in
                    Button { MBHaptics.play(.tick); r.action() } label: {
                        MBRow(title: r.title, subtitle: r.subtitle,
                              leading: { MBIconView(r.icon, size: 22, color: MB.brass) },
                              trailing: { MBStatusPill(text: r.pill ?? "Open", state: r.pillState) })
                            .subtitleClock(r.real ? .real : nil)
                    }
                    .buttonStyle(MBRowButtonStyle())
                    .accessibilityIdentifier(r.identifier)
                }
            }
        }
    }

    private struct Row: Identifiable {
        var id: String
        var icon: MBIcon
        var title: String
        var subtitle: String
        var value: String = ""
        var pill: String? = nil
        var pillState: MBStatusPill.State = .ok
        var identifier: String
        var action: () -> Void
        var real: Bool = false
    }

    private var rows: [Row] {
        var out: [Row] = []
        let me: String? = online.accountID
        if part == .holdings {
            for o in model.offers {
                out.append(Row(id: "o" + o.id, icon: .inbox, title: "\(PartnerShareText.percent(o.pct)) of \(o.companyName)",
                               subtitle: "\(o.chairName ?? "A player") invites you \u{00B7} answer by \(JVClock.text(o.expiresAt))",
                               value: PartnerShareText.money(o.price, o.currency), pill: "Offer", pillState: .live,
                               identifier: "partner-offer", action: { show(.offer(o.id)) }, real: true))
            }
            for v in model.held {
                let pct: Double = v.partner(me)?.percent ?? 0
                out.append(Row(id: "v" + v.id, icon: .team, title: v.name,
                               subtitle: "Run by \(v.chairName ?? "a player") \u{00B7} you hold \(PartnerShareText.percent(pct))",
                               value: PartnerShareText.money(v.value * pct / 100, v.currency),
                               identifier: "partner-holding", action: { show(.holding(v.id)) }))
            }
            return out
        }
        for o in model.offers {
            out.append(Row(id: "o" + o.id, icon: .inbox, title: o.companyName,
                           subtitle: "\(o.chairName ?? "A player") offers you \(PartnerShareText.percent(o.pct)) of it\n\(PartnerShareText.money(o.price, o.currency)), answer by \(JVClock.text(o.expiresAt))",
                           pill: "Answer", pillState: .tight, identifier: "partner-offer", action: { show(.offer(o.id)) }, real: true))
        }
        for b in model.buybacks.incoming {
            let selling: Bool = b.sellerID == me
            let title: String = selling ? "\(b.buyerName ?? "The owner") offers to buy your shares in \(b.companyName)" : "\(b.sellerName ?? "A partner") asks you to buy their shares in \(b.companyName)"
            out.append(Row(id: "b" + b.id, icon: .arrowUpRight, title: title, subtitle: "Answer by \(JVClock.text(b.expiresAt))",
                           value: PartnerShareText.money(b.price, b.currency), pill: "Answer", pillState: .tight,
                           identifier: "partner-buyback", action: { show(.buyback(b.id)) }, real: true))
        }
        for m in model.meetings {
            let name: String = model.venture(m.ventureID)?.name ?? "the company"
            let open: Bool = m.items.contains { (i: VentureMeetingItem) -> Bool in i.myVote == nil }
            out.append(Row(id: "m" + m.id, icon: .team, title: m.planned ? "Board meeting of \(name)" : "Emergency vote at \(name)",
                           subtitle: "\(m.items.count == 1 ? "1 item" : "\(m.items.count) items") \u{00B7} \(PartnerShareText.countdown(to: m.deadline))",
                           pill: open ? "Vote" : "Voted", pillState: open ? .tight : .closed,
                           identifier: "partner-meeting", action: { show(.meeting(m.id)) }, real: true))
        }
        return out
    }
}

struct PartnerDetailPage: View {
    var sheet: PartnerSheet

    private var title: String {
        switch sheet {
        case .offer: return "Invitation"
        case .holding: return "Your shares"
        case .meeting: return "Board meeting"
        case .buyback: return "Offer"
        }
    }

    var body: some View {
        MBTaskPage(title: title) {
            switch sheet {
            case .offer(let id): PartnerOfferSheet(offerID: id)
            case .holding(let id): PartnerHoldingSheet(ventureID: id)
            case .meeting(let id): PartnerMeetingSheet(meetingID: id)
            case .buyback(let id): PartnerBuybackSheet(offerID: id)
            }
        }
    }
}

private struct PartnerTerm: Identifiable {
    var id: String { label }
    var label: String
    var value: String
}

private struct PartnerTerms: View {
    var terms: [PartnerTerm]

    var body: some View {
        MBRowStack {
            ForEach(terms) { (t: PartnerTerm) in
                MBRow(title: t.label, trailing: { Text(t.value).mbText(.rowFigure) })
            }
        }
    }
}

struct PartnerOfferSheet: View {
    @Environment(GameStore.self) var store
    @Environment(OnlineSession.self) private var online
    @Environment(\.dismiss) private var systemDismiss
    @Environment(\.popupClose) private var popupClose
    @Environment(\.mbMotion) private var motion
    @ObservedObject private var model = PartnerSharesModel.shared
    private func dismiss() { if let close = popupClose { close() } else { systemDismiss() } }
    var offerID: String
    @State private var sealed = false

    var body: some View {
        ZStack {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                if let o = model.offers.first(where: { (x: VentureOffer) -> Bool in x.id == offerID }) {
                    let price: String = PartnerShareText.money(o.price, o.currency)
                    let lockEnd: Date = Date().addingTimeInterval(Double(o.lockWeeks ?? JVRules.lockUpWeeks) * 86400)
                    Text("\(o.chairName ?? "A player") invites you into \(o.companyName)").mbText(.cardTitle)
                    AuthorSafetyButton(author: ContentAuthor(kind: .venture, ref: o.ventureID, name: o.chairName ?? "this player"))
                    PartnerTerms(terms: [
                        PartnerTerm(label: "Your share", value: PartnerShareText.percent(o.pct)),
                        PartnerTerm(label: "Price", value: price),
                        PartnerTerm(label: "Fair value", value: PartnerShareText.money(o.fair, o.currency))
                    ])
                    MBRowStack {
                        MBRow(title: "You pay \(price) from your cash when you accept. The money goes into the company.")
                        MBRow(title: o.price < o.fair ? "The price is below what this share is worth today." : o.price > o.fair ? "The price is above what this share is worth today." : "The price is what this share is worth today.")
                        RealTimeLabel("You cannot sell or leave for \(RealTimeWords.days(o.lockWeeks ?? JVRules.lockUpWeeks)), until \(JVClock.text(lockEnd)). After that you can ask the owner to buy your shares.", role: .body)
                            .padding(.vertical, MB.Space.m)
                        MBRow(title: "You vote at its board meetings. A proposal passes with yes votes from more than half of all shares.")
                        MBRow(title: "Dividends are paid to all owners by their shares.")
                    }
                    RealTimeLabel("The offer is open until \(JVClock.text(o.expiresAt)).")
                    Color.clear.frame(height: 0)
                        .mbSheetFooter {
                            VStack(spacing: MB.Space.s) {
                                MBConfirmButton(title: "Accept", doneTitle: "Accepted", tone: .gold, awaits: true) { await accept(o) }.direct()
                                    .disabled(model.busy || sealed)
                                Button("Decline") { decline(o) }
                                    .buttonStyle(MBQuietButtonStyle())
                                    .disabled(model.busy || sealed)
                                    .accessibilityIdentifier("partner-decline")
                            }
                        }
                } else {
                    Text("This offer is no longer open.").mbText(.body, color: MB.inkSoft)
                }
            }
            if sealed {
                MBSeal(text: "Accepted")
                    .transition(motion.reduceMotion ? .opacity : .scale(scale: 1.3).combined(with: .opacity))
            }
        }
    }

    private func accept(_ o: VentureOffer) async -> Bool {
        if let why = await model.answer(o, accept: true, store: store, online: online) {
            store.show(why, tone: "warn")
            return false
        }
        withAnimation(motion.reduceMotion ? MBMotion.fade : MBMotion.reward) { sealed = true }
        try? await Task.sleep(for: .milliseconds(800))
        dismiss()
        store.show("You are a partner in \(o.companyName) with \(PartnerShareText.percent(o.pct)).", tone: "good")
        return true
    }

    private func decline(_ o: VentureOffer) {
        Task { @MainActor in
            if let why = await model.answer(o, accept: false, store: store, online: online) {
                MBHaptics.play(.refuse)
                store.show(why, tone: "warn")
                return
            }
            dismiss()
            store.show("Offer declined. Nothing was paid.")
        }
    }
}

struct PartnerBuybackSheet: View {
    @Environment(GameStore.self) var store
    @Environment(OnlineSession.self) private var online
    @Environment(\.dismiss) private var systemDismiss
    @Environment(\.popupClose) private var popupClose
    @ObservedObject private var model = PartnerSharesModel.shared
    private func dismiss() { if let close = popupClose { close() } else { systemDismiss() } }
    var offerID: String

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            if let b = model.buybacks.incoming.first(where: { (x: VentureBuyback) -> Bool in x.id == offerID }) {
                let selling: Bool = b.sellerID == online.accountID
                let price: String = PartnerShareText.money(b.price, b.currency)
                let share: String = PartnerShareText.percent(b.percent ?? 0)
                Text(selling ? "\(b.buyerName ?? "The owner") wants to buy your shares" : "\(b.sellerName ?? "A partner") wants to sell to you").mbText(.cardTitle)
                PartnerTerms(terms: [
                    PartnerTerm(label: "Shares", value: share),
                    PartnerTerm(label: "Price", value: price),
                    PartnerTerm(label: "Fair value", value: PartnerShareText.money(b.fair, b.currency))
                ])
                if selling {
                    Text("If you accept, you are paid \(price) at once and leave the board of \(b.companyName). If you decline, nothing changes and you keep your shares.").mbText(.body, color: MB.inkSoft)
                } else {
                    Text("If you accept, you pay \(price) from your cash and their \(share) of \(b.companyName) becomes yours. If you decline, they stay a partner.").mbText(.body, color: MB.inkSoft)
                }
                RealTimeLabel("Open until \(JVClock.text(b.expiresAt)).")
                Color.clear.frame(height: 0)
                    .mbSheetFooter {
                        VStack(spacing: MB.Space.s) {
                            Button(selling ? "Sell for \(price)" : "Buy for \(price)") { reply(b, true) }
                                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                                .accessibilityIdentifier("partner-accept")
                            Button("Decline") { reply(b, false) }
                                .buttonStyle(MBQuietButtonStyle())
                                .accessibilityIdentifier("partner-decline")
                        }
                        .disabled(model.busy)
                    }
            } else {
                Text("This offer is no longer open.").mbText(.body, color: MB.inkSoft)
            }
        }
    }

    private func reply(_ b: VentureBuyback, _ accept: Bool) {
        let selling: Bool = b.sellerID == online.accountID
        Task { @MainActor in
            if let why = await model.answer(b, accept: accept, store: store, online: online) {
                MBHaptics.play(.refuse)
                store.show(why, tone: "warn")
                return
            }
            MBHaptics.play(accept ? .stamp : .tick)
            dismiss()
            if !accept { store.show("Offer declined. Nothing has changed.") }
            else if selling { store.show("Shares sold. \(PartnerShareText.money(b.price, b.currency)) is in your account.", tone: "good") }
            else { store.show("Shares bought. \(b.sellerName ?? "Your partner") has left \(b.companyName).", tone: "good") }
        }
    }
}

struct PartnerMeetingSheet: View {
    @Environment(GameStore.self) var store
    @Environment(OnlineSession.self) private var online
    @Environment(\.dismiss) private var systemDismiss
    @Environment(\.popupClose) private var popupClose
    @ObservedObject private var model = PartnerSharesModel.shared
    private func dismiss() { if let close = popupClose { close() } else { systemDismiss() } }
    var meetingID: String
    @State private var picks: [String: String] = [:]

    private static let titles: [String] = ["Against", "For", "Abstain"]
    private func choice(_ title: String) -> String { title == "For" ? "yes" : title == "Against" ? "no" : "abstain" }
    private func title(_ choice: String?) -> String { choice == "yes" ? "For" : choice == "no" ? "Against" : "Abstain" }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            if let m = model.meetings.first(where: { (x: VentureMeetingInfo) -> Bool in x.id == meetingID }) {
                let v: VentureInfo? = model.venture(m.ventureID)
                let pct: Double = v?.partner(online.accountID)?.percent ?? 0
                let total: Double = m.totalShares ?? Double(v?.totalShares ?? 0)
                Text(m.planned ? "Weekly board meeting of \(v?.name ?? "the company")" : "\(m.calledBy ?? "A co-owner") called an emergency vote at \(v?.name ?? "the company")")
                    .mbText(.cardTitle).fixedSize(horizontal: false, vertical: true)
                TimelineView(.periodic(from: Date(), by: 30)) { context in
                    RealTimeLabel("\(PartnerShareText.countdown(to: m.deadline, from: context.date)) \u{00B7} \(JVClock.text(m.deadline))", color: MB.caution)
                        .monospacedDigit()
                }
                Text("You vote with \(PartnerShareText.percent(pct)) of the shares. An item passes only with yes votes from more than half of all shares; a vote you do not cast counts as an abstention.")
                    .mbText(.caption, color: MB.inkSoft)
                ForEach(m.items) { (it: VentureMeetingItem) in
                    VStack(alignment: .leading, spacing: MB.Space.s) {
                        Text(it.title ?? "A proposal").mbText(.name)
                        Text("If this passes: \(PartnerShareText.effect(it, venture: v, share: pct))").mbText(.caption, color: MB.inkSoft)
                        if let by = it.proposedBy { Text("Put by \(by).").mbText(.caption, color: MB.inkSoft) }
                        MBBoardTallyBar(yesPercent: percent(it.yesShares, total), noPercent: percent(it.noShares, total))
                        MBSegmented(selection: Binding(get: { title(picks[it.id] ?? it.myVote) }, set: { picks[it.id] = choice($0) }),
                                    items: Self.titles, title: { $0 }, style: .range, label: it.title ?? "Vote")
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .mbCard(lift: .flat)
                }
                Color.clear.frame(height: 0)
                    .mbSheetFooter {
                        Button("Cast my votes") { cast(m) }
                            .buttonStyle(MBPrimaryButtonStyle(size: .large))
                            .disabled(model.busy)
                            .accessibilityIdentifier("partner-cast")
                    }
            } else {
                Text("This meeting is over. What it decided is in your messages.").mbText(.body, color: MB.inkSoft)
            }
        }
    }

    private func percent(_ shares: Double?, _ total: Double) -> Double {
        total > 0 ? (shares ?? 0) / total * 100 : 0
    }

    private func cast(_ m: VentureMeetingInfo) {
        var all: [String: String] = [:]
        for it in m.items { all[it.id] = picks[it.id] ?? it.myVote ?? "abstain" }
        Task { @MainActor in
            if let why = await model.vote(all, store: store, online: online) {
                MBHaptics.play(.refuse)
                store.show(why, tone: "warn")
                return
            }
            MBHaptics.play(.stamp)
            dismiss()
            store.show("Votes recorded.", tone: "good")
        }
    }
}

struct PartnerHoldingSheet: View {
    @Environment(GameStore.self) var store
    @Environment(OnlineSession.self) private var online
    @Environment(\.dismiss) private var systemDismiss
    @Environment(\.popupClose) private var popupClose
    @ObservedObject private var model = PartnerSharesModel.shared
    private func dismiss() { if let close = popupClose { close() } else { systemDismiss() } }
    var ventureID: String
    @State private var factor: Double = 1

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            if let v = model.venture(ventureID), let me = v.partner(online.accountID) {
                let pct: Double = me.percent ?? 0
                let fair: Double = v.totalShares > 0 ? (v.value * Double(me.shares) / Double(v.totalShares) * 100).rounded() / 100 : 0
                Text(v.name).mbText(.cardTitle)
                Text("Run by \(v.chairName ?? "a player"). \(PartnerShareText.policy(v.dividendPolicy)).").mbText(.caption, color: MB.inkSoft)
                if v.chairID != online.accountID { AuthorSafetyButton(author: ContentAuthor(kind: .venture, ref: v.id, name: v.chairName ?? "this player")) }
                PartnerTerms(terms: [
                    PartnerTerm(label: "Your share", value: PartnerShareText.percent(pct)),
                    PartnerTerm(label: "Worth now", value: PartnerShareText.money(fair, v.currency)),
                    PartnerTerm(label: "Company", value: PartnerShareText.money(v.value, v.currency))
                ])
                MBRowStack {
                    ForEach(v.partners, id: \.memberID) { (p: VenturePartner) in
                        let mine: Bool = p.memberID == me.memberID
                        let name: String = mine ? "You" : (p.name ?? "A partner")
                        MBRow(title: name, subtitle: p.memberID == v.chairID ? "Owner, runs the company" : "Partner",
                              leading: { MBPortrait(face: nil, name: name, mood: nil, size: .s, label: name, ring: .none) },
                              trailing: { Text(PartnerShareText.percent(p.percent ?? 0)).mbText(.rowFigure) })
                    }
                }
                if let next = v.nextMeetingAt { RealTimeLabel("Next board meeting: \(JVClock.text(next)).") }
                selling(v, me, fair: fair)
            } else {
                Text("You no longer hold shares in this company.").mbText(.body, color: MB.inkSoft)
            }
        }
    }

    @ViewBuilder private func selling(_ v: VentureInfo, _ me: VenturePartner, fair: Double) -> some View {
        let band: ClosedRange<Double> = store.engine?.state.worldRules.ventureBand ?? JVRules.priceBand
        let price: Double = min(max((fair * factor * 100).rounded() / 100, (fair * band.lowerBound * 100).rounded(.up) / 100), (fair * band.upperBound * 100).rounded(.down) / 100)
        Text("Selling your shares").mbText(.overline, color: MB.inkSoft)
        if let asked = model.asked.first(where: { (b: VentureBuyback) -> Bool in b.ventureID == v.id }) {
            RealTimeLabel("You asked \(v.chairName ?? "the owner") to buy your shares for \(PartnerShareText.money(asked.price, asked.currency)). They can accept or decline until \(JVClock.text(asked.expiresAt)).", role: .body)
            Button("Take the request back") { withdraw(asked) }
                .buttonStyle(MBQuietButtonStyle())
                .disabled(model.busy)
                .accessibilityIdentifier("partner-exit-withdraw")
        } else if let lock = me.lockUntil, lock > Date() {
            RealTimeLabel("You cannot sell or leave before \(JVClock.text(lock)).")
        } else if fair <= 0 {
            Text("The company is worth nothing right now, so its shares cannot be priced.").mbText(.caption, color: MB.inkSoft)
        } else {
            Text("Ask \(v.chairName ?? "the owner") to buy your shares. You set the price; they accept or decline. Nothing moves until they accept.").mbText(.caption, color: MB.inkSoft)
            HStack {
                Text("Your ask").mbText(.name)
                Spacer(minLength: MB.Space.s)
                Text(PartnerShareText.money(price, v.currency)).mbText(.rowFigure)
            }
            MBSlider(value: $factor, range: band, step: 0.05, marks: band.contains(1) ? [MBSliderMark(value: 1, label: "Fair")] : [], label: "Your ask")
            Button("Ask for \(PartnerShareText.money(price, v.currency))") { ask(v, price) }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .disabled(model.busy)
                .accessibilityIdentifier("partner-exit-ask")
        }
    }

    private func ask(_ v: VentureInfo, _ price: Double) {
        MBHaptics.play(.tick)
        Task { @MainActor in
            if let why = await model.askExit(v, price: price, store: store, online: online) {
                MBHaptics.play(.refuse)
                store.show(why, tone: "warn")
                return
            }
            MBHaptics.play(.stamp)
            store.show("Request sent to \(v.chairName ?? "the owner").", tone: "good")
        }
    }

    private func withdraw(_ b: VentureBuyback) {
        MBHaptics.play(.tick)
        Task { @MainActor in
            if let why = await model.withdraw(b, online: online) { store.show(why, tone: "warn") }
            else { store.show("Request taken back. You keep your shares.") }
        }
    }
}
