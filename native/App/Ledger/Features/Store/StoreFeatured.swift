import SwiftUI
import Simulation

/// A section title: a flat slanted strip attached to the left edge, with the time left and the info button at the right.
/// It is a title, not a card: no border, no rounded corners, nothing to tap but the info button.
struct StoreBand: View {
    var title: String
    var tint: Color = StoreColors.purple
    var trailing: Date? = nil
    /// Opens the odds and rules of the section.
    var info: (() -> Void)? = nil

    var body: some View {
        HStack(spacing: Theme.Space.s) {
            Text(title.uppercased()).font(.title2.weight(.black)).italic().foregroundStyle(.white)
                .lineLimit(1).minimumScaleFactor(0.6)
                .padding(.leading, Theme.Space.l).padding(.trailing, 34)
                .frame(height: 40)
                .background(StoreSlant().fill(LinearGradient(colors: [tint, tint.opacity(0.25)], startPoint: .leading, endPoint: .trailing)))
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            if let trailing { StoreTimer(ends: trailing, bare: true) }
            if let info {
                Button { Haptics.tap(); info() } label: {
                    Image(systemName: "info.circle").font(.body.weight(.semibold)).foregroundStyle(.white.opacity(0.85))
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .buttonStyle(PressableStyle())
                .accessibilityLabel("Odds and rules")
                .accessibilityIdentifier("box-info")
            }
        }
        .padding(.trailing, info == nil ? Theme.Space.m : Theme.Space.xs)
        .frame(height: 44)
    }
}

private struct StoreSlant: Shape {
    func path(in rect: CGRect) -> Path {
        let cut: CGFloat = 22
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX - cut, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}

extension BoxBundle {
    /// Offer picture of a box bundle, for example offer.boxbundle.cabinetx5.
    var offerArt: String { "offer.boxbundle." + kind.rawValue + "x" + String(count) }
}

extension GoldPack {
    /// Pack picture, for example goldpack.pouch for gold.pouch.
    var art: String { "goldpack." + (id.split(separator: ".").last.map(String.init) ?? id) }
}

/// Store pictures: banners, offer art, gold and money packs. Nil until the picture exists, so the drawn look stays.
enum StoreArt {
    static func image(_ name: String) -> Image? {
        #if canImport(UIKit)
        if let ui = ArtAsset.uiImage(name) { return Image(uiImage: ui) }
        #endif
        return nil
    }
}

extension StoreSession {
    /// The server's purchase limit on an offer; nil when it has none or the Store is offline.
    func offerLimit(_ kind: String, _ id: String) -> ServerStoreInfo.OfferLimit? {
        server?.limits?.first { $0.kind == kind && $0.id == id }
    }

    /// The bundle on the Offers card: the one the server features, else the biggest saving.
    var featuredBundle: BoxBundle? {
        if let id = server?.limits?.first(where: { $0.kind == "bundle" && $0.featured })?.id,
           let b = GoldStore.boxBundles.first(where: { $0.id == id }) { return b }
        return StorePurchase.bestBundle
    }
}

extension ServerStoreInfo.OfferLimit {
    var soldOut: Bool { left <= 0 }
    var resets: Date { Date(timeIntervalSince1970: resetsAt) }
    /// "Remaining 2/3", or "Available 1/1" for a one-off offer.
    var counter: String { (cap == 1 ? "Available " : "Remaining ") + "\(max(0, left))/\(cap)" }
    /// The dark side of a tile's bottom bar: the full counter on a wide tile, "2/3" on a narrow one.
    func bar(wide: Bool) -> String { soldOut ? "SOLD OUT" : (wide ? counter.uppercased() : "\(max(0, left))/\(cap)") }
    /// When a sold-out offer returns.
    var back: String { soldOut ? "Back in " + StoreTimer.text(resets.timeIntervalSince(TrustedClock.now())) : "" }
}

/// A limited offer's counter: "Remaining 2/3", or "Sold out" with the time until it comes back.
struct StoreLimitPill: View {
    var limit: ServerStoreInfo.OfferLimit

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { tl in
            Text(limit.soldOut ? "Sold out · back in " + StoreTimer.text(limit.resets.timeIntervalSince(tl.date)) : limit.counter)
                .font(.caption2.weight(.heavy)).monospacedDigit().foregroundStyle(.white)
                .lineLimit(1).minimumScaleFactor(0.7)
                .padding(.horizontal, 8).padding(.vertical, 3)
                .background(Capsule().fill(Color.black.opacity(0.3)))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(limit.soldOut ? "Sold out" : limit.counter)
    }
}

/// The yellow gold price bar used on gold goods; tiles that are one big button use the lower one.
struct StorePriceBar: View {
    var gold: Int
    var minHeight: CGFloat = 44

