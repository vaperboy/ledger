import SwiftUI
import Countries
import Simulation

struct LookHero: View {
    let look: String
    var height: CGFloat = 200
    @Environment(\.mbPalette) private var palette

    var body: some View {
        let rarity: MBRarity = MBRarity(LookMarketWords.rarity(look))
        ZStack {
            MBStoreTone.navy
            RadialGradient(colors: [rarity.vivid.opacity(0.55), .clear], center: .center, startRadius: 0, endRadius: height * 1.1)
            GeometryReader { (geo: GeometryProxy) in
                if let item = SeasonRewards.item(look) {
                    StorePrizeArt(reward: item, width: geo.size.width, height: geo.size.height)
                }
            }
            .padding(.top, wearable ? MB.Space.s : 0)
        }
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .clipShape(RoundedRectangle(cornerRadius: palette.look.radii.photo, style: .continuous))
        .accessibilityHidden(true)
    }

    private var wearable: Bool { SeasonRewards.item(look)?.isWearable ?? false }
}

struct LookThumb: View {
    let look: String

    var body: some View {
        Group {
            if let item = SeasonRewards.item(look) { StorePrizeArt(reward: item, width: 56, height: 56) }
        }
        .frame(width: 56, height: 56)
        .background(MBStoreTone.well)
        .clipShape(RoundedRectangle(cornerRadius: MB.Radius.well, style: .continuous))
        .accessibilityHidden(true)
    }
}

struct LookListingCard: View {
    let listing: LookListing
    let seller: String

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            LookHero(look: listing.look, height: 122)
                .overlay(alignment: .topLeading) { tag.padding(MB.Space.s) }
                .padding(.bottom, MB.Space.snug)
            Text(LookMarketWords.title(listing.look)).marketType(15, 600).lineLimit(2).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            Text(LookMarketWords.rarity(listing.look).title).marketType(13, 600, MBRarity(LookMarketWords.rarity(listing.look)).color)
            Text(StoreText.gold(listing.price)).marketType(16, 700).mbOneLine(shrinkTo: 0.7)
            if listing.isAuction {
                HStack(spacing: MB.Space.xs) {
                    Text(Figures.counted(listing.bids, "bid", "bids")).marketType(13, 400, MB.inkSoft)
                    AuctionClock(endsAt: listing.endsAt, role: .caption)
                }
            } else {
                Text(listing.mine ? "You" : seller).marketType(13, 400, MB.inkSoft).lineLimit(1).minimumScaleFactor(0.7)
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var tag: some View {
        if listing.mine { MBPhotoTag(text: "Your listing") }
        else if listing.leading { MBStatusPill(text: "You lead", state: .ok, overPicture: true) }
        else if listing.isAuction { MBStatusPill(text: "Auction", state: .live, overPicture: true) }
    }
}

struct LookGrid: View {
    let listings: [LookListing]
    private let model = LookMarketModel.shared
    @Environment(\.openLook) private var openLook
    @Environment(\.dynamicTypeSize) private var type

    init(listings: [LookListing]) { self.listings = listings }

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: MB.Space.m, alignment: .top), count: type.isAccessibilitySize ? 1 : 2),
                  alignment: .leading, spacing: MB.Space.l) {
            ForEach(Array(listings.enumerated()), id: \.element.id) { (index: Int, l: LookListing) in
                Button { MBHaptics.play(.tick); openLook(.listing(l.id)) } label: { LookListingCard(listing: l, seller: model.name(l.seller)) }
                    .buttonStyle(MBPressStyle())
                    .marketShelf(index)
                    .accessibilityIdentifier("look-listing-" + l.id)
            }
        }
    }
}

struct LookBrowse: View {
    var query: String
    var sort: MarketSort
    private let model = LookMarketModel.shared
    @State private var kind: SeasonReward.Kind?

    init(query: String, sort: MarketSort) {
        self.query = query
        self.sort = sort
    }

    var body: some View {
        let shown: [LookListing] = LookMarketFilter(kind: kind, query: query, sort: sort).apply(model.listings, now: model.now)
        let kinds: [SeasonReward.Kind] = LookMarketFilter.kinds(model.listings)
        VStack(alignment: .leading, spacing: MB.Space.m) {
            if kinds.count > 1 {
                MBHScroll {
                    MBChip(title: "All", isSelected: kind == nil) { kind = nil }.accessibilityIdentifier("look-kind-all")
                    ForEach(kinds, id: \.self) { (k: SeasonReward.Kind) in
                        MBChip(title: k.label, isSelected: kind == k) { kind = k }.accessibilityIdentifier("look-kind-" + k.rawValue)
                    }
                }
            }
            if model.unavailable {
                MBEmptyState.nothingYet(title: "Looks cannot be traded right now. Try again later.")
            } else if model.read == nil {
                MBSkeletonCard(kind: .half)
            } else if shown.isEmpty {
                MBEmptyState.nothingYet(title: "No looks like this are for sale right now. Players list them here for gold.")
            } else {
                LookGrid(listings: shown)
            }
        }
        .task { await model.refresh() }
        .mbLive(topics: [.auctions], screen: .auctions) { await model.refresh() }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("look-browse")
    }
}

