import SwiftUI
import Countries
import Simulation
import OnlineLogic

struct AuctionStance: Equatable {
    var text: String
    var state: MBStatusPill.State
}

struct AuctionCardInfo: Equatable, Identifiable {
    var id: String
    var item: ArtifactItem
    var title: String
    var rarity: BoxRarity?
    var price: Double
    var bids: Int
    var endsAt: Double
    var stance: AuctionStance?
    var canBuyNow: Bool
    var reserveText: String?
}

struct AuctionsSummary: Equatable {
    var live: [AuctionCardInfo] = []
    var leading: [AuctionCardInfo] = []
    var outbid: [AuctionCardInfo] = []
    var selling: [AuctionCardInfo] = []
    var ended: [AuctionCardInfo] = []

    var hasMine: Bool { !(leading.isEmpty && outbid.isEmpty && selling.isEmpty && ended.isEmpty) }

    @MainActor static func make(_ all: [Auction], rate: Double, now: Double) -> AuctionsSummary {
        let me: String = GoldVault.meID
        let bid: (Auction) -> Bool = { (a: Auction) -> Bool in a.bids.contains { (b: AuctionBid) -> Bool in b.bidder == me } }
        let info: (Auction) -> AuctionCardInfo = { (a: Auction) -> AuctionCardInfo in card(a, rate: rate, now: now) }
        var s = AuctionsSummary()
        s.live = all.filter { (a: Auction) -> Bool in a.status == .live && a.endsAt > now && a.seller != me }.sorted { $0.endsAt < $1.endsAt }.map(info)
        s.leading = all.filter { $0.status == .live && $0.leader == me }.map(info)
        s.outbid = all.filter { (a: Auction) -> Bool in a.status == .live && a.leader != me && a.seller != me && bid(a) }.map(info)
        s.selling = all.filter { $0.status == .live && $0.seller == me }.map(info)
        s.ended = all.filter { (a: Auction) -> Bool in a.status != .live && (a.seller == me || bid(a)) }.sorted { $0.endsAt > $1.endsAt }.map(info)
        return s
    }

    @MainActor private static func card(_ a: Auction, rate: Double, now: Double) -> AuctionCardInfo {
        let def: ArtifactDef? = ArtifactCatalog.def(a.item.defID)
        let cardDef: CardDef? = CardCatalog.def(forItem: a.item.id)
        let price: Int = a.status == .sold ? (a.soldFor ?? a.currentPrice) : a.currentPrice
        return AuctionCardInfo(id: a.id, item: a.item, title: AuctionLook.title(a.item), rarity: def?.rarity ?? cardDef?.rarity,
                               price: Double(price) * rate, bids: a.bids.count, endsAt: a.endsAt, stance: AuctionLook.stance(a),
                               canBuyNow: a.canBuyNow(at: now),
                               reserveText: a.reserve == nil ? nil : (a.reserveMet ? "Reserve met" : "Reserve not met"))
    }
}

struct AuctionMark: Equatable {
    var leading: Bool
}

struct AuctionsApp: View {
    @Environment(\.mbTabActive) private var tabActive
    enum Part: String, Hashable { case live, mine }
    @Environment(GameStore.self) var store
    @Environment(OnlineSession.self) private var online
    private let session = StoreSession.shared
    @DayKept("auctions") private var tab: Part = .live
    @State private var rarity: BoxRarity?
    var open: (String) -> Void
    var list: (ArtifactItem) -> Void
    @State private var summary = AuctionsSummary()
    @State private var marks: [String: AuctionMark]?
    @State private var scrolling = false

    static var rulesText: String {
        "Cash only, from and to your account. A sale carries a \(Figures.percentPoints(Double(AuctionRules.feePercent), decimals: 0)) fee from the seller. A bid in the last two minutes adds \(Int(AuctionRules.bidExtension)) seconds."
    }

    private var currency: Currency? { store.engine?.homeCurrency }
    private var rate: Double { currency?.rate ?? 1 }
    private var accent: MBAccent { PhoneApp.marketplace.look.accentPair }

    var body: some View {
        Group {
            if StoreGate.access(countryCode: online.profile?.countryCode) == .hidden {
                MBEmptyState.nothingYet(title: "Auctions are not offered where you are.", action: nil)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                content
            }
        }
        .environment(\.mbAccent, accent)
        .task {
            await session.load()
            if let id = store.takeAuctionListing(), let item = session.state.cabinet.items.first(where: { (i: ArtifactItem) -> Bool in i.id == id }) { list(item) }
            await session.refreshAuctions()
        }
        .task(id: tabActive) {
            while tabActive && !Task.isCancelled {
                refresh()
                try? await Task.sleep(nanoseconds: 1_000_000_000)
            }
        }
        .mbLive(topics: [.auctions], screen: .auctions) {
            await session.refreshAuctions()
            refresh()
        }
    }

    private var cashLine: some View {
        HStack(spacing: MB.Space.s) {
            if let currency {
                MBCashPill(label: "Cash", amount: AuctionPillCash.shown(cash: store.engine?.state.cash ?? 0, locked: Double(session.lockedCash) * currency.rate), currencyCode: currency.country.currencyCode)
            }
            if session.heldCash > 0 {
                Text("\(session.money(session.heldCash)) held in bids").mbText(.caption, color: MB.inkSoft).lineLimit(2)
            }
            Spacer(minLength: 0)
        }
    }

