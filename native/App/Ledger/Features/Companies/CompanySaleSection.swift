import SwiftUI
import GameCore
import Countries
import Events
import Simulation
import OnlineLogic

struct SaleSummary: ScreenSummary {
    struct Rung: Equatable, Sendable, Identifiable {
        var id: Int
        var buyer: String
        var icon: MBIcon
        var priceMine: Double
        var note: String
        var expiresWeek: Int
        var isPlayer: Bool
        var patienceLeft: Int
    }

    struct ListingLine: Equatable, Sendable {
        var companyID: Int
        var route: String
        var pct: Int
        var since: Int
        var sinceDay: Int = 0
        var round: Int
        var reserveMine: Double
        var offers: [Rung]
        var low: Double
        var high: Double
    }

    var companyID: Int
    var name: String
    var currencyCode: String
    var ownership: Double
    var yourPartWorth: Double
    var listing: ListingLine?
    var isListedPublic: Bool
    var crest: MBArtKey
    var stakeSale: Bool
    var loansNotTakenOver: Double
    var staffCount: Int

    static func make(_ e: GameEngine, companyID: Int) -> SaleSummary? {
        guard CompanySale.canSell(e.state, companyID: companyID), let co = e.state.company(companyID) else { return nil }
        let value: Double = CompanySale.estimatedValue(e.state, companyID: companyID, data: e.data)
        let worth: Double = value * co.ownership / 100
        let raw: CompanySale.Listing? = CompanySale.listing(e.state, companyID: companyID)
        let stake: Bool = (raw?.pct ?? 100) < 100
        let line: ListingLine? = raw.map { (l: CompanySale.Listing) -> ListingLine in
            let rungs: [Rung] = l.offers.map { (o: CompanySale.Offer) -> Rung in
                Rung(id: o.id, buyer: o.buyer, icon: EmpireBuyerGlyph.icon(forBuyer: o.buyer),
                     priceMine: stake ? o.price : o.price * co.ownership / 100, note: o.note, expiresWeek: o.expiresWeek,
                     isPlayer: !o.serverID.isEmpty, patienceLeft: o.patience)
            }.sorted { (a: Rung, b: Rung) -> Bool in a.priceMine < b.priceMine }
            let reserveMine: Double = l.reserve * (stake ? 1 : co.ownership / 100)
            let floor: Double = reserveMine > 0 ? reserveMine : worth * 0.8
            return ListingLine(companyID: companyID, route: l.route, pct: l.pct, since: l.since, sinceDay: l.sinceDay, round: l.round, reserveMine: reserveMine,
                               offers: rungs, low: min(floor, rungs.first?.priceMine ?? floor), high: max(worth * 1.2, rungs.last?.priceMine ?? 0))
        }
        return SaleSummary(companyID: companyID, name: co.name, currencyCode: e.currency(for: co).country.currencyCode, ownership: co.ownership,
                           yourPartWorth: worth, listing: line, isListedPublic: e.isListed(companyID: companyID),
                           crest: EmpireArt.company(companyID, in: e), stakeSale: stake,
                           loansNotTakenOver: CompanySale.loansNotTakenOver(e.state, co, data: e.data), staffCount: e.state.staff(of: co).count)
    }
}

private enum SaleLadderMemory {
    @MainActor static var prices: [Int: [Int: Double]] = [:]
}

struct SaleBidLadder: View, Equatable {
    var listing: SaleSummary.ListingLine
    var worth: Double
    var currencyCode: String
    var currency: Currency
    var onRung: (SaleSummary.Rung) -> Void

    @State private var drawn: [Int: Double]
    @State private var runID = 0

    private static let height: CGFloat = 220
    private static let trackX: CGFloat = 28
    private static let gap: CGFloat = 46

    init(listing: SaleSummary.ListingLine, worth: Double, currencyCode: String, currency: Currency, onRung: @escaping (SaleSummary.Rung) -> Void) {
        self.listing = listing
        self.worth = worth
        self.currencyCode = currencyCode
        self.currency = currency
        self.onRung = onRung
        _drawn = State(initialValue: SaleLadderMemory.prices[listing.companyID] ?? [:])
    }

    static func == (a: SaleBidLadder, b: SaleBidLadder) -> Bool {
        a.listing == b.listing && a.worth == b.worth && a.currencyCode == b.currencyCode
    }

    private var isAuction: Bool { listing.route == "auction" }
    private var top: SaleSummary.Rung? { listing.offers.last }