struct LookSellSection: View {
    private let model = LookMarketModel.shared
    @Environment(\.openLook) private var openLook

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !model.sellable.isEmpty {
                MBCardSection("Looks, sold for gold") {
                    MBRowStack {
                        ForEach(model.sellable) { (own: LookOwned) in row(own) }
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("look-sell-section")
            }
        }
        .task { await model.refresh() }
    }

    private func row(_ own: LookOwned) -> some View {
        let block: String? = LookMarketWords.block(own)
        return Button { MBHaptics.play(.tick); openLook(.sell(own.look)) } label: {
            MBRow(title: LookMarketWords.title(own.look), subtitle: block ?? LookMarketWords.rarity(own.look).title, chevron: block == nil, leading: { LookThumb(look: own.look) })
                .leadingPicture(height: 56)
        }
        .buttonStyle(MBRowButtonStyle())
        .disabled(block != nil)
        .accessibilityIdentifier("look-sell-" + own.look)
    }
}

struct LookMineSection: View {
    var auctionsOnly = false
    private let model = LookMarketModel.shared
    @Environment(\.openLook) private var openLook

    init(auctionsOnly: Bool = false) { self.auctionsOnly = auctionsOnly }

    static func rows(_ all: [LookListing], auctionsOnly: Bool) -> [LookListing] {
        all.filter { (l: LookListing) -> Bool in (l.mine || l.bidIn || l.won) && (!auctionsOnly || l.isAuction) }
    }

    static func standing(_ l: LookListing) -> (text: String, state: MBStatusPill.State) {
        switch l.status {
        case "sold": return l.mine ? ("Sold", .ok) : (l.won ? ("Yours", .ok) : ("Lost", .closed))
        case "unsold": return ("Not sold", .closed)
        case "cancelled": return ("Taken back", .closed)
        default:
            if l.mine { return ("For sale", .live) }
            return l.leading ? ("You lead", .ok) : ("Outbid", .bad)
        }
    }

    var body: some View {
        let rows: [LookListing] = Self.rows(model.listings, auctionsOnly: auctionsOnly)
        VStack(alignment: .leading, spacing: 0) {
            if !rows.isEmpty {
                MBCardSection("Your looks for gold") {
                    MBRowStack {
                        ForEach(rows) { (l: LookListing) in
                            let s = Self.standing(l)
                            Button { MBHaptics.play(.tick); openLook(.listing(l.id)) } label: {
                                MBRow(title: LookMarketWords.title(l.look), subtitle: l.isAuction ? "Auction" : "Fixed price", chevron: true, leading: { LookThumb(look: l.look) }, trailing: {
                                    VStack(alignment: .trailing, spacing: MB.Space.xxs) {
                                        Text(StoreText.gold(l.price)).mbText(.rowFigure)
                                        MBStatusPill(text: s.text, state: s.state)
                                    }
                                })
                                .leadingPicture(height: 56)
                            }
                            .buttonStyle(MBRowButtonStyle())
                            .accessibilityIdentifier("look-mine-" + l.id)
                        }
                    }
                }
            }
        }
        .task { await model.refresh() }
    }
}

struct LookAuctionShelf: View {
    private let model = LookMarketModel.shared

    var body: some View {
        let live: [LookListing] = LookMarketFilter().apply(model.listings, now: model.now).filter { (l: LookListing) -> Bool in l.isAuction && !l.mine }.sorted { $0.endsAt < $1.endsAt }
        VStack(alignment: .leading, spacing: MB.Space.m) {
            if !live.isEmpty {
                MarketSectionTitle(title: "Looks for gold")
                LookGrid(listings: live)
            }
        }
        .task { await model.refresh() }
        .mbLive(topics: [.auctions], screen: .auctions) { await model.refresh() }
    }
}

struct LookRoutePage: View {
    let route: LookRoute
    let close: () -> Void

    var body: some View {
        switch route {
        case .sell(let look): LookSellPage(look: look, done: close)
        case .listing(let id): LookListingPage(id: id, done: close)
        }
    }
}

struct LookSellLink: View {
    let look: String
    let close: () -> Void
    let title: String
    @Environment(GameStore.self) private var store
    private let model = LookMarketModel.shared

    init(look: String, title: String = "Sell in Marketplace", close: @escaping () -> Void) {
        self.look = look
        self.title = title
        self.close = close
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if LookTrade.trades(look), let own = model.owned(look) {
                if let block = LookMarketWords.block(own) {
                    Text(block).storeText(.note, MBStoreTone.soft).fixedSize(horizontal: false, vertical: true)
                } else {
                    Button(title) {
                        let id: String = look
                        close()
                        StorePurchase.afterPopup { store.openMarketLook(id) }
                    }
                    .buttonStyle(MBStoreQuietButtonStyle(wide: true))
                    .accessibilityIdentifier("tryon-sell")
                }
            }
        }
        .task { if LookTrade.trades(look) { await model.refresh() } }
    }
}