    private var content: some View {
        VStack(spacing: MB.Space.s) {
            VStack(spacing: MB.Space.s) {
                MBSegmented(selection: $tab, items: [Part.live, Part.mine], title: { (t: Part) -> String in t == .live ? "Live" : "Mine" }, style: .tabs, label: "Auctions")
                    .mbReceiptTarget("auctions-tab-mine")
                cashLine
            }
            .padding(.horizontal, MB.Space.page)
            .padding(.top, MB.Space.xs)
            MBPager(items: [Part.live, Part.mine], selection: $tab, swipes: false) { (t: Part) in
                ScrollView {
                    VStack(spacing: MB.Space.l) {
                        if session.auctions == nil {
                            ForEach(0..<4, id: \.self) { (_: Int) in MBSkeletonCard(kind: .half) }
                        } else if t == .live {
                            LiveAuctionsList(summary: summary, rarity: $rarity, open: open)
                            LookAuctionShelf()
                        } else {
                            LookMineSection(auctionsOnly: true)
                            MyAuctionsList(summary: summary, open: open, list: list)
                        }
                    }
                    .padding(.horizontal, MB.Space.page)
                    .padding(.bottom, MB.Space.xl)
                }
                .scrollIndicators(.hidden)
                .scrollBounceBehavior(.basedOnSize, axes: .vertical)
                .onScrollPhaseChange { _, phase in scrolling = phase.isScrolling }
            }
        }
        .environment(\.mbScrolling, scrolling)
    }

    private func refresh() {
        guard let all = session.auctions?.auctions else { return }
        let now: Double = OnlineLink.shared.serverNow.timeIntervalSince1970
        let me: String = GoldVault.meID
        if let before = marks { announce(before, all) }
        marks = Dictionary(all.map { (a: Auction) -> (String, AuctionMark) in (a.id, AuctionMark(leading: a.status == .live && a.leader == me)) }, uniquingKeysWith: { $1 })
        let next = AuctionsSummary.make(all, rate: rate, now: now)
        if next != summary { withAnimation(MBMotion.enter) { summary = next } }
    }

    private func announce(_ before: [String: AuctionMark], _ all: [Auction]) {
        let me: String = GoldVault.meID
        for a in all where before[a.id]?.leading == true {
            let title: String = AuctionLook.title(a.item)
            if a.status == .live && a.leader != me {
                MBHaptics.play(.dealLost)
                MBSound.play(.dealLost)
                store.show("Outbid on \(title).", tone: "warn")
            } else if a.status == .sold && a.leader == me, let currency {
                let paid: Double = Double(a.soldFor ?? a.currentPrice) * rate
                MBReceiptCenter.shared.show(MBReceiptSummary(id: a.id, icon: .gavel, accent: PhoneApp.marketplace.mbAccent, brand: "Auctions", lines: [MBReceiptLine(id: a.id, name: title, amount: paid)], total: paid,
                                                             totalCaption: "Won at auction", currencyCode: currency.country.currencyCode,
                                                             dateText: Date.now.formatted(date: .abbreviated, time: .omitted),
                                                             reference: "Lot " + a.id.prefix(6).uppercased(), targetID: "auctions-tab-mine"))
            }
        }
    }
}

@MainActor enum AuctionLook {
    static func title(_ item: ArtifactItem) -> String {
        CardCatalog.def(forItem: item.id)?.name ?? ArtifactCatalog.def(item.defID)?.name ?? "Artifact"
    }

    static func stance(_ a: Auction) -> AuctionStance? {
        let me: String = GoldVault.meID
        if a.seller == me { return AuctionStance(text: "Yours", state: .closed) }
        if a.leader == me {
            switch a.status {
            case .live: return AuctionStance(text: "You lead", state: .ok)
            case .sold: return AuctionStance(text: "You won", state: .ok)
            default: return AuctionStance(text: "Returned", state: .closed)
            }
        }
        if a.bids.contains(where: { (b: AuctionBid) -> Bool in b.bidder == me }) {
            return a.status == .live ? AuctionStance(text: "Outbid", state: .bad) : AuctionStance(text: "Lost", state: .closed)
        }
        return nil
    }

    static func ago(_ seconds: Double) -> String {
        let s: Int = Int(max(0, seconds))
        if s < 60 { return "now" }
        if s < 3_600 { return "\(s / 60)m ago" }
        if s < 86_400 { return "\(s / 3_600)h ago" }
        return "\(s / 86_400)d ago"
    }
}

struct AuctionClock: View {
    var endsAt: Double
    var role: MBTextRole
    @Environment(\.mbMotion) private var motion
    @State private var extended = false

    var body: some View {
        HStack(spacing: MB.Space.xs) {
            if extended { MBStatusPill(text: "Extended", state: .tight).transition(.opacity) }
            clock
        }
        .animation(MBMotion.fade, value: extended)
        .onChange(of: endsAt) { (old: Double, new: Double) in
            guard new > old else { return }
            extended = true
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 3_000_000_000)
                if endsAt == new { extended = false }
            }
        }
    }

    private var clock: some View {
        TimelineView(.periodic(from: .now, by: 1)) { (context: TimelineViewDefaultContext) in
            let left: Double = endsAt - context.date.addingTimeInterval(OnlineLink.shared.serverNow.timeIntervalSinceNow).timeIntervalSince1970
            let urgent: Bool = left > 0 && left < 10
            Text(StoreText.timeLeft(left))
                .mbText(role, color: left < 10 ? MB.loss : MB.ink)
                .monospacedDigit()
                .keyframeAnimator(initialValue: 1.0, trigger: Int(left)) { view, opacity in
                    view.opacity(urgent && !motion.reduceMotion ? opacity : 1)
                } keyframes: { _ in
                    LinearKeyframe(0.6, duration: MBMotion.medium)
                    LinearKeyframe(1.0, duration: MBMotion.medium)
                }
        }
    }
}