    var body: some View {
        StorePriceLabel(text: gold.formatted(), gold: true, minHeight: minHeight)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Buy for " + StoreText.gold(gold))
    }
}

/// An App Store purchase as a big yellow price button.
struct StoreAppStoreButton: View {
    @Environment(PurchaseManager.self) private var purchases
    var item: PurchaseItem
    var title: String = ""
    var identifier: String = ""
    var minHeight: CGFloat = 48

    var body: some View {
        let manager: PurchaseManager = purchases
        let price: String? = manager.price(item)
        let busy: Bool = manager.inFlight == item
        Button { Haptics.tap(); manager.request(item) } label: {
            HStack(spacing: 6) {
                if busy { ProgressView().controlSize(.small).tint(StoreColors.priceInk) }
                StorePriceLabel(text: label(price, busy: busy), minHeight: minHeight)
            }
        }
        .buttonStyle(PressableStyle())
        .disabled(manager.isBusy || price == nil)
        .opacity(price == nil ? 0.6 : 1)
        .accessibilityIdentifier(identifier)
    }

    private func label(_ price: String?, busy: Bool) -> String {
        if busy { return "Working..." }
        guard let price else { return purchases.catalogLoaded ? "Unavailable" : "..." }
        return title.isEmpty ? price : title + "  " + price
    }
}

/// OFFERS: the season pass, the best box bundle and the plans, each as its picture with the name and price over it.
struct StoreOffersSection: View {
    var ask: (GoldGood) -> Void
    @ObservedObject private var season = SeasonModel.shared
    @Environment(Entitlements.self) private var ent
    private let session = StoreSession.shared

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            StoreBand(title: "Offers", tint: StoreColors.purple)
            if season.premiumOpen(plus: ent.isPlus, founder: ent.isFounder) { StoreSeasonCard() } else { passOffer }
            if let b = session.featuredBundle { bundleOffer(b, limit: session.offerLimit("bundle", b.id)) }
            ProPlansView(part: .offers)
        }
    }

    private var passOffer: some View {
        let bundle: SeasonBundle = GoldStore.seasonBundle
        let left: Int = season.pass.daysLeft(today: season.today)
        var inside: [StoreInside] = [StoreInside(symbol: "crown.fill", amount: "Premium")]
        for b in bundle.boxes { inside.append(StoreInside(art: "box." + b.kind.rawValue, amount: "+\(b.count)")) }
        if bundle.gold > 0 { inside.append(StoreInside(art: "reward.gold.55", symbol: "circle.circle.fill", amount: "+" + bundle.gold.formatted())) }
        let ends: Date? = Calendar.current.date(byAdding: .day, value: max(1, left), to: Calendar.current.startOfDay(for: Date()))
        return StoreHero(title: "Season \(season.pass.seasonNumber) Battle Pass", fact: "One season. Nothing renews.", inside: inside,
                         tint: StoreColors.pink, ends: ends, art: "offer.battlepass") {
            HStack(spacing: Theme.Space.s) {
                StoreAppStoreButton(item: .seasonBundle, identifier: "plan-season-bundle")
                StoreAppStoreButton(item: .seasonLevels, title: "+\(GoldStore.seasonLevels.tiers) tiers", identifier: "plan-season-levels")
            }
            NavigationLink {
                SeasonView().appScreen(title: "Season Pass", subtitle: "Tiers and rewards")
            } label: {
                Text("SEE EVERY REWARD").font(.caption.weight(.heavy)).foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .trailing).contentShape(Rectangle())
            }
            .buttonStyle(PressableStyle())
            .accessibilityIdentifier("store-open-pass")
        }
    }

    private func bundleOffer(_ b: BoxBundle, limit: ServerStoreInfo.OfferLimit?) -> some View {
        let closed: Bool = limit?.soldOut ?? false
        let fact: String = closed ? (limit?.back ?? "") : "\(b.savingPercent)% off"
        return StoreHero(title: "\(b.count) \(b.kind.title)es", fact: fact, inside: [StoreInside(art: "box." + b.kind.rawValue, amount: "x\(b.count)")],
                         tint: StoreColors.orange, tag: "BEST SAVING", ends: closed ? nil : limit?.resets, art: b.offerArt, item: "box." + b.kind.rawValue) {
            StoreTileBar(left: limit?.bar(wide: true) ?? "", height: 48) {
                if !closed {
                    Button { Haptics.tap(); ask(.boxBundle(b)) } label: { StorePriceBar(gold: b.price, minHeight: 48) }
                        .buttonStyle(PressableStyle())
                        .adminPrice(kind: "bundle", id: b.id, current: b.price)
                        .accessibilityIdentifier("store-featured-bundle")
                }
            }
        }
    }
}

