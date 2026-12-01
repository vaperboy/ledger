import SwiftUI
import Simulation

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
    static func source(_ name: String) -> ArtSource? { ArtAsset.source(name) }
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
    /// When a sold-out offer returns.
    var back: String { soldOut ? "Back in " + StoreTimer.text(resets.timeIntervalSince(TrustedClock.now())) : "" }
}

/// An App Store purchase as a lit price button.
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
        Button { MBHaptics.play(.tick); manager.request(item) } label: {
            StorePricePill(text: label(price, busy: busy)).frame(maxWidth: .infinity, minHeight: minHeight)
        }
        .buttonStyle(MBPressStyle())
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

/// The offer of the day: the season pass, or the featured bundle once the season is over.
struct StoreOffersSection: View {
    @Environment(PurchaseManager.self) private var purchases
    var offer: OfferSummary
    var ask: (GoldGood) -> Void
    var openPass: () -> Void

    var body: some View {
        switch offer.kind {
        case .pass: pass
        case .passOpen: passOpen
        case .bundle: bundle
        case .none: EmptyView()
        }
    }

    private var pass: some View {
        let bundle: SeasonBundle = GoldStore.seasonBundle
        var inside: [StoreInside] = [StoreInside(symbol: "crown.fill", amount: "Premium")]
        for b in bundle.boxes { inside.append(StoreInside(item: .box(b.kind), amount: "+\(b.count)")) }
        if bundle.gold > 0 { inside.append(StoreInside(item: .gold(bundle.gold), amount: "+" + bundle.gold.formatted())) }
        return StoreOfferCard(title: offer.title, fact: offer.fact, art: offer.art) {
            StoreInsideRow(items: inside, size: 30)
        } actions: {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                HStack(spacing: MB.Space.s) {
                    purchase(.seasonBundle, prefix: "Pass", identifier: "plan-season-bundle")
                    purchase(.seasonLevels, prefix: "Pass + \(GoldStore.seasonLevels.tiers) tiers", identifier: "plan-season-levels")
                }
                Text("The second also unlocks \(GoldStore.seasonLevels.tiers) tiers at once.").mbText(.caption, color: MB.brassInkSoft)
                Button { MBHaptics.play(.tick); openPass() } label: { Text("See every reward").frame(maxWidth: .infinity, alignment: .trailing) }
                    .buttonStyle(MBQuietButtonStyle())
                    .accessibilityIdentifier("store-open-pass")
            }
        }
    }

    private var passOpen: some View {
        StoreOfferCard(title: offer.title, fact: offer.fact, art: offer.art, tag: offer.ready > 0 ? (offer.ready == 1 ? "1 reward ready" : "\(offer.ready) rewards ready") : nil) {
            PassTrack(progress: offer.progress)
        } actions: {
            Button { MBHaptics.play(.tick); openPass() } label: { Text("Open pass").frame(maxWidth: .infinity) }
                .buttonStyle(MBSecondaryButtonStyle(size: .regular, onGold: true))
                .accessibilityIdentifier("store-open-pass")
        }
    }

    private var bundle: some View {
        let b: BoxBundle? = offer.bundle
        return StoreOfferCard(title: offer.title, fact: offer.back ?? offer.fact, art: offer.art) {
            if let b { StoreInsideRow(items: [StoreInside(item: .box(b.kind), amount: "\u{00D7}\(b.count)")], size: 30) }
        } actions: {
            if let b, offer.back == nil {
                Button { MBHaptics.play(.tick); ask(.boxBundle(b)) } label: {
                    HStack(spacing: 6) {
                        MBIconView(.coin, size: 14, color: MB.brassPale)
                        Text(b.price.formatted()).monospacedDigit()
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(MBSecondaryButtonStyle(size: .regular, onGold: true))
                .accessibilityIdentifier("store-featured-bundle")
            }
        }
    }

    private func purchase(_ item: PurchaseItem, prefix: String, identifier: String) -> some View {
        let price: String? = purchases.price(item)
        return Button { MBHaptics.play(.tick); purchases.request(item) } label: {
            Text(prefix + " \u{00B7} " + (price ?? (purchases.catalogLoaded ? "n/a" : "...")))
                .lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity)
        }
        .buttonStyle(MBSecondaryButtonStyle(size: .regular, onGold: true))
        .disabled(purchases.isBusy || price == nil)
        .accessibilityIdentifier(identifier)
    }
}

private struct PassTrack: View {
    var progress: Double
    @State private var shown = 0.0

