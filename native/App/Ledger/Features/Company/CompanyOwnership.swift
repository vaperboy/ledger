import SwiftUI
import GameCore
import Countries
import Events
import Businesses
import Simulation

struct OwnershipSummary: ScreenSummary {
    struct HolderLine: Identifiable, Equatable, Sendable {
        var id: String { name }
        var name: String
        var percent: Double
        var profileWord: String
        var mood: Double
        var moodWord: String
        var boardSeat: Bool
        var buyBackPrice: Double?
    }

    var youPercent: Double
    var power: String
    var boardSeats: Int
    var holders: [HolderLine]
    var value: Double
    var listed: Bool
    var policy: String
    var canInvite: Bool
    var lastEvent: String

    var paysOwners: Bool { !listed && youPercent < 100 && !holders.isEmpty }

    static func make(_ e: GameEngine, companyID: Int) -> OwnershipSummary {
        let you = e.state.company(companyID)?.ownership ?? 100
        let owners = e.owners(companyID: companyID).sorted { $0.pct > $1.pct }
        let lines = owners.map { h in
            HolderLine(name: h.name, percent: h.pct, profileWord: Shareholders.profileNames[h.profile] ?? "", mood: h.mood / 100, moodWord: h.moodWord, boardSeat: h.boardSeat, buyBackPrice: e.buyBackPrice(companyID: companyID, holder: h.name))
        }
        return OwnershipSummary(
            youPercent: you,
            power: e.ownersPower(companyID: companyID)?.text ?? "",
            boardSeats: lines.filter { $0.boardSeat }.count,
            holders: lines,
            value: e.state.company(companyID).map { Valuation.companyValue($0, state: e.state, trades: e.data.catalog) } ?? 0,
            listed: e.isListed(companyID: companyID),
            policy: e.dividendPolicy(companyID: companyID),
            canInvite: e.jvCanStart(companyID: companyID),
            lastEvent: e.shareEvents(companyID: companyID).first.map { (v: ShareEvent) -> String in ShareWords.title(v) } ?? "Nothing yet"
        )
    }
}

enum OwnerBuyBack {
    @MainActor static func ask(store: GameStore, companyID: Int, holder: String, percent: Double, price: Double, currency: Currency, done: @escaping () -> Void) -> PendingAction {
        PendingAction(title: "Buy back \(holder)'s \(Figures.percentPoints(percent, decimals: 1))?", message: "\(currency.amount(price)) from your own cash. Their votes and dividends come back to you.", button: "Buy back", amount: price, currency: currency) {
            let ok = store.act { $0.buyBackStake(companyID: companyID, holder: holder) } ?? false
            guard ok else {
                MBHaptics.play(.refuse)
                store.show("Not enough cash, or they will not sell now.", tone: "warn")
                return
            }
            MBHaptics.play(.sealThud)
            MBSound.play(.stamp)
            done()
            store.show("You bought back \(holder)'s \(Figures.percentPoints(percent, decimals: 0)).", tone: "good")
        }
    }
}

struct OwnerActionRow<Trailing: View>: View {
    var icon: MBIcon
    var title: String
    var detail: String
    var chevron: Bool = true
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        MBRow(title: title, subtitle: detail, chevron: chevron, leading: { MBIconView(icon, size: MB.Icon.m, color: MB.brass) }, trailing: trailing)
    }
}

extension OwnerActionRow where Trailing == EmptyView {
    init(icon: MBIcon, title: String, detail: String, chevron: Bool = true) {
        self.init(icon: icon, title: title, detail: detail, chevron: chevron, trailing: { EmptyView() })
    }
}

struct OwnerInviteRow: View {
    @Environment(GameStore.self) var store
    @Environment(OnlineSession.self) private var online: OnlineSession?
    var companyID: Int
    var title: String
    var detail: String
    @State private var inviteOpen = false

    var body: some View {
        if let online, store.levelOpen(.jointVentures) {
            Button { MBHaptics.play(.tick); inviteOpen = true } label: {
                OwnerActionRow(icon: .personPlus, title: title, detail: detail)
            }
            .buttonStyle(MBRowButtonStyle())
            .accessibilityIdentifier("owners-invite")
            .navigationDestination(isPresented: $inviteOpen) { JVInvitePage(companyID: companyID).environment(store).environment(online) }
        }
    }
}