struct AuctionFigure: View {
    var value: Double
    var currency: Currency?
    var role: MBTextRole

    var body: some View {
        if let currency {
            MBRollingFigure(value: value, currency: currency, role: role, kind: .amount, feedback: false)
        }
    }
}

struct AuctionArt: View {
    var item: ArtifactItem
    var size: CGFloat

    var body: some View {
        AuctionCover(item: item)
            .frame(width: size * 1.3, height: size)
            .clipShape(RoundedRectangle(cornerRadius: MB.Radius.well, style: .continuous))
    }
}

struct AuctionHero: View {
    @Environment(\.mbPalette) private var palette
    var item: ArtifactItem
    var height: CGFloat

    var body: some View {
        AuctionCover(item: item)
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .clipShape(RoundedRectangle(cornerRadius: palette.look.radii.photo, style: .continuous))
    }
}

struct AuctionLiveCard: View {
    @Environment(\.mbPalette) private var palette
    var card: AuctionCardInfo
    var currency: Currency?

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            picture.padding(.bottom, MB.Space.snug)
            Text(card.title).marketType(15, 600).lineLimit(2).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            if let r = card.rarity { Text(r.title).marketType(13, 600, MBRarity(r).color) }
            AuctionFigure(value: card.price, currency: currency, role: .cardFigure)
            Text(card.bids == 1 ? "Current bid \u{00B7} 1 bid" : "Current bid \u{00B7} \(card.bids) bids").marketType(13, 400, MB.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: MB.Space.xs) {
                MBIconView(.clock, size: 16, color: MB.inkSoft)
                AuctionClock(endsAt: card.endsAt, role: .rowFigure)
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var picture: some View {
        Color.clear
            .aspectRatio(167.0 / 122.0, contentMode: .fit)
            .overlay { AuctionCover(item: card.item) }
            .clipShape(RoundedRectangle(cornerRadius: palette.look.radii.photo, style: .continuous))
            .overlay(alignment: .topLeading) {
                MBStatusPill(text: "Live", state: .live, overPicture: true).padding(MB.Space.s)
            }
            .overlay(alignment: .bottomLeading) {
                if let s = card.stance { MBStatusPill(text: s.text, state: s.state, overPicture: true).padding(MB.Space.s) }
            }
    }
}

struct LiveAuctionsList: View {
    var summary: AuctionsSummary
    @Binding var rarity: BoxRarity?
    var open: (String) -> Void
    @Environment(GameStore.self) private var store
    private let session = StoreSession.shared
    @Environment(\.dynamicTypeSize) private var type
    @State private var rungs: [String: Int] = [:]
    @State private var pulsing: Set<String> = []

    private var rungNow: [String: Int] {
        var out: [String: Int] = [:]
        for a in session.auctions?.auctions ?? [] {
            var h = Hasher()
            h.combine(a.bids.count)
            h.combine(a.leader)
            h.combine(a.endsAt)
            out[a.id] = h.finalize()
        }
        return out
    }

    private func pulse(_ new: [String: Int]) {
        let mine: Set<String> = Set((session.auctions?.auctions ?? []).filter { (a: Auction) -> Bool in a.leader == GoldVault.meID }.map { (a: Auction) -> String in a.id })
        let ids: [String] = LiveDiff.changed(old: rungs, new: new, limit: 3).filter { (id: String) -> Bool in !mine.contains(id) }
        let first: Bool = rungs.isEmpty
        rungs = new
        guard !first, !ids.isEmpty else { return }
        pulsing = Set(ids)
        Task {
            try? await Task.sleep(nanoseconds: 700_000_000)
            pulsing = []
        }
    }

    var body: some View {
        let list: [AuctionCardInfo] = summary.live.filter { (c: AuctionCardInfo) -> Bool in rarity == nil || c.rarity == rarity }
        VStack(alignment: .leading, spacing: MB.Space.m) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: MB.Space.s) {
                    MBChip(title: "All", isSelected: rarity == nil) { rarity = nil }
                    ForEach(BoxRarity.allCases, id: \.self) { (r: BoxRarity) in
                        MBChip(title: r.title, isSelected: rarity == r) { rarity = r }
                    }
                    .padding(.vertical, MB.Space.xs)
                }
                .scrollClipDisabled()
            }
            if list.isEmpty {
                empty
            } else {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: MB.Space.page, alignment: .top), count: type.isAccessibilitySize ? 1 : 2),
                          alignment: .leading, spacing: MB.Space.stageSide) {
                    ForEach(Array(list.enumerated()), id: \.element.id) { (index: Int, c: AuctionCardInfo) in
                        Button { MBHaptics.play(.tick); open(c.id) } label: { AuctionLiveCard(card: c, currency: store.engine?.homeCurrency) }
                            .buttonStyle(MBPressStyle())
                            .mbLivePulse(pulsing.contains(c.id))
                            .marketShelf(index)
                            .accessibilityIdentifier("auction-" + c.id)
                    }
                }
            }
        }
        .onChange(of: rungNow) { _, new in pulse(new) }
        .onAppear { rungs = rungNow }
    }

    @ViewBuilder private var empty: some View {
        if session.auctions?.couldNotLoad == true {
            AuctionLoadError()
        } else if let rarity, !summary.live.isEmpty {
            MBEmptyState(drawing: .emptyAuctions, title: AuctionWords.noneOf(rarity), actionTitle: "Show all", action: { self.rarity = nil })
                .frame(maxWidth: .infinity, minHeight: 240)
                .accessibilityIdentifier("empty-auctions-rarity")
        } else {
            MBEmptyState(drawing: .emptyAuctions, title: "No auctions are running right now. Check back soon.", action: nil)
                .frame(maxWidth: .infinity, minHeight: 240)
                .accessibilityIdentifier("empty-auctions")
        }
    }
}