    var body: some View {
        GeometryReader { geo in
            let x: CGFloat = geo.size.width * CGFloat(shown)
            ZStack(alignment: .leading) {
                Capsule().fill(MB.brassInk.opacity(0.15)).frame(height: 6)
                Capsule().fill(MB.brassInk.opacity(0.8)).frame(width: x, height: 6)
                Circle().fill(MB.brassInk).frame(width: 12, height: 12).offset(x: max(0, x - 6))
            }
            .frame(maxHeight: .infinity)
        }
        .frame(height: 12)
        .onAppear { withAnimation(MBMotion.gauge) { shown = progress } }
        .onChange(of: progress) { _, new in withAnimation(MBMotion.gauge) { shown = new } }
        .accessibilityHidden(true)
    }
}

/// The other box bundles, the dearest one full width when the count is odd.
struct StoreBundlesSection: View {
    var bundles: [BundleSummary]
    var ask: (GoldGood) -> Void

    var body: some View {
        if !bundles.isEmpty {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                StoreSectionHeader(title: "Bundles")
                if let lead = bundles.first(where: { $0.wide }) { card(lead) }
                LazyVGrid(columns: [GridItem(.flexible(), spacing: MB.Space.gutter), GridItem(.flexible())], spacing: MB.Space.gutter) {
                    ForEach(bundles.filter { !$0.wide }) { (b: BundleSummary) in card(b) }
                }
            }
        }
    }

    private func card(_ s: BundleSummary) -> some View {
        let b: BoxBundle = s.bundle
        let scene: Bool = StoreArt.source(b.offerArt) != nil
        return StoreCard(size: s.wide ? .wide : .half, name: s.title, fact: s.fact, counter: s.counter, soldOutBack: s.back,
                         scene: scene ? .file(b.offerArt) : nil, price: StorePricePill(gold: b.price), action: { ask(.boxBundle(b)) }) {
            BundleStack(kind: b.kind, count: b.count)
        }
        .accessibilityIdentifier("store-bundle-\(b.id)")
    }
}

private struct BundleStack: View {
    var kind: BoxKind
    var count: Int

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            ZStack {
                BoxPicture(kind: kind, size: 64).offset(x: -14, y: 6)
                BoxPicture(kind: kind, size: 64).offset(x: 14, y: 6)
                BoxPicture(kind: kind, size: 64)
            }
            Text("\u{00D7}\(count)").mbText(.cardFigure).offset(x: 24, y: 6)
        }
        .frame(width: 80, height: 80)
    }
}

/// Today's shelf: a daily pick of cosmetics, the same for every player, until midnight UTC.
struct StoreShelfSection: View {
    var picks: [ShelfPick]
    var owned: Set<String>
    var ask: (GoldGood) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            StoreSectionHeader(title: "Today's shelf", ends: StoreTimer.nextServerDay)
            if picks.isEmpty {
                Text("The shelf opens once the Store is online.").mbText(.caption, color: MB.inkSoft)
            } else {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: MB.Space.gutter), count: 3), spacing: MB.Space.gutter) {
                    ForEach(Array(picks.enumerated()), id: \.offset) { (i: Int, p: ShelfPick) in
                        FlipSlot(key: p.id + (owned.contains(p.id) ? ".owned" : ""), face: ShelfFace(pick: p, owned: owned.contains(p.id)), delay: Double(i) * 0.08) { (f: ShelfFace) in
                            ShelfTile(pick: f.pick, owned: f.owned) { ask(.cosmetic(f.pick.item)) }
                        }
                    }
                }
            }
        }
    }
}

struct ShelfFace {
    var pick: ShelfPick
    var owned: Bool
}

struct FlipSlot<Face, Content: View>: View {
    var key: String
    var face: Face
    var delay: Double
    @ViewBuilder var content: (Face) -> Content
    @Environment(\.mbMotion) private var motion
    @State private var shown: Face?
    @State private var shownKey: String?
    @State private var incoming: Face?
    @State private var angle = 0.0

    var body: some View {
        let current: Face = shown ?? face
        Group {
            if let incoming {
                FlipFaces(angle: angle, front: content(incoming), back: content(current))
            } else {
                content(current).id(shownKey ?? key).transition(.opacity)
            }
        }
        .onAppear { shown = face; shownKey = key }
        .onChange(of: key) { _, new in turn(to: face, key: new) }
    }