struct CompanyOwnershipSection: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var company: Company
    var titled: Bool = true
    var open: (OwnerPage) -> Void
    @State private var pending: PendingAction?
    @State private var gone: Set<String> = []
    @State private var highlight: String?

    var body: some View {
        let id = company.id
        let cur = engine.currency(for: company)
        let s = store.summary("ownership.\(id)") { OwnershipSummary.make($0, companyID: id) } ?? OwnershipSummary.make(engine, companyID: id)
        let live = s.holders.filter { !gone.contains($0.name) }
        let asks: [GroupDealsSummary.Ask] = GroupDealsSummary.make(engine, memberIDs: [id]).asks
        VStack(alignment: .leading, spacing: MB.Space.m) {
            if titled {
                Text("Owners \u{00B7} \(company.name)").mbText(.cardTitle, color: MB.ink).fixedSize(horizontal: false, vertical: true)
            }
            if live.isEmpty {
                sole(s, asks: asks, cur: cur)
            } else {
                stakes(s, live: live)
            }
            ForEach(asks) { (a: GroupDealsSummary.Ask) in offerBar(a) }
            actions(s, live: live, asks: asks, cur: cur)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbConfirm($pending)
    }

    @ViewBuilder private func sole(_ s: OwnershipSummary, asks: [GroupDealsSummary.Ask], cur: Currency) -> some View {
        let trade = engine.tradeInfo(companyID: company.id)
        let premises = engine.state.premises(of: company)
        let kind: String? = premises.kind ?? trade?.premisesKind
        let size: Double = premises.squareMetres > 0 ? premises.squareMetres : (trade?.premisesM2 ?? 0)
        MBArt(TradeArt.hero(tradeID: company.type, premisesKind: kind, squareMetres: size, companyID: company.id))
            .frame(maxWidth: .infinity)
            .frame(height: 120)
            .clipShape(RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous))
            .accessibilityHidden(true)
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text("You own all of it.").mbText(.pageTitle, color: MB.ink).fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("empty-owners")
            if asks.isEmpty {
                Text("No offers right now. New ones show up here.").mbText(.body, color: MB.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("empty-offers")
            }
        }
        OwnerWorth(value: s.value, worth: engine.companyWorth(companyID: company.id), currency: cur)
    }

    private func offerBar(_ a: GroupDealsSummary.Ask) -> some View {
        let look: PlayerLook = PlayerLook.forBackground(id: PlayerLook.equippedBackgroundID())
        return Button { MBHaptics.play(.tick); open(.offer(a.id)) } label: {
            HStack(spacing: MB.Space.m) {
                OwnerFace(name: a.sender, isYou: false)
                Text(a.title).mbText(.bodyStrong, color: look.buttonInk).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: MB.Space.s)
                Text("Answer").mbText(.buttonS, color: look.button)
                    .padding(.horizontal, MB.Space.l)
                    .frame(minHeight: MB.Space.touch)
                    .background(Capsule().fill(look.buttonInk))
            }
            .padding(MB.Space.m)
            .background(RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous).fill(look.button))
        }
        .buttonStyle(MBScalePressStyle())
        .accessibilityIdentifier("owners-offer")
    }

    @ViewBuilder private func stakes(_ s: OwnershipSummary, live: [OwnershipSummary.HolderLine]) -> some View {
        let bought: Double = s.holders.filter { gone.contains($0.name) }.reduce(0) { $0 + $1.percent }
        let youPercent: Double = s.youPercent + bought
        let parts: [OwnerPart] = [OwnerPart(id: "you", name: "You", percent: youPercent)]
            + live.map { (h: OwnershipSummary.HolderLine) -> OwnerPart in OwnerPart(id: h.name, name: h.name, percent: h.percent) }
        let accent: Color = PlayerLook.forBackground(id: PlayerLook.equippedBackgroundID()).accent
        let ring = OwnerRing(parts: parts, accent: accent, highlight: highlight, centre: Figures.percentPoints(youPercent, decimals: 0), caption: "yours")
        let people = VStack(alignment: .leading, spacing: MB.Space.m) {
            OwnerPersonRow(name: "You", isYou: true, colour: OwnerStake.colour(0, accent: accent),
                           line: "\(Figures.percentPoints(youPercent, decimals: 0)), \(store.compact(s.value * youPercent / 100))")
            ForEach(Array(live.enumerated()), id: \.element.id) { (n: Int, h: OwnershipSummary.HolderLine) in
                OwnerPersonRow(name: h.name, isYou: false, colour: OwnerStake.colour(n + 1, accent: accent),
                               line: "\(Figures.percentPoints(h.percent, decimals: 0)), \(store.compact(s.value * h.percent / 100))",
                               detail: detail(h))
                    .transition(.opacity.combined(with: .offset(x: 24)))
            }
        }
        .animation(MBMotion.exit, value: live.map { $0.name })
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: MB.Space.l) { ring; people.frame(minWidth: 170, alignment: .leading) }
            VStack(alignment: .leading, spacing: MB.Space.m) { ring.frame(maxWidth: .infinity); people }
        }
        .animation(MBMotion.gauge, value: highlight)
        Text(s.boardSeats > 0 ? "\(s.power) Board seats: \(s.boardSeats)." : s.power).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
    }

    private func detail(_ h: OwnershipSummary.HolderLine) -> String {
        [h.profileWord, h.moodWord, h.boardSeat ? "board seat" : ""].filter { (t: String) -> Bool in !t.isEmpty }.joined(separator: " \u{00B7} ")
    }

    private func actions(_ s: OwnershipSummary, live: [OwnershipSummary.HolderLine], asks: [GroupDealsSummary.Ask], cur: Currency) -> some View {
        let id: Int = company.id
        let sale: SaleSummary? = SaleSummary.make(engine, companyID: id)
        return MBRowStack {
            if s.listed {
                link(.exchange(id), icon: .chartUp, title: "On the stock exchange", detail: "Share price and results", identifier: "owners-public")
            }
            if let sale, sale.isListedInMarketplace && !sale.isListedPublic {
                Button { MBHaptics.play(.tick); store.openApp(.marketplace) } label: {
                    OwnerActionRow(icon: .handshake, title: "For sale in Marketplace", detail: "Bids arrive there")
                }
                .buttonStyle(MBRowButtonStyle())
                .accessibilityIdentifier("sell-open-marketplace")
            }
            if s.paysOwners && !live.isEmpty {
                link(.pay(id), icon: .gift, title: "Pay to owners", detail: DividendWords.headline(s.policy), identifier: "owners-pay")
            }
            link(.sell(id), icon: .handshake, title: "Sell a part", detail: "Keep control above \(Figures.percentPoints(PublicRules.controlAbove, decimals: 0))", identifier: "owners-sell-part")
            if !live.isEmpty && engine.isFranchisor(companyID: id) {
                FranchisingEntry(companyID: id)
            }
            ForEach(live.filter { (h: OwnershipSummary.HolderLine) -> Bool in h.buyBackPrice != nil }) { (h: OwnershipSummary.HolderLine) in
                buyRow(h, ask: asks.first { (a: GroupDealsSummary.Ask) -> Bool in a.sender == h.name }, cur: cur)
            }
            if s.canInvite {
                OwnerInviteRow(companyID: id, title: "Invite a friend", detail: "To own a part")
            }
            link(.more(id), icon: .list, title: "More", detail: live.isEmpty ? "Sell it all, franchise, guests" : "Sell it all, history, guests", identifier: "owners-more")
        }
    }

    private func link(_ page: OwnerPage, icon: MBIcon, title: String, detail: String, identifier: String) -> some View {
        Button { MBHaptics.play(.tick); open(page) } label: {
            OwnerActionRow(icon: icon, title: title, detail: detail)
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityIdentifier(identifier)
    }

    @ViewBuilder private func buyRow(_ h: OwnershipSummary.HolderLine, ask: GroupDealsSummary.Ask?, cur: Currency) -> some View {
        let id: Int = company.id
        if let p = h.buyBackPrice {
            HStack(spacing: MB.Space.m) {
                OwnerActionRow(icon: .plus, title: "Buy \(h.name) out", detail: "Costs \(cur.compact(p))", chevron: false)
                if let ask {
                    Button("Answer") { MBHaptics.play(.tick); open(.offer(ask.id)) }
                        .buttonStyle(MBSecondaryButtonStyle(size: .small))
                } else {
                    Button("Buy back") {
                        pending = OwnerBuyBack.ask(store: store, companyID: id, holder: h.name, percent: h.percent, price: p, currency: cur) {
                            highlight = "you"
                            withAnimation(MBMotion.gauge.delay(MBMotion.quick)) { _ = gone.insert(h.name) }
                            Task { @MainActor in
                                try? await Task.sleep(nanoseconds: 1_200_000_000)
                                highlight = nil
                            }
                        }
                    }
                    .buttonStyle(MBSecondaryButtonStyle(size: .small))
                    .accessibilityLabel("Buy back \(h.name) for \(cur.compact(p))")
                }
            }
        }
    }
}