enum AuctionWords {
    static func noneOf(_ rarity: BoxRarity) -> String { "No \(rarity.title.lowercased()) auctions right now." }
    static let couldNotLoad = "The auctions could not load. Check your connection."
}

enum AuctionPillCash {
    static func shown(cash: Double, locked: Double) -> Double { max(0, cash - locked) }
}

struct AuctionLoadError: View {
    var body: some View {
        MBEmptyState.error(title: AuctionWords.couldNotLoad, retry: { Task { await StoreSession.shared.refreshAuctions() } })
            .frame(maxWidth: .infinity, minHeight: 240)
            .accessibilityIdentifier("auctions-offline")
    }
}

struct MyAuctionsList: View {
    var summary: AuctionsSummary
    var open: (String) -> Void
    var list: (ArtifactItem) -> Void
    @Environment(GameStore.self) private var store
    private let session = StoreSession.shared

    var body: some View {
        VStack(spacing: MB.Space.l) {
            if !session.notes.isEmpty { notes }
            group("You lead", "The money for your bid is held until the auction ends or someone outbids you.", summary.leading)
            group("Outbid", "The money held for your bid is free again.", summary.outbid)
            group("You are selling", "A piece comes off sale if nobody bids and you cancel; with bids it runs to the end.", summary.selling)
            group("Ended", "", summary.ended)
            if session.auctions?.couldNotLoad == true {
                AuctionLoadError()
            } else if !summary.hasMine {
                MBEmptyState.nothingYet(title: "You have no bids or listings yet.", action: nil)
                    .frame(maxWidth: .infinity)
            }
            sellable
        }
    }

    private var sellable: some View {
        let items: [ArtifactItem] = session.state.cabinet.sorted.filter { (i: ArtifactItem) -> Bool in TradeRules.isSellable(i) }
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            MBCardSection("Put something up") {
                if !StoreGate.lookTradeAllowed {
                    Text(LookMarketWords.storefrontClosed).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("auction-storefront-closed")
                } else if items.isEmpty {
                    Text("You own nothing that can be auctioned yet. Artifacts and cards come from boxes, the Season Pass, levelling and auctions.")
                        .mbText(.body, color: MB.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    AuctionSellGrid(items: items) { (item: ArtifactItem) in list(item) }
                }
            }
            Text("Pick a piece from what you own. Pieces bound to your account cannot be sold.").mbText(.caption, color: MB.inkSoft)
        }
    }

    private var notes: some View {
        let list: [(id: String, text: String)] = session.notes.suffix(6).enumerated().map { (i: Int, n: String) -> (id: String, text: String) in (id: "\(i)-\(n)", text: n) }
        return MBCardSection("Recently") {
            MBRowStack(inset: 0) {
                ForEach(list, id: \.id) { (n: (id: String, text: String)) in MBRow(title: n.text) }
            }
            Button("Clear") { session.clearNotes() }.buttonStyle(MBQuietButtonStyle())
        }
    }

    @ViewBuilder private func group(_ title: String, _ footer: String, _ list: [AuctionCardInfo]) -> some View {
        if !list.isEmpty {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                MBCardSection(title: title, trailing: { Text("\(list.count)").mbText(.caption, color: MB.inkSoft) }) {
                    MBRowStack {
                        ForEach(list) { (c: AuctionCardInfo) in
                            Button { MBHaptics.play(.tick); open(c.id) } label: { AuctionMineRow(card: c, currency: store.engine?.homeCurrency) }
                                .buttonStyle(MBRowButtonStyle())
                                .transition(.move(edge: .top).combined(with: .opacity))
                        }
                    }
                }
                if !footer.isEmpty { Text(footer).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true) }
            }
        }
    }
}

struct AuctionSellGrid: View {
    var items: [ArtifactItem]
    var onPick: (ArtifactItem) -> Void
    @Environment(\.mbPalette) private var palette
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: MB.Space.s, alignment: .top), count: type.isAccessibilitySize ? 2 : 3), spacing: MB.Space.m) {
            ForEach(items) { (item: ArtifactItem) in tile(item) }
        }
    }

    private func tile(_ item: ArtifactItem) -> some View {
        Button { MBHaptics.play(.tick); onPick(item) } label: {
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Color.clear
                    .aspectRatio(1, contentMode: .fit)
                    .overlay { AuctionCover(item: item) }
                    .clipShape(RoundedRectangle(cornerRadius: palette.look.radii.photo, style: .continuous))
                Text(AuctionLook.title(item)).mbText(.caption).lineLimit(2).multilineTextAlignment(.leading)
                Text(ArtifactCatalog.label(item)).mbText(.micro, color: MB.inkSoft).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("auction-sell-" + item.id)
    }
}