    private func turn(to next: Face, key new: String) {
        if motion.reduceMotion {
            withAnimation(.easeOut(duration: 0.15)) { shown = next; shownKey = new }
            return
        }
        incoming = next
        angle = 0
        withAnimation(.easeInOut(duration: 0.45).delay(delay)) {
            angle = 180
        } completion: {
            shown = next
            shownKey = new
            var t = Transaction()
            t.disablesAnimations = true
            withTransaction(t) { incoming = nil; angle = 0 }
        }
    }
}

struct ShelfTile: View {
    var pick: ShelfPick
    var owned: Bool
    var buy: () -> Void

    var body: some View {
        let c: GoldCosmetic = pick.item
        StoreCard(name: c.item.title, rarity: MBRarity(c.rarity), flat: true, price: StorePricePill(gold: pick.price), owned: owned, action: buy) {
            RewardPicture(item: Unlockable(c), size: 80)
        }
        .accessibilityIdentifier("shelf-" + c.id)
    }
}

/// Game money bought with gold. The first card is the free pack; each pack sells a few times a day.
struct StoreMoneySection: View {
    var money: [MoneySummary]
    var canSellForCash: Bool
    var ask: (GoldGood) -> Void
    var claimFree: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            StoreSectionHeader(title: "Money")
            if !canSellForCash { Text("Open a game to buy money").mbText(.caption, color: MB.inkSoft) }
            LazyVGrid(columns: [GridItem(.flexible(), spacing: MB.Space.gutter), GridItem(.flexible())], spacing: MB.Space.gutter) {
                ForEach(money) { (m: MoneySummary) in
                    if m.isFree { FreeMoneyTile(summary: m, claim: claimFree) } else { MoneyPackTile(summary: m) { ask(.moneyPack(m.pack)) } }
                }
            }
        }
    }
}

struct MoneyPackTile: View {
    var summary: MoneySummary
    var buy: () -> Void

    var body: some View {
        StoreCard(name: summary.name, fact: summary.fact, counter: summary.counter, tag: summary.tag, soldOutBack: summary.back,
                  price: StorePricePill(gold: summary.pack.gold), action: buy) {
            StoreItemPicture(name: "moneypack." + summary.pack.id, symbol: "banknote.fill", size: 80)
        }
        .disabled(!summary.open && summary.back == nil)
        .accessibilityIdentifier("money-" + summary.pack.id)
    }
}

struct FreeMoneyTile: View {
    var summary: MoneySummary
    var claim: () -> Void

    var body: some View {
        StoreCard(name: summary.name, fact: summary.fact, counter: summary.counter, tag: summary.tag,
                  price: StorePricePill(text: "Free"), action: claim) {
            StoreItemPicture(name: "moneypack." + summary.pack.id, symbol: "play.rectangle.fill", size: 80)
        }
        .disabled(!summary.open)
        .accessibilityLabel("Free money pack, watch an ad. " + summary.counter)
        .accessibilityIdentifier("money-free")
    }
}

/// What one ad pays and the Supporter progress, as the content of the Free gold sheet.
struct StoreFreeGoldSection: View {
    private let session = StoreSession.shared

    var body: some View {
        let t: ServerStoreInfo.AdTerms? = session.adTerms
        let base: Int = t?.baseGold ?? 1
        let plus: Int = t?.supporterGold ?? 2
        let wait: Int = (t?.baseCooldown ?? 300) / 60
        let shortWait: Int = (t?.supporterCooldown ?? 180) / 60
        let perDay: Int = t?.perDay ?? 10
        let ads: Int = t?.supporterAds ?? 50
        let watched: Int = min(t?.watched ?? 0, ads)
        VStack(alignment: .leading, spacing: MB.Space.m) {
            Text("Tap the round ad button on Home or here: one ad pays \(StoreText.gold(base)), up to \(perDay) ads a day, with \(wait) minutes between ads.")
                .mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            Text("Buy anything with real money, or watch \(ads) ads, and you become a Supporter for good: a Supporter badge on your player card, \(StoreText.gold(plus)) per ad instead of \(base), and \(shortWait) minutes between ads instead of \(wait). That is all: no edge in the game.")
                .mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: MB.Space.m) {
                SupporterMark()
                if session.isSupporter {
                    Text("You are a Supporter").mbText(.name)
                } else if t != nil {
                    MBRingGauge(value: Double(watched) / Double(max(1, ads)), label: "Ads watched", tone: .brass, size: .s44)
                    Text("Ads watched \(watched) of \(ads)").mbText(.name).monospacedDigit()
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityIdentifier("store-supporter-rules")
    }
}