/// BUNDLES: the other box bundles, the dearest one full width and the rest two to a row.
struct StoreBundlesSection: View {
    var ask: (GoldGood) -> Void
    private let session = StoreSession.shared

    var body: some View {
        let columns: [GridItem] = [GridItem(.flexible(), spacing: Theme.Space.s), GridItem(.flexible())]
        let featured: String? = session.featuredBundle?.id
        let bundles: [BoxBundle] = GoldStore.boxBundles.filter { (b: BoxBundle) -> Bool in b.id != featured }
            .sorted { (a: BoxBundle, b: BoxBundle) -> Bool in a.price > b.price }
        // An odd count leaves the dearest on a row of its own; an even count fills the rows.
        let lead: BoxBundle? = bundles.count % 2 == 1 ? bundles.first : nil
        let rest: [BoxBundle] = lead == nil ? bundles : Array(bundles.dropFirst())
        if !bundles.isEmpty {
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                StoreBand(title: "Bundles", tint: StoreColors.green)
                if let lead { card(lead, wide: true).padding(.horizontal, Theme.Space.m) }
                LazyVGrid(columns: columns, spacing: Theme.Space.s) {
                    ForEach(rest) { (b: BoxBundle) in card(b, wide: false) }
                }
                .padding(.horizontal, Theme.Space.m)
            }
        }
    }

    private func card(_ b: BoxBundle, wide: Bool) -> some View {
        let limit: ServerStoreInfo.OfferLimit? = session.offerLimit("bundle", b.id)
        let closed: Bool = limit?.soldOut ?? false
        let scene: Image? = StoreArt.image(b.offerArt)
        let fact: String = closed ? (limit?.back ?? "") : "\(b.savingPercent)% off"
        return Button { Haptics.tap(); ask(.boxBundle(b)) } label: {
            StoreTile(title: "\(b.count) \(b.kind.title)es", fact: fact, inside: [StoreInside(art: "box." + b.kind.rawValue, amount: "x\(b.count)")],
                      left: limit?.bar(wide: wide) ?? "", tint: StoreColors.green, height: wide ? 230 : 190, fills: scene != nil, wide: wide,
                      barHeight: wide ? 44 : 36) {
                if let scene { StoreFill(picture: scene) } else { BoxPicture(kind: b.kind, size: wide ? 150 : 104).padding(.top, 4) }
            } price: {
                StorePriceBar(gold: b.price, minHeight: wide ? 44 : 36).opacity(closed ? 0.5 : 1)
            }
        }
        .buttonStyle(PressableStyle())
        .disabled(closed)
        .adminPrice(kind: "bundle", id: b.id, current: b.price)
        .accessibilityIdentifier("store-bundle-\(b.id)")
    }
}