struct OwnerWorth: View {
    var value: Double
    var worth: CompanyWorthParts?
    var currency: Currency

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Why it is worth \(currency.amount(value))").mbText(.bodyStrong, color: MB.ink).fixedSize(horizontal: false, vertical: true)
            if let worth { CompanyWorthRow(worth: worth, currency: currency) }
        }
    }
}

struct OwnershipMorePage: View {
    @Environment(GameStore.self) var store
    var companyID: Int
    @State private var page: OwnerPage?

    var body: some View {
        LookPage(title: "More", detail: store.engine?.state.company(companyID)?.name ?? "") {
            if let e = store.engine, let co = e.state.company(companyID) {
                content(e, co)
            }
        }
        .navigationDestination(item: $page) { (p: OwnerPage) in OwnerPageView(page: p).environment(store) }
    }

    private func content(_ e: GameEngine, _ co: Company) -> some View {
        let s: OwnershipSummary = OwnershipSummary.make(e, companyID: co.id)
        let cur: Currency = e.currency(for: co)
        let sale: SaleSummary? = SaleSummary.make(e, companyID: co.id)
        return VStack(alignment: .leading, spacing: MB.Space.gutter) {
            Text("Everything else about owning it.").mbText(.pageTitle, color: MB.ink).fixedSize(horizontal: false, vertical: true)
            MBRowStack {
                if let sale, !sale.isListedPublic && !sale.isListedInMarketplace {
                    NavigationLink {
                        CompanySalePage(companyID: co.id).environment(store)
                    } label: {
                        OwnerActionRow(icon: .handshake, title: "Sell the company",
                                       detail: sale.ownership < 99.99 ? "You get your \(Figures.percentPoints(sale.ownership, decimals: 0)) of the price" : "Worth about \(cur.amount(sale.value))")
                    }
                    .buttonStyle(MBRowButtonStyle())
                    .accessibilityIdentifier("sell-open")
                }
                if s.youPercent >= 99.99 || !e.isFranchisor(companyID: co.id) {
                    FranchisingEntry(companyID: co.id)
                }
                Button { MBHaptics.play(.tick); page = .history(co.id) } label: {
                    OwnerActionRow(icon: .list, title: "What happened to the shares", detail: s.lastEvent)
                }
                .buttonStyle(MBRowButtonStyle())
                .accessibilityIdentifier("owners-history")
            }
            if !s.holders.isEmpty {
                OwnerWorth(value: s.value, worth: e.companyWorth(companyID: co.id), currency: cur)
            }
            HostingSection(engine: e)
            if e.hostingVenues.isEmpty {
                Text("A yacht or another fine place of your own lets you host a deal.").mbText(.caption, color: MB.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

struct OwnerOfferPage: View {
    @Environment(GameStore.self) var store
    @Environment(\.dismiss) private var dismiss
    var messageID: Int
    @State private var picked: Int?

    private var message: Message? {
        store.engine?.state.messages.first { (m: Message) -> Bool in m.id == messageID && m.status == "open" }
    }

    var body: some View {
        LookPage(title: "An offer", detail: message.flatMap { (m: Message) -> String? in store.engine?.state.company(m.companyID)?.name } ?? "") {
            if let e = store.engine, let m = message {
                content(e, m)
            } else {
                Text("That offer has already gone.").mbText(.body, color: MB.inkSoft)
            }
        }
    }

    private func content(_ e: GameEngine, _ m: Message) -> some View {
        let labels: [String] = m.options.map { (o: JSONValue) -> String in e.displayText(o["l"].string, companyID: m.companyID) }
        let last: String = picked.map { (i: Int) -> String in DecisionConfirm.confirmation(for: m, option: i).irreversible ? "This cannot be undone. " : "" } ?? ""
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            HStack(alignment: .top, spacing: MB.Space.m) {
                OwnerFace(name: m.from, isYou: false)
                Text(e.displayText(m.body, companyID: m.companyID)).mbText(.body, color: MB.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .mbCard(lift: .flat)
            }
            Text(e.displayText(m.title, companyID: m.companyID)).mbText(.pageTitle, color: MB.ink)
                .fixedSize(horizontal: false, vertical: true)
            if let week = m.expiresWeek {
                Text("Answer before \(GameCalendar.dateString(week: week)).").mbText(.caption, color: MB.inkSoft)
            }
            ForEach(Array(labels.enumerated()), id: \.offset) { (p: (offset: Int, element: String)) in
                choice(p.offset, p.element)
            }
            Button { answer(m) } label: {
                Text(picked.map { (i: Int) -> String in labels.indices.contains(i) ? labels[i] : "Pick an answer" } ?? "Pick an answer").frame(maxWidth: .infinity)
            }
            .buttonStyle(MBPrimaryButtonStyle(size: .large))
            .disabled(picked == nil)
            .accessibilityIdentifier("offer-answer")
            Text(last + "You have \(store.amount(e.state.cash)).").mbText(.caption, color: MB.inkSoft)
                .frame(maxWidth: .infinity)
                .multilineTextAlignment(.center)
        }
    }

    private func choice(_ i: Int, _ label: String) -> some View {
        Button {
            MBHaptics.play(.select)
            picked = i
        } label: {
            MBRow(title: label, leading: { MBIconView(picked == i ? .check : .minus, size: MB.Icon.m, color: MB.brass) }, trailing: { EmptyView() })
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityAddTraits(picked == i ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("group-deal-\(i)")
    }

    private func answer(_ m: Message) {
        guard let i = picked, m.options.indices.contains(i), let e = store.engine else { return }
        let label: String = e.displayText(m.options[i]["l"].string, companyID: m.companyID)
        if store.answer(messageID: messageID, option: i) {
            MBHaptics.play(.outcomeGood)
            store.show(label + ".", tone: "good")
            dismiss()
        } else {
            MBHaptics.play(.outcomeBad)
            store.show("That offer has already gone.", tone: "warn")
        }
    }
}

enum ShareWords {
    static func title(_ v: ShareEvent) -> String {
        let part: String = Figures.percentPoints(v.percent, decimals: 1)
        switch v.kind {
        case .invited: return "You offered \(v.name) \(part)"
        case .newShares: return "\(v.name) got \(part) in new shares"
        case .youSold:
            if v.name == PublicCompany.investors { return "You went public with \(part)" }
            return v.amount > 0 ? "You sold \(part) to \(v.name)" : "You gave \(v.name) \(part)"
        case .holderSold: return "\(v.from) sold \(part) to \(v.name)"
        case .boughtBack: return "You bought \(part) back from \(v.name)"
        case .companySold: return "The company was sold to \(v.name)"
        }
    }

    static func date(week: Int, day: Int) -> String {
        let d: GameCalendar.Date = GameCalendar.date(week: week, dayOffset: day)
        return "\(d.day) \(GameCalendar.monthNames[d.month]) \(d.year)"
    }
}

struct ShareHistoryPage: View {
    @Environment(GameStore.self) var store
    var companyID: Int

    var body: some View {
        let co: Company? = store.engine?.state.company(companyID)
        let events: [ShareEvent] = store.engine?.shareEvents(companyID: companyID) ?? []
        LookPage(title: "Share history", detail: co?.name ?? "") {
            if events.isEmpty {
                Text("Nothing has happened to the shares yet.").mbText(.body, color: MB.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("empty-share-history")
            } else {
                MBRowStack {
                    ForEach(events) { (v: ShareEvent) in row(v, co: co) }
                }
            }
        }
    }

    private func row(_ v: ShareEvent, co: Company?) -> some View {
        let money: String = v.amount > 0 ? co.map { (c: Company) -> String in store.compact(v.amount, in: c) } ?? "" : ""
        return MBRow(title: ShareWords.title(v), subtitle: ShareWords.date(week: v.week, day: v.day), leading: { MBIconView(icon(v.kind), size: MB.Icon.m, color: MB.brass) }, trailing: {
            Text(money).mbText(.rowFigure, color: MB.ink).monospacedDigit()
        })
    }

    private func icon(_ k: ShareEvent.Kind) -> MBIcon {
        switch k {
        case .invited: return .personPlus
        case .newShares: return .plus
        case .youSold: return .coinIn
        case .holderSold: return .exchange
        case .boughtBack: return .coinOut
        case .companySold: return .handshake
        }
    }
}