struct AuctionMineRow: View {
    var card: AuctionCardInfo
    var currency: Currency?

    var body: some View {
        MBRow(title: card.title, subtitle: card.reserveText, leading: {
            AuctionArt(item: card.item, size: 40)
        }, trailing: {
            VStack(alignment: .trailing, spacing: MB.Space.xxs) {
                if let currency { MBMoney(amount: card.price, currency: currency, role: .rowFigure, kind: .amount) }
                if let s = card.stance { MBStatusPill(text: s.text, state: s.state) }
                else if card.canBuyNow { Text("Buy now").mbText(.caption, color: MB.brass) }
            }
        })
    }
}

struct AuctionRung: Equatable, Identifiable {
    var id: String
    var name: String
    var amount: Double
    var isMe: Bool
    var isTop: Bool
    var ago: String
    var pending: Bool = false
}

struct AuctionLadder: View, Equatable {
    @Environment(\.mbPalette) private var palette
    var rungs: [AuctionRung]
    var meID: String
    var currency: Currency?
    var startText: String
    var amountText: ((Double) -> String)? = nil

    @State private var flashID: String?
    @Environment(\.mbMotion) private var motion

    static func == (lhs: AuctionLadder, rhs: AuctionLadder) -> Bool { lhs.rungs == rhs.rungs && lhs.meID == rhs.meID }

    var body: some View {
        VStack(spacing: 0) {
            if rungs.isEmpty {
                Text("No bids yet. Starting price \(startText).").mbText(.body, color: MB.inkSoft)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(MB.Space.m)
            }
            ForEach(rungs) { (r: AuctionRung) in rung(r) }
        }
        .frame(maxWidth: .infinity)
        .mbCard(lift: .flat)
        .animation(motion.reduceMotion ? MBMotion.fade : MBMotion.enter, value: rungs)
        .onChange(of: rungs) { (old: [AuctionRung], new: [AuctionRung]) in
            guard let was = old.first, was.isMe, new.first?.id != was.id else { return }
            flashID = was.id
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 1_200_000_000)
                if flashID == was.id { flashID = nil }
            }
        }
    }

    private func rung(_ r: AuctionRung) -> some View {
        let shape = RoundedRectangle(cornerRadius: MB.Radius.well, style: .continuous)
        return HStack(spacing: MB.Space.m) {
            PlayerRow(identity: PlayerIdentity(id: r.id, name: r.name, isYou: r.isMe)) {
                if r.isTop { MBStatusPill(text: "Leading", state: .live) }
                if let amountText { Text(amountText(r.amount)).mbText(.rowFigure) }
                if let currency { MBMoney(amount: r.amount, currency: currency, role: .rowFigure, kind: .amount) }
                Text(r.ago).mbText(.caption, color: MB.inkSoft)
            }
        }
        .padding(.horizontal, MB.Space.m)
        .frame(minHeight: 52)
        .mbPending(r.pending)
        .overlay {
            if flashID == r.id {
                shape.strokeBorder(MBInk(MB.loss), lineWidth: 1.5)
            } else if r.isTop {
                shape.strokeBorder(PhoneApp.marketplace.look.accent, lineWidth: 1.5)
            } else if r.isMe {
                shape.strokeBorder(MBEdge(MB.brassEdge), lineWidth: 1)
            }
        }
        .transition(motion.reduceMotion ? .opacity : .asymmetric(insertion: .move(edge: .top).combined(with: .opacity), removal: .opacity))
        .accessibilityElement(children: .combine)
    }
}

struct AuctionPopup: View {
    var auctionID: String
    var onDone: () -> Void
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online: OnlineSession?
    private let session = StoreSession.shared
    @State private var amount: Double = 0
    @State private var seeded = false
    @State private var bidding = false
    @State private var pendingBid: Int?
    @State private var buying = false

    private var currency: Currency? { store.engine?.homeCurrency }
    private var rate: Double { currency?.rate ?? 1 }

    var body: some View {
        let auction: Auction? = session.auctions?.auctions.first(where: { (a: Auction) -> Bool in a.id == auctionID })
        Group {
            if let a = auction {
                page(a)
            } else {
                Text("This auction is no longer listed.").mbText(.body, color: MB.inkSoft).frame(maxWidth: .infinity)
            }
        }
        .mbSheetFooter { footer(auction) }
        .task { await watchBids() }
        .mbLive(topics: [.auctions], screen: .auctions) { await session.refreshAuctions() }
    }