/// TODAY'S SHELF: a daily pick of cosmetics, the same for every player, until midnight UTC.
struct StoreShelfSection: View {
    var ask: (GoldGood) -> Void
    private let session = StoreSession.shared

    var body: some View {
        let picks: [ShelfPick] = session.shelf
        let owned: Set<String> = SeasonModel.shared.pass.owned
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            StoreBand(title: "Today's shelf", tint: StoreColors.blue, trailing: StoreTimer.nextServerDay)
            if picks.isEmpty {
                Text("The shelf opens once the Store is online.").textStyle(.caption).padding(.horizontal, Theme.Space.m)
            } else {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Theme.Space.s), count: 3), spacing: Theme.Space.s) {
                    ForEach(picks) { (p: ShelfPick) in
                        ShelfTile(pick: p, owned: owned.contains(p.id)) { ask(.cosmetic(p.item)) }
                            .adminPrice(kind: "item", id: p.id, current: p.price)
                    }
                }
                .padding(.horizontal, Theme.Space.m)
            }
            NavigationLink { StoreShelfView() } label: {
                HStack(spacing: Theme.Space.s) {
                    StoreItemPicture(name: "saveSlot.slot.extra", symbol: "square.stack.3d.up.fill", size: 36)
                    Text("Save slots").font(.subheadline.weight(.heavy)).foregroundStyle(.white)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(.white.opacity(0.8))
                }
                .padding(.horizontal, Theme.Space.m).frame(minHeight: 48)
                .background(RoundedRectangle(cornerRadius: StoreColors.corner, style: .continuous).fill(LinearGradient(colors: [StoreColors.violet, StoreColors.night], startPoint: .leading, endPoint: .trailing)))
                .contentShape(Rectangle())
            }
            .buttonStyle(PressableStyle())
            .padding(.horizontal, Theme.Space.m)
            .accessibilityIdentifier("store-shelf")
        }
    }
}

struct ShelfTile: View {
    var pick: ShelfPick
    var owned: Bool
    var buy: () -> Void

    var body: some View {
        let c: GoldCosmetic = pick.item
        Button { Haptics.tap(); buy() } label: {
            StoreTile(title: c.item.title, tag: c.rarity.title.uppercased(), tagTint: Color.white, tint: c.rarity.storeTint) {
                ItemArt(cosmetic: c, size: 80).padding(.top, 20)
            } price: {
                if owned {
                    Text("OWNED").font(.caption.weight(.heavy)).foregroundStyle(.white).frame(maxWidth: .infinity, minHeight: 36)
                } else {
                    StorePriceBar(gold: pick.price, minHeight: 36)
                }
            }
        }
        .buttonStyle(PressableStyle())
        .disabled(owned)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("shelf-" + c.id)
    }
}

/// MONEY: game money bought with gold, a three-column grid. The first tile is the free pack; each pack sells a few times a day.
struct StoreMoneySection: View {
    var ask: (GoldGood) -> Void

    var body: some View {
        let columns: [GridItem] = Array(repeating: GridItem(.flexible(), spacing: Theme.Space.s), count: 3)
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            StoreBand(title: "Money", tint: StoreColors.green)
            LazyVGrid(columns: columns, spacing: Theme.Space.s) {
                FreeMoneyTile()
                ForEach(MoneyPacks.packs, id: \.id) { (pack: MoneyPack) in
                    MoneyPackTile(pack: pack) { ask(.moneyPack(pack)) }
                }
            }
            .padding(.horizontal, Theme.Space.m)
        }
    }
}

struct MoneyPackTile: View {
    var pack: MoneyPack
    var buy: () -> Void
    private let session = StoreSession.shared

    var body: some View {
        let limit: ServerStoreInfo.OfferLimit? = session.offerLimit("money", pack.id)
        let cash: Bool = session.canSellForCash
        let open: Bool = cash && !(limit?.soldOut ?? false)
        Button { Haptics.tap(); buy() } label: {
            StoreTile(title: pack.name, fact: cash ? StorePurchase.moneyText(pack) : "Open a game", left: limit?.bar(wide: false) ?? "",
                      tag: pack.bonusPercent > 0 ? "+\(pack.bonusPercent)%" : nil, tint: StoreColors.green, height: 180) {
                StoreItemPicture(name: "moneypack." + pack.id, symbol: "banknote.fill", size: 96).padding(.top, 8)
            } price: {
                StorePriceBar(gold: pack.gold, minHeight: 36)
            }
            .opacity(open ? 1 : 0.55)
        }
        .buttonStyle(PressableStyle())
        .disabled(!open)
        .accessibilityIdentifier("money-" + pack.id)
    }
}