    private func y(_ price: Double) -> CGFloat {
        let span: Double = max(listing.high - listing.low, 1)
        let f: Double = min(max((price - listing.low) / span, 0), 1)
        return Self.height - 16 - CGFloat(f) * (Self.height - 32)
    }

    private var positions: [Int: CGFloat] {
        var out: [Int: CGFloat] = [:]
        var ceiling: CGFloat = .greatestFiniteMagnitude
        for r in listing.offers {
            guard let p = drawn[r.id] else { continue }
            let at: CGFloat = min(y(p), ceiling)
            out[r.id] = at
            ceiling = at - Self.gap
        }
        return out
    }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            header
            if listing.offers.isEmpty { quiet } else { ladder }
        }
        .task(id: listing.offers) { await settle() }
    }

    private var quiet: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack {
                Text("Worth about").mbText(.body, color: MB.inkSoft)
                Spacer(minLength: MB.Space.s)
                Text(currency.short(worth)).mbText(.rowFigure, color: MB.inkBright).monospacedDigit()
            }
            Text(isAuction ? "No bid has reached your reserve yet." : "No offers yet. Buyers show up over the coming weeks.")
                .mbText(.caption, color: MB.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("sale-quiet")
    }

    private var ladder: some View {
        let places: [Int: CGFloat] = positions
        return ZStack(alignment: .topLeading) {
            Capsule().fill(MB.well).frame(width: 4, height: Self.height - 16).offset(x: Self.trackX - 2, y: 8)
            if let topY = places.values.min() {
                Capsule().fill(MB.litBrass).frame(width: 4, height: max(Self.height - 8 - topY, 0)).offset(x: Self.trackX - 2, y: topY)
            }
            worthLine
            if isAuction && listing.reserveMine > 0 { reserveTick }
            ForEach(listing.offers) { (r: SaleSummary.Rung) in
                rung(r, at: places[r.id])
            }
        }
        .frame(maxWidth: .infinity, minHeight: Self.height, maxHeight: Self.height, alignment: .topLeading)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(summaryLabel)
    }

    private var header: some View {
        HStack(alignment: .center, spacing: MB.Space.s) {
            Text(isAuction ? "Bidding" : "Offers").mbText(.cardTitle, color: MB.ink)
            Spacer(minLength: MB.Space.s)
            if isAuction {
                MBRingGauge(value: Double(min(3, listing.round)) / 3, label: "Round", tone: .brass, size: .s28, style: .segments(3))
                Text("Round \(min(3, listing.round)) of 3").mbText(.caption, color: MB.inkSoft)
            } else {
                Text("On the market since " + GameCalendar.dateString(week: listing.since, dayOffset: listing.sinceDay)).mbText(.caption, color: MB.inkSoft)
            }
        }
    }

    private var worthLine: some View {
        let at: CGFloat = y(worth)
        return ZStack(alignment: .topLeading) {
            SaleLadderDash()
                .stroke(MB.gridLine, style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                .frame(height: 1)
                .padding(.leading, Self.trackX + 12)
                .offset(y: at)
            Text("Worth about " + currency.short(worth))
                .mbText(.micro, color: MB.inkFaint)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .offset(y: at - 14)
        }
        .accessibilityHidden(true)
    }

    private var reserveTick: some View {
        let at: CGFloat = y(listing.reserveMine)
        return ZStack(alignment: .topLeading) {
            Rectangle().fill(MB.caution).frame(width: 20, height: 2).offset(x: Self.trackX - 10, y: at)
            Text("Lowest accepted").mbText(.micro, color: MB.caution).offset(x: Self.trackX + 14, y: at - 14)
        }
        .accessibilityHidden(true)
    }

    private func rung(_ r: SaleSummary.Rung, at place: CGFloat?) -> some View {
        let isTop: Bool = r.id == top?.id
        let shown: Double = drawn[r.id] ?? r.priceMine
        return Button { onRung(r) } label: {
            HStack(spacing: MB.Space.m) {
                well(r)
                Text(r.buyer).mbText(.name, color: MB.ink)
                Spacer(minLength: MB.Space.s)
                if isTop { MBStatusPill(text: "Top bid", state: .live).transition(.opacity) }
                MBRollingFigure(value: shown, currency: currency, role: .rowFigure, feedback: false)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(MBPressStyle())
        .padding(.leading, Self.trackX + 24)
        .frame(height: 44)
        .offset(y: (place ?? Self.height) - 22)
        .opacity(place == nil ? 0 : 1)
        .animation(MBMotion.fade, value: isTop)
        .accessibilityLabel("\(r.buyer) offers \(spoken(r.priceMine)), open until \(GameCalendar.dateString(week: r.expiresWeek))")
        .accessibilityAddTraits(.isButton)
    }

    @ViewBuilder private func well(_ r: SaleSummary.Rung) -> some View {
        ZStack {
            Circle().fill(MB.well)
            Circle().strokeBorder(MB.brass.opacity(0.4), lineWidth: MB.Stroke.hair)
            if r.isPlayer {
                MBPortrait(face: nil, name: r.buyer, mood: nil, size: .s, label: r.buyer)
            } else {
                MBIconView(r.icon, size: MB.Icon.m, color: MB.brass)
            }
        }
        .frame(width: 44, height: 44)
    }

    private func spoken(_ v: Double) -> String {
        MBMoneyFormat.parts(v, currency: currency, signed: false, short: false).spoken
    }

    private var summaryLabel: String {
        var s: String = "Bid ladder, \(listing.offers.count) \(listing.offers.count == 1 ? "offer" : "offers")"
        if let top { s += ", top bid \(spoken(top.priceMine)) from \(top.buyer)" }
        return s + ", worth about \(spoken(worth))"
    }

    private func settle() async {
        let live: Set<Int> = Set(listing.offers.map { $0.id })
        var next: [Int: Double] = drawn.filter { live.contains($0.key) }
        let fresh: [SaleSummary.Rung] = listing.offers.filter { next[$0.id] == nil }
        let raised: [SaleSummary.Rung] = listing.offers.filter { (r: SaleSummary.Rung) -> Bool in
            if let old = next[r.id] { return old != r.priceMine }
            return false
        }
        for (i, r) in fresh.enumerated() {
            if i > 0 { try? await Task.sleep(for: .milliseconds(60)) }
            next[r.id] = r.priceMine
            withAnimation(MBMotion.enter) { drawn = next }
        }
        for r in raised {
            next[r.id] = r.priceMine
        }
        if !raised.isEmpty {
            if !fresh.isEmpty { try? await Task.sleep(for: .milliseconds(200)) }
            withAnimation(MBMotion.enter) { drawn = next }
        }
        if drawn.count != next.count { drawn = next }
        if !fresh.isEmpty {
            try? await Task.sleep(for: .milliseconds(400))
            MBHaptics.play(.cardLand)
            MBSound.play(.toast)
        }
        SaleLadderMemory.prices[listing.companyID] = next
    }
}

private struct SaleLadderDash: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.midY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        return p
    }
}