    @ViewBuilder private func page(_ a: Auction) -> some View {
        let def: ArtifactDef? = ArtifactCatalog.def(a.item.defID)
        let card: CardDef? = CardCatalog.def(forItem: a.item.id)
        let now: Double = OnlineLink.shared.serverNow.timeIntervalSince1970
        let live: Bool = a.isLive(at: now)
        VStack(alignment: .leading, spacing: MB.Space.m) {
            AuctionHero(item: a.item, height: 200)
                .overlay(alignment: .topLeading) {
                    if buying { MBStatusPill(text: "Buying", state: .live, overPicture: true).padding(MB.Space.s).transition(.opacity) }
                }
                .animation(MBMotion.fade, value: buying)
            HStack(spacing: MB.Space.s) {
                Text(AuctionLook.title(a.item)).mbText(.screenTitle).lineLimit(2)
                if let r = def?.rarity ?? card?.rarity { Text(r.title).mbText(.caption, color: MBRarity(r).color) }
                Spacer(minLength: 0)
            }
            if let note = def?.note, !note.isEmpty { Text(note).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true) }
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(a.bids.isEmpty && pendingBid == nil ? "Starting bid" : "Current bid").mbText(.caption, color: MB.inkSoft)
                    AuctionFigure(value: Double(max(a.currentPrice, pendingBid ?? 0)) * rate, currency: currency, role: .heroFigure)
                    Text(Figures.counted(a.bidderCount, "bidder", "bidders")).mbText(.caption, color: MB.inkSoft)
                }
                Spacer(minLength: MB.Space.s)
                if live { AuctionClock(endsAt: a.endsAt, role: .cardFigure) } else { Text(statusText(a)).mbText(.name) }
            }
            .mbWell()
            if a.reserve != nil || a.buyNow != nil {
                HStack(spacing: MB.Space.m) {
                    if a.reserve != nil { Text(a.reserveMet ? "Reserve met" : "Reserve not met").mbText(.caption, color: MB.inkSoft) }
                    if let b = a.buyNow { Text("Buy now " + (a.canBuyNow(at: now) ? session.money(b) : "gone")).mbText(.caption, color: MB.inkSoft) }
                }
            }
            MarketStripLoader(id: "auction." + a.item.defID, money: { (v: Double) -> String in session.money(Int(v.rounded())) },
                              fallback: store.engine?.averagePrice(artifact: a.item.defID).map { (read: AveragePriceRead) -> MarketStripRead in
                                  MarketStripRead(price: read.price, phrase: "average now", source: read.estimated ? "Estimated, there are few recent sales." : "The shared market price, moved by what players buy and sell.")
                              },
                              load: { try await online?.service.auctionMarket(a.item.defID) },
                              read: { (s: MarketStats) -> MarketStripRead? in
                                  MarketStripWords.amounts(s, noun: AuctionLook.title(a.item), where: "", yours: Double(max(a.currentPrice, pendingBid ?? 0)), yoursWhat: "Bid now")
                              })
            AuctionLadder(rungs: rungs(a, now: now), meID: GoldVault.meID, currency: currency, startText: session.money(a.startPrice)).equatable()
            if live { bidControls(a, now: now) }
        }
    }

    private func rungs(_ a: Auction, now: Double) -> [AuctionRung] {
        let me: String = GoldVault.meID
        let placed: [AuctionRung] = Array(a.bids.suffix(6).reversed()).enumerated().map { (i: Int, b: AuctionBid) -> AuctionRung in
            AuctionRung(id: b.bidder + String(b.at), name: b.bidder == me ? "You" : session.name(of: b.bidder), amount: Double(b.amount) * rate,
                        isMe: b.bidder == me, isTop: i == 0 && pendingBid == nil, ago: AuctionLook.ago(now - b.at))
        }
        guard let mine = pendingBid else { return placed }
        return [AuctionRung(id: "pending-" + a.id, name: "You", amount: Double(mine) * rate, isMe: true, isTop: true, ago: AuctionLook.ago(0), pending: true)] + placed.prefix(5)
    }

    private func watchBids() async {
        let live = OnlineLive.shared
        let id = auctionID
        let ticket = live.subscribe([.auctions], screen: .auctions, owner: "auction-" + id) { (event: LiveEvent) in
            guard event.kind == "bid", event.ref == id else { return }
            Task { await session.refreshAuctions() }
        }
        await withTaskCancellationHandler {
            try? await Task.sleep(nanoseconds: UInt64.max)
        } onCancel: {
            Task { @MainActor in live.unsubscribe(ticket) }
        }
    }

    private func placeBid(_ a: Auction) async {
        let most: Int = Int(amount)
        let leading: Bool = a.leader == GoldVault.meID
        bidding = true
        if !leading { withAnimation(MBMotion.enter) { pendingBid = AuctionRules.minimumBid(a) } }
        _ = await session.setLimit(a.id, limit: most)
        bidding = false
        withAnimation(MBMotion.exit) { pendingBid = nil }
    }

    @ViewBuilder private func bidControls(_ a: Auction, now: Double) -> some View {
        let minimum: Int = AuctionRules.minimumBid(a)
        if a.seller == GoldVault.meID {
            Text(a.bids.isEmpty ? "Nobody has bid, so you can still take it back." : "It has bids, so it runs to the end.").mbText(.caption, color: MB.inkSoft)
        } else {
            let leading: Bool = a.leader == GoldVault.meID
            let floor: Int = leading ? a.currentPrice : minimum
            let p = AuctionRules.preview(a, amount: Int(amount), bidder: GoldVault.meID, cash: session.cash, held: session.lockedCash, now: now)
            VStack(alignment: .leading, spacing: MB.Space.s) {
                if leading && pendingBid == nil {
                    Text("You lead. \(session.money(a.currentPrice)) is held and is free again if you are outbid.").mbText(.body, color: MB.gain)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let limit = a.limit {
                    MBRow(title: "Your highest bid", subtitle: "Raised for you, up to this", leading: { MBIconWell(icon: .lock) }) {
                        Text(session.money(limit)).mbText(.rowFigure)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("auction-my-limit")
                }
                ViewThatFits(in: .horizontal) {
                    HStack { Text("Raise for me up to").mbText(.caption, color: MB.inkSoft); Spacer(); limitStepper(a, floor: floor) }
                    VStack(alignment: .leading, spacing: MB.Space.xs) { Text("Raise for me up to").mbText(.caption, color: MB.inkSoft); limitStepper(a, floor: floor) }
                }
                Text("Lowest bid now: \(session.money(p.minimum)).").mbText(.caption, color: MB.inkSoft)
                if p.extendsAuction { Text("A bid now adds \(Int(AuctionRules.bidExtension)) seconds.").mbText(.caption, color: MB.inkSoft) }
                if let why = limitProblem(a) { Text(why).mbText(.body, color: MB.loss).fixedSize(horizontal: false, vertical: true) }
            }
            .onAppear { if !seeded { amount = Double(max(floor, a.limit ?? floor)); seeded = true } }
            .onChange(of: a.currentPrice) { _, _ in amount = max(amount, Double(a.leader == GoldVault.meID ? a.currentPrice : AuctionRules.minimumBid(a))) }
        }
    }

    private func limitStepper(_ a: Auction, floor: Int) -> some View {
        MBStepper(value: $amount, range: Double(floor)...Double(max(floor, session.spendableCash + (a.leader == GoldVault.meID ? a.currentPrice : 0))),
                  step: Double(AuctionRules.increment(at: max(1, Int(amount)))), label: "Your highest bid",
                  text: { (v: Double) -> String in session.money(Int(v)) })
            .disabled(bidding)
    }

    private func limitProblem(_ a: Auction) -> String? {
        let leading: Bool = a.leader == GoldVault.meID
        let offered: Int = Int(amount)
        let free: Int = session.spendableCash + (leading ? a.currentPrice : 0)
        if offered > free { return "Not enough money. You are \(session.money(offered - free)) short." }
        if offered < (leading ? a.currentPrice : AuctionRules.minimumBid(a)) { return "That is below the lowest bid." }
        return nil
    }

    @ViewBuilder private func footer(_ auction: Auction?) -> some View {
        let now: Double = OnlineLink.shared.serverNow.timeIntervalSince1970
        if let a = auction, a.isLive(at: now) {
            if a.seller == GoldVault.meID {
                if a.bids.isEmpty {
                    MBConfirmButton(title: "Take it off sale", doneTitle: "Taken back", tone: .danger, identifier: "auction-cancel") {
                        Task { _ = await session.cancel(a.id); onDone() }
                    }
                    .padding(.horizontal, MB.Space.page)
                    .padding(.vertical, MB.Space.m)
                }
            } else {
                VStack(spacing: 0) {
                    if a.canBuyNow(at: now), let price = a.buyNow, let currency { buyNowBar(a, price: price, currency: currency) }
                    bidButton(a, now: now)
                }
            }
        } else {
            Button("Done") { onDone() }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .padding(.horizontal, MB.Space.page)
                .padding(.vertical, MB.Space.m)
        }
    }

    private func bidButton(_ a: Auction, now: Double) -> some View {
        let leading: Bool = a.leader == GoldVault.meID
        let unchanged: Bool = leading && Int(amount) <= (a.limit ?? a.currentPrice)
        let problem: String? = limitProblem(a)
        let allowed: Bool = !unchanged && problem == nil && a.isLive(at: now) && StoreGate.access(countryCode: nil) != .hidden && StoreGate.lookTradeAllowed
        let title: String = leading ? (unchanged ? "You lead" : "Raise your highest bid") : "Bid \(session.money(AuctionRules.minimumBid(a)))"
        return Button(title) {
            MBHaptics.play(.pressMain)
            Task { await placeBid(a) }
        }
        .buttonStyle(MBPrimaryButtonStyle(size: .large))
        .environment(\.mbButtonLoading, bidding)
        .disabled(!allowed || bidding)
        .mbBlockedReason(problem)
        .accessibilityIdentifier("auction-bid")
        .padding(.horizontal, MB.Space.page)
        .padding(.vertical, MB.Space.m)
    }

    private func buyNowBar(_ a: Auction, price: Int, currency: Currency) -> some View {
        let total: Double = Double(price) * currency.rate
        let title: String = AuctionLook.title(a.item)
        let code: String = currency.country.currencyCode
        return BrandPayBar(total: total, currencyCode: code, caption: "Ends the auction now", holdTitle: "Buy now", blockedReason: nil,
                           identifier: "auction-buy-now", doneTitle: "Paying") {
            buying = true
            let bought: Bool = await session.buyNow(a.id)
            buying = false
            if bought {
                onDone()
                return .paid(MBReceiptSummary(id: a.id, icon: .gavel, accent: PhoneApp.marketplace.mbAccent, brand: "Auctions", lines: [MBReceiptLine(id: a.id, name: title, amount: total)], total: total,
                                              totalCaption: "Bought now", currencyCode: code, dateText: Date.now.formatted(date: .abbreviated, time: .omitted),
                                              reference: "Lot " + a.id.prefix(6).uppercased(), targetID: "auctions-tab-mine"))
            }
            return .refused(session.problem ?? "Not bought.")
        }
    }

    private func statusText(_ a: Auction) -> String {
        switch a.status {
        case .sold: return "Sold for \(session.money(a.soldFor ?? a.currentPrice))"
        case .unsold: return a.bids.isEmpty ? "Ended, no bids" : "Ended, reserve not met"
        case .cancelled: return "Taken off sale"
        case .live: return "Ended"
        }
    }
}

struct ListingCard: View {
    var item: ArtifactItem
    var onFinish: ((Bool) -> Void)? = nil
    @Environment(GameStore.self) private var store
    private let session = StoreSession.shared
    @State private var startPrice = 0
    @State private var useReserve = false
    @State private var reserve = 0
    @State private var useBuyNow = false
    @State private var buyNow = 0
    @State private var duration: AuctionDuration = .sixHours
    @State private var seeded = false
    @State private var working = false
    @Environment(\.dismiss) private var systemDismiss
    @Environment(\.popupClose) private var popupClose

    private func finish(_ listed: Bool) {
        if let onFinish { onFinish(listed) } else if let c = popupClose { c() } else { systemDismiss() }
    }

    private var marketValue: Int { AuctionMarket.value(of: item, priceLevel: session.priceLevel) }
    private var maxAsk: Int { AuctionRules.maxAsk(value: marketValue) }
    private var currency: Currency? { store.engine?.homeCurrency }

    var body: some View {
        let preview = AuctionRules.listingPreview(startPrice: startPrice, reserve: useReserve ? reserve : nil, buyNow: useBuyNow ? buyNow : nil, duration: duration, value: marketValue)
        VStack(alignment: .leading, spacing: MB.Space.m) {
            MBRow(title: AuctionLook.title(item), subtitle: ArtifactCatalog.label(item), leading: { AuctionArt(item: item, size: 48) })
                .leadingPicture(width: 48, height: 48)
            Text("Market value \(session.money(marketValue)). The most you can ask is \(session.money(maxAsk)).").mbText(.caption, color: MB.inkSoft)
            field("Start price", $startPrice, id: "list-start")
            switchRow("Set a reserve", $useReserve)
            if useReserve { field("Reserve", $reserve, id: "list-reserve").mbStagger(0).transition(.opacity) }
            switchRow("Set a buy-now price", $useBuyNow)
            if useBuyNow { field("Buy now", $buyNow, id: "list-buynow").mbStagger(0).transition(.opacity) }
            Text("Length").mbText(.caption, color: MB.inkSoft)
            MBSegmented(selection: $duration, items: AuctionDuration.allCases, title: { (d: AuctionDuration) -> String in d.title }, style: .tabs, label: "Length")
            MBRowStack {
                proceedsRow("At your start price", preview.proceedsAtStart)
                if let r = preview.proceedsAtReserve { proceedsRow("At your reserve", r) }
                if let b = preview.proceedsAtBuyNow { proceedsRow("At the buy-now price", b) }
            }
            ForEach(Array(preview.lines.enumerated()), id: \.offset) { (_: Int, line: String) in
                Text(line).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
            if let problem = preview.problem { Text(problem).mbText(.body, color: MB.loss) }
            else if let why = session.problem { Text(why).mbText(.body, color: MB.loss) }
        }
        .animation(MBMotion.enter, value: useReserve)
        .animation(MBMotion.enter, value: useBuyNow)
        .onAppear {
            if !seeded {
                let base: Int = marketValue
                startPrice = base; reserve = base * 2; buyNow = min(base * 3, maxAsk); seeded = true
            }
        }
        .mbSheetFooter {
            Button("Put it up for \(duration.title)") {
                Task {
                    working = true
                    let ok: Bool = await session.list(itemID: item.id, startPrice: startPrice, reserve: useReserve ? reserve : nil, buyNow: useBuyNow ? buyNow : nil, duration: duration)
                    working = false
                    if ok {
                        store.show("Listed for \(duration.title).", tone: "good")
                        finish(true)
                    }
                }
            }
            .buttonStyle(MBPrimaryButtonStyle(size: .regular))
            .environment(\.mbButtonLoading, working)
            .disabled(preview.problem != nil || working)
            .mbBlockedReason(preview.problem)
            .padding(.horizontal, MB.Space.page)
            .padding(.vertical, MB.Space.m)
        }
    }

    private func switchRow(_ title: String, _ isOn: Binding<Bool>) -> some View {
        HStack {
            Text(title).mbText(.body)
            Spacer()
            MBSwitch(isOn: isOn, label: title)
        }
    }

    private func proceedsRow(_ title: String, _ value: Int) -> some View {
        MBRow(title: title, trailing: {
            if let currency { MBMoney(amount: Double(value) * currency.rate, currency: currency, role: .rowFigure, kind: .amount) }
        })
    }

    private func field(_ title: String, _ value: Binding<Int>, id: String) -> some View {
        let text = Binding<String>(
            get: { value.wrappedValue == 0 ? "" : String(value.wrappedValue) },
            set: { (new: String) in value.wrappedValue = min(Int(new.filter(\.isNumber)) ?? 0, maxAsk) }
        )
        return VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text(title).mbText(.caption, color: MB.inkSoft)
            MBField(text: text, isAmount: true)
                .accessibilityIdentifier(id)
        }
    }
}