struct FreeMoneyTile: View {
    @Environment(AdCoordinator.self) private var ads
    @State private var busy = false
    private let session = StoreSession.shared

    var body: some View {
        let pack: MoneyPack = MoneyPacks.free
        let used: Int = ads.freeMoneyUsed
        let left: Int = ads.freeMoneyLeft
        let ready: Bool = used >= 0 && ads.canOfferFreeMoney && session.canSellForCash && !busy
        Button { Haptics.tap(); claim() } label: {
            StoreTile(title: "Free pack", fact: session.canSellForCash ? StorePurchase.moneyText(pack) : "Open a game",
                      left: "\(left)/\(MoneyPacks.freePerDay)", tag: "WATCH AD", tint: StoreColors.cyan, height: 180) {
                StoreItemPicture(name: "moneypack." + pack.id, symbol: "play.rectangle.fill", size: 96).padding(.top, 8)
            } price: {
                HStack(spacing: 4) {
                    Image(systemName: "play.fill").font(.caption2.weight(.black))
                    Text("FREE").font(.subheadline.weight(.heavy))
                }
                .foregroundStyle(StoreColors.priceInk)
                .frame(maxWidth: .infinity, minHeight: 36)
                .background(StoreColors.yellow)
            }
            .opacity(ready ? 1 : 0.55)
        }
        .buttonStyle(PressableStyle())
        .disabled(!ready)
        .accessibilityLabel("Free money pack, watch an ad. \(left) left today.")
        .accessibilityIdentifier("money-free")
    }

    private func claim() {
        busy = true
        Task {
            if await ads.watchForFreeMoney(), await session.claimFreeMoney() { Haptics.success() }
            busy = false
        }
    }
}

/// FREE GOLD: what one ad pays and the Supporter progress; the full terms open from the info button.
struct StoreFreeGoldSection: View {
    private let session = StoreSession.shared
    @State private var detail: StoreDetail?

    var body: some View {
        let t: ServerStoreInfo.AdTerms? = session.adTerms
        let base: Int = t?.baseGold ?? 1
        let plus: Int = t?.supporterGold ?? 2
        let wait: Int = (t?.baseCooldown ?? 300) / 60
        let shortWait: Int = (t?.supporterCooldown ?? 180) / 60
        let perDay: Int = t?.perDay ?? 10
        let ads: Int = t?.supporterAds ?? 50
        let rules: [String] = [
            "Tap the round ad button on Home or here: one ad pays \(StoreText.gold(base)), up to \(perDay) ads a day, with \(wait) minutes between ads.",
            "Buy anything with real money, or watch \(ads) ads, and you become a Supporter for good: a Supporter badge on your player card, \(StoreText.gold(plus)) per ad instead of \(base), and \(shortWait) minutes between ads instead of \(wait). That is all: no edge in the game.",
        ]
        StoreHero(title: "Free gold", fact: "+\(base) per ad \u{00B7} \(perDay) a day", tint: StoreColors.pink, item: "reward.gold.55", top: 40,
                  infoID: "store-supporter-rules", info: { detail = StoreDetail(title: "Free gold", lines: rules) }) {
            HStack(spacing: Theme.Space.s) {
                SupporterMark()
                if session.isSupporter {
                    Text("You are a Supporter").font(.caption.weight(.heavy)).foregroundStyle(.white)
                } else if let t {
                    Text("Ads watched \(min(t.watched, ads))/\(ads)").font(.caption.weight(.heavy)).monospacedDigit().foregroundStyle(.white)
                }
            }
        }
        .centerSheet(item: $detail) { (d: StoreDetail) in StoreDetailCard(detail: d) }
    }
}