struct CompanySaleSection: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var company: Company
    @State private var sellOpen = false

    private var summary: SaleSummary? {
        let id: Int = company.id
        return (store.summary("sale.\(id)") { (e: GameEngine) -> SaleSummary? in SaleSummary.make(e, companyID: id) }) ?? nil
    }

    var body: some View {
        if let s = summary {
            let cur: Currency = engine.currency(for: company)
            VStack(alignment: .leading, spacing: MB.Space.l) {
                MBHeroFigure(label: "Your part is worth about", amount: s.yourPartWorth, currency: cur,
                             deltaCaption: "\(Int(saturating: s.ownership.rounded()))% of \(s.name)")
                if let l = s.listing {
                    SaleBidLadder(listing: l, worth: s.yourPartWorth, currencyCode: s.currencyCode, currency: cur) { (r: SaleSummary.Rung) in
                        store.push(.buyerTalk(s.companyID, r.id))
                    }
                    .equatable()
                    if l.route == "auction", let top = l.offers.last {
                        Button("Hammer now at " + cur.short(top.priceMine)) {
                            MBHaptics.play(.tick)
                            store.push(.buyerTalk(s.companyID, top.id))
                        }
                        .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                    }
                    Button("Take it off the market") { withdraw(s) }
                        .buttonStyle(MBQuietButtonStyle())
                } else if s.isListedPublic {
                    PublicCompanyCard(engine: engine, company: company)
                } else {
                    Button("Sell company") { MBHaptics.play(.tick); sellOpen = true }
                        .buttonStyle(MBPrimaryButtonStyle(size: .large))
                        .accessibilityIdentifier("sell-open")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
            .mbSheet(isPresented: $sellOpen, detent: .fit) { CompanySellSheet(companyID: company.id).environment(store) }
        }
    }

    private func withdraw(_ s: SaleSummary) {
        MBHaptics.play(.tick)
        store.act { $0.update { st, _, _ in CompanySale.withdraw(&st, companyID: s.companyID) } }
        if CompanySale.listing(store.engine?.state ?? engine.state, companyID: s.companyID) == nil {
            store.show("\(s.name) is off the market.", tone: "n")
        } else {
            MBHaptics.play(.refuse)
            store.show("It could not be taken off the market now.", tone: "warn")
        }
    }
}

struct BuyerTalkSummary: ScreenSummary {
    struct Line: Equatable, Sendable {
        var mine: Bool
        var system: Bool
        var text: String
    }

    var companyID: Int
    var offerID: Int
    var name: String
    var buyer: String
    var isPlayer: Bool
    var ownership: Double
    var stake: Bool
    var wholePrice: Double
    var priceMine: Double
    var note: String
    var expiresWeek: Int
    var patienceLeft: Int
    var loansNotTakenOver: Double
    var staffCount: Int
    var lines: [Line]

    static func make(_ e: GameEngine, companyID: Int, offerID: Int) -> BuyerTalkSummary? {
        guard let co = e.state.company(companyID), let l = CompanySale.listing(e.state, companyID: companyID),
              let o = l.offers.first(where: { $0.id == offerID }) else { return nil }
        let stake: Bool = l.pct < 100
        return BuyerTalkSummary(companyID: companyID, offerID: offerID, name: co.name, buyer: o.buyer, isPlayer: !o.serverID.isEmpty,
                                ownership: co.ownership, stake: stake, wholePrice: o.price, priceMine: stake ? o.price : o.price * co.ownership / 100,
                                note: o.note, expiresWeek: o.expiresWeek, patienceLeft: o.patience,
                                loansNotTakenOver: CompanySale.loansNotTakenOver(e.state, co, data: e.data), staffCount: e.state.staff(of: co).count,
                                lines: o.talk.map { Line(mine: $0.mine, system: $0.system, text: $0.text) })
    }
}

extension MBTalkRouter {
    static func buyerTalk(_ s: BuyerTalkSummary, _ cur: Currency, deal: [MBChatMessage]? = nil) -> MBTalk {
        let id = "buyer.\(s.companyID).\(s.offerID)"
        let party = MBTalkParty(name: s.buyer, role: s.isPlayer ? "Player" : "Buyer", face: nil, crest: nil,
                                icon: s.isPlayer ? nil : EmpireBuyerGlyph.icon(forBuyer: s.buyer))
        var messages: [MBChatMessage]
        if let deal, deal.contains(where: { (m: MBChatMessage) -> Bool in m.kind == .offer }) {
            messages = deal
        } else {
            messages = [
                MBChatMessage(id: "\(id).hello", kind: .theirs, sender: party, text: "We would like to buy \(s.name)."),
                offerCard(id: "\(id).offer", s, price: s.priceMine, cur, party: party),
            ]
        }
        messages += consequenceLines(id: id, s, cur)
        for (i, l) in s.lines.enumerated() {
            let kind: MBChatMessage.Kind = l.system ? .system : (l.mine ? .yours : .theirs)
            messages.append(MBChatMessage(id: "\(id).talk\(i)", kind: kind, sender: kind == .theirs ? party : nil, text: l.text))
        }
        return MBTalk(id: id, kind: .buyer, party: party, title: "Sell \(s.name)", status: .needsAnswer, messages: messages,
                      options: buyerOptions(s, cur), route: .buyerTalk(s.companyID, s.offerID))
    }

    static func offerCard(id: String, _ s: BuyerTalkSummary, price: Double, _ cur: Currency, party: MBTalkParty) -> MBChatMessage {
        let symbol: String = MBMoneyFormat.parts(price, currency: cur, signed: false, short: false).symbol
        let details: [MBChatOffer.Detail] = [
            MBChatOffer.Detail(label: "Open until", value: GameCalendar.dateString(week: s.expiresWeek)),
            MBChatOffer.Detail(label: "Note", value: s.note),
        ]
        let offer = MBChatOffer(kindLine: "Offer from \(s.buyer)", amount: price, symbol: symbol, details: details, termTotal: 3, termDone: s.patienceLeft)
        return MBChatMessage(id: id, kind: .offer, sender: party, offer: offer)
    }

    static func consequenceLines(id: String, _ s: BuyerTalkSummary, _ cur: Currency) -> [MBChatMessage] {
        var lines: [String] = ["The company's staff (\(s.staffCount.peopleText)) leave your payroll. Gains are taxed. This cannot be undone."]
        if s.loansNotTakenOver > 0 {
            lines.append("The buyer does not take over \(cur.short(s.loansNotTakenOver)) of the company's loans. They are repaid out of the sale.")
        }
        return lines.enumerated().map { (i: Int, t: String) -> MBChatMessage in
            MBChatMessage(id: "\(id).effect\(i)", kind: .system, text: t)
        }
    }

    static func buyerOptions(_ s: BuyerTalkSummary, _ cur: Currency, skipping: Set<String> = []) -> [MBChatOption] {
        let all: [MBChatOption] = [
            MBChatOption(id: "sell", title: "Sell for \(cur.short(s.priceMine))", role: .positive, holds: true),
            MBChatOption(id: "name", title: "Name your price", role: .neutral),
            MBChatOption(id: "staff", title: "What happens to my staff?", role: .neutral),
            MBChatOption(id: "pay", title: "How would you pay?", role: .neutral),
            MBChatOption(id: "decline", title: "Decline", role: .refusal),
        ]
        return all.filter { !skipping.contains($0.id) }
    }

    static func priceOptions(_ s: BuyerTalkSummary, _ cur: Currency) -> [MBChatOption] {
        let mine: Double = s.stake ? 1 : s.ownership / 100
        return [0.03, 0.08, 0.15].map { (f: Double) -> MBChatOption in
            let whole: Double = (s.wholePrice * (1 + f) / 1000).rounded() * 1000
            return MBChatOption(id: "up\(Int(saturating: (f * 100).rounded()))", title: "+\(Int(saturating: (f * 100).rounded()))%",
                                consequence: "Ask \(cur.short(whole * mine)) for your share", role: .neutral)
        }
    }
}

struct BuyerTalkSheet: View {
    @Environment(GameStore.self) var store
    @Environment(MBEventCenter.self) private var events
    @Environment(OnlineSession.self) private var online
    var companyID: Int
    var offerID: Int
    @State private var asked: Set<String> = []
    @State private var deal: ServerChatThread?
    @State private var dealChecked = false

    var body: some View {
        if let e = store.engine, let co = e.state.company(companyID), let s = BuyerTalkSummary.make(e, companyID: companyID, offerID: offerID) {
            let cur: Currency = e.currency(for: co)
            if s.isPlayer, !dealChecked {
                MBGround().ignoresSafeArea().task { await openDeal(s) }
            } else {
                MBChatScreen(talk: MBTalkRouter.buyerTalk(s, cur, deal: deal?.messages), onAnswer: { (o: MBChatOption) -> MBTalkStep? in answer(o, s, cur) },
                             live: deal.map { (t: ServerChatThread) -> MBTalk in MBTalkRouter.buyerTalk(s, cur, deal: t.messages) })
                    .onAppear { deal?.open() }
                    .onDisappear { deal?.close() }
            }
        } else {
            ZStack {
                MBGround().ignoresSafeArea()
                MBEmptyState.nothingYet(title: "This buyer has left.", action: nil)
            }
        }
    }

    private func openDeal(_ s: BuyerTalkSummary) async {
        if let id = serverID(s), !id.isEmpty, let me = online.accountID {
            let t = ServerChatThread(thread: .deal(id), me: me, other: "", otherName: s.buyer)
            await t.fetch()
            deal = t
        }
        dealChecked = true
    }

    private func line(_ id: String, _ kind: MBChatMessage.Kind, _ s: BuyerTalkSummary, _ text: String) -> MBChatMessage {
        let party = MBTalkParty(name: s.buyer, role: s.isPlayer ? "Player" : "Buyer", face: nil, crest: nil,
                                icon: s.isPlayer ? nil : EmpireBuyerGlyph.icon(forBuyer: s.buyer))
        return MBChatMessage(id: "buyer.\(s.companyID).\(s.offerID).\(id)", kind: kind, sender: kind == .theirs ? party : nil, text: text)
    }

    private func latestReply(_ s: BuyerTalkSummary, fallback: String) -> String {
        guard let e = store.engine, let fresh = BuyerTalkSummary.make(e, companyID: s.companyID, offerID: s.offerID),
              let last = fresh.lines.last(where: { !$0.mine }) else { return fallback }
        return last.text
    }

    private func answer(_ o: MBChatOption, _ s: BuyerTalkSummary, _ cur: Currency) -> MBTalkStep? {
        let id: String = UUID().uuidString
        let again = MBTalkStep(messages: [], options: MBTalkRouter.buyerOptions(s, cur, skipping: asked), status: .needsAnswer)
        switch o.id {
        case "staff", "pay":
            store.act { $0.askBuyer(companyID: s.companyID, offerID: s.offerID, question: o.id) }
            MBHaptics.play(.tick)
            asked.insert(o.id)
            let reply: String = latestReply(s, fallback: "We will see to it.")
            return MBTalkStep(messages: [line(id, .theirs, s, reply)], options: MBTalkRouter.buyerOptions(s, cur, skipping: asked), status: .needsAnswer)
        case "name":
            return MBTalkStep(messages: [], options: MBTalkRouter.priceOptions(s, cur), status: .needsAnswer)
        case "decline":
            decline(s)
            return MBTalkStep(messages: [line(id, .system, s, "You declined the offer from \(s.buyer).")], options: [], status: .closed)
        case "sell":
            return sell(s, cur, id: id) ?? again
        default:
            guard o.id.hasPrefix("up"), let pct = Double(o.id.dropFirst(2)) else { return again }
            return counter(s, cur, factor: pct / 100, id: id)
        }
    }

    private func counter(_ s: BuyerTalkSummary, _ cur: Currency, factor: Double, id: String) -> MBTalkStep {
        let whole: Double = (s.wholePrice * (1 + factor) / 1000).rounded() * 1000
        let mine: Double = s.stake ? 1 : s.ownership / 100
        let result: CompanySale.TalkResult = store.act({ $0.counterBuyer(companyID: s.companyID, offerID: s.offerID, price: whole) }) ?? .unchanged
        let party = MBTalkParty(name: s.buyer, role: s.isPlayer ? "Player" : "Buyer", face: nil, crest: nil,
                                icon: s.isPlayer ? nil : EmpireBuyerGlyph.icon(forBuyer: s.buyer))
        switch result {
        case .agreed(let p), .stretched(let p):
            var next: BuyerTalkSummary = s
            next.priceMine = p * mine
            next.wholePrice = p
            var said: String = "Agreed. \(cur.short(p * mine)) for your share."
            if case .stretched = result {
                MBHaptics.play(.tick)
                said = "They stretch to \(cur.short(p * mine)) and no further."
                store.show(said, tone: "n")
            } else {
                store.show("\(s.buyer) agrees to \(cur.short(p * mine)).", tone: "good")
            }
            let card: MBChatMessage = MBTalkRouter.offerCard(id: "buyer.\(s.companyID).\(s.offerID).\(id)", next, price: p * mine, cur, party: party)
            return MBTalkStep(messages: [line(id + "t", .theirs, s, said), card], options: MBTalkRouter.buyerOptions(next, cur, skipping: asked), status: .needsAnswer)
        case .refused:
            MBHaptics.play(.refuse)
            return MBTalkStep(messages: [line(id, .theirs, s, "That is far above what it is worth to us.")],
                              options: MBTalkRouter.buyerOptions(s, cur, skipping: asked), status: .needsAnswer)
        case .walkedAway:
            MBHaptics.play(.refuse)
            store.show("\(s.buyer) walked away.", tone: "bad")
            return MBTalkStep(messages: [line(id, .theirs, s, latestReply(s, fallback: "This is too much. We are done.")),
                                         line(id + "s", .system, s, "\(s.buyer) walked away.")], options: [], status: .closed)
        case .unchanged:
            return MBTalkStep(messages: [line(id, .system, s, "That is what they offered (\(cur.short(s.priceMine))). Sign, or ask for more.")],
                              options: MBTalkRouter.buyerOptions(s, cur, skipping: asked), status: .needsAnswer)
        }
    }

    private func decline(_ s: BuyerTalkSummary) {
        let told: Bool = store.settle(store.act { $0.declineSaleOffer(companyID: s.companyID, offerID: s.offerID) }, "Offer from \(s.buyer) declined.", same: "That offer had already gone.", tone: "n")
        MBHaptics.play(.tick)
        guard told, s.isPlayer, let serverID = serverID(s) else { return }
        Task { @MainActor in _ = await OnlineActions.shared.perform(Self.answerSpec(serverID, accepted: false, buyer: s.buyer)) }
    }

    private static func answerSpec(_ serverID: String, accepted: Bool, buyer: String) -> WriteSpec {
        WriteSpec(op: "answer_company_offer", args: ["p_offer": .string(serverID), "p_accept": .bool(accepted)], label: "Answer " + buyer,
                  scope: "company-offer:" + serverID, overlay: nil, needsLiveLink: true, timeToLive: nil, expect: nil)
    }

    private func serverID(_ s: BuyerTalkSummary) -> String? {
        guard let e = store.engine else { return nil }
        return CompanySale.listing(e.state, companyID: s.companyID)?.offers.first(where: { $0.id == s.offerID })?.serverID
    }

    private func sell(_ s: BuyerTalkSummary, _ cur: Currency, id: String) -> MBTalkStep? {
        guard let e = store.engine else { return nil }
        if let serverID = serverID(s), !serverID.isEmpty {
            acceptOnline(s, serverID: serverID)
            return MBTalkStep(messages: [line(id, .system, s, "Your answer has gone to \(s.buyer).")], options: [], status: .resolved)
        }
        let alone: Bool = e.boardVote(kind: "sell", companyID: s.companyID).pushedThroughAlone
        let soldPct: Int = CompanySale.listing(e.state, companyID: s.companyID)?.pct ?? 0
        let cid: Int = s.companyID
        let oid: Int = s.offerID
        let got: Double? = store.act { (g: inout GameEngine) -> Double? in
            var r: Double?
            g.update { st, data, ctx in r = CompanySale.accept(&st, companyID: cid, offerID: oid, data: data, context: ctx) }
            return r
        } ?? nil
        let after: GameState? = store.engine?.state
        let done: Bool = s.stake ? (after.map { CompanySale.listing($0, companyID: cid) == nil } ?? false) : after?.company(cid)?.status == .sold
        guard done else {
            MBHaptics.play(.refuse)
            store.show("The sale did not go through: the other owners may be blocking it.", tone: "warn")
            return MBTalkStep(messages: [line(id, .system, s, "The sale did not go through.")], options: MBTalkRouter.buyerOptions(s, cur, skipping: asked), status: .needsAnswer)
        }
        if alone { store.act { $0.recordPushedThrough(companyID: cid) } }
        if s.stake {
            store.show("\(soldPct)% of \(s.name) is sold to \(s.buyer).", tone: "good")
        }
        postSold(s, cur, proceeds: got ?? s.priceMine, engine: e)
        return MBTalkStep(messages: [line(id, .system, s, "Sold to \(s.buyer).")], options: [], status: .resolved)
    }

    private func postSold(_ s: BuyerTalkSummary, _ cur: Currency, proceeds: Double, engine e: GameEngine) {
        let net: Double = max(0, proceeds - s.loansNotTakenOver)
        events.post(MBEvent(id: "sold-\(s.companyID)-\(e.state.week)", level: .moment, family: .dealSigned, title: "Company sold",
                            text: "\(s.name) is sold to \(s.buyer). You keep \(cur.short(net)) after the company's loans.",
                            amount: proceeds, currencyCode: cur.country.currencyCode, companyID: s.companyID, face: nil,
                            crest: EmpireArt.company(s.companyID, in: e), layout: .sale, seal: "Sold", painting: "moment.sold",
                            feel: .sealThud, sound: .stamp, link: nil, choices: [], messageID: nil))
    }

    private func acceptOnline(_ s: BuyerTalkSummary, serverID: String) {
        Task { @MainActor in
            MBHaptics.play(.pressMain)
            guard case .done(let answer) = await OnlineActions.shared.perform(Self.answerSpec(serverID, accepted: true, buyer: s.buyer)) else { return }
            PlayerDealsStore.shared.sync(store)
            if answer.raw["status"].string == "buyer_short" || answer.raw.string == "buyer_short" {
                MBHaptics.play(.refuse)
                store.show("\(s.buyer) no longer has the cash for this, so the offer has failed. Nothing was sold.", tone: "warn")
                store.act { $0.update { st, _, _ in CompanySale.decline(&st, companyID: s.companyID, offerID: s.offerID) } }
                return
            }
            store.show("\(s.name) is sold to \(s.buyer). The money and the hand-over come through within a couple of minutes.", tone: "good")
        }
    }
}
