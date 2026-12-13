import SwiftUI
import Simulation

extension BoxBundle {
    var offerArt: String { "offer.boxbundle." + kind.rawValue + "x" + String(count) }
}

extension GoldPack {
    var art: String { "goldpack." + (id.split(separator: ".").last.map(String.init) ?? id) }
}

enum StoreArt {
    static func source(_ name: String) -> ArtSource? { ArtAsset.source(name) }
}

extension StoreSession {
    func offerLimit(_ kind: String, _ id: String) -> ServerStoreInfo.OfferLimit? {
        server?.limits?.first { $0.kind == kind && $0.id == id }
    }

    var featuredBundle: BoxBundle? {
        if let id = server?.limits?.first(where: { $0.kind == "bundle" && $0.featured })?.id,
           let b = GoldStore.boxBundles.first(where: { $0.id == id }) { return b }
        return StorePurchase.bestBundle
    }
}

extension ServerStoreInfo.OfferLimit {
    var soldOut: Bool { left <= 0 }
    var resets: Date { Date(timeIntervalSince1970: resetsAt) }
    var back: String { soldOut ? "Back in " + StoreTimer.text(resets.timeIntervalSince(TrustedClock.now())) : "" }
}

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
            VStack(alignment: .leading, spacing: MB.Space.s) {
                StoreInsideRow(items: inside, size: 30)
                StoreNextRewards()
            }
        } actions: {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                VStack(spacing: MB.Space.s) {
                    StoreAppStoreButton(item: .seasonBundle, title: labeled(.seasonBundle, "Pass"), identifier: "plan-season-bundle", style: .onGold)
                    StoreAppStoreButton(item: .seasonLevels, title: labeled(.seasonLevels, "Pass + \(GoldStore.seasonLevels.tiers) tiers"), identifier: "plan-season-levels", style: .onGold)
                }
                Text("The second also unlocks \(GoldStore.seasonLevels.tiers) tiers at once.").mbText(.caption, color: MB.inkSoft)
                Button { MBHaptics.play(.tick); openPass() } label: { Text("See every reward").frame(maxWidth: .infinity, alignment: .trailing) }
                    .buttonStyle(MBQuietButtonStyle())
                    .accessibilityIdentifier("store-open-pass")
            }
        }
    }

    private var passOpen: some View {
        StoreOfferCard(title: offer.title, fact: offer.fact, art: offer.art, tag: offer.ready > 0 ? (offer.ready == 1 ? "1 reward ready" : "\(offer.ready) rewards ready") : nil) {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                PassTrack(progress: offer.progress)
                StoreNextRewards()
            }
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
                    HStack(spacing: MB.Space.snug) {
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

    private func labeled(_ item: PurchaseItem, _ prefix: String) -> String {
        purchases.price(item).map { (p: String) -> String in prefix + " \u{00B7} " + p } ?? ""
    }
}

private struct PassTrack: View {
    var progress: Double
    @State private var shown: Double

    init(progress: Double) {
        self.progress = progress
        _shown = State(initialValue: progress)
    }

    var body: some View {
        GeometryReader { geo in
            let x: CGFloat = geo.size.width * CGFloat(shown)
            ZStack(alignment: .leading) {
                Capsule().fill(MB.brass.opacity(0.2)).frame(height: 6)
                Capsule().fill(MB.brass).frame(width: x, height: 6)
                Circle().fill(MB.brassHi).frame(width: 12, height: 12).offset(x: max(0, x - 6))
            }
            .frame(maxHeight: .infinity)
        }
        .frame(height: 12)
        .onChange(of: progress) { _, new in withAnimation(MBMotion.gauge) { shown = new } }
        .accessibilityHidden(true)
    }
}

struct StoreBundlesSection: View {
    var bundles: [BundleSummary]
    var ask: (GoldGood) -> Void
    var showsHeader = true

    var body: some View {
        if !bundles.isEmpty {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                if showsHeader { StoreSectionHeader(title: "Bundles") }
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

struct StoreNextRewards: View {
    @ObservedObject private var season = SeasonModel.shared

    private var rewards: [SeasonReward] {
        let pass: SeasonPass = season.pass
        var out: [SeasonReward] = []
        var tier: Int = pass.tier + 1
        while out.count < 4 && tier <= SeasonPass.tierCount {
            if let r = pass.reward(.free, tier: tier) { out.append(r) }
            if out.count < 4, let r = pass.reward(.premium, tier: tier) { out.append(r) }
            tier += 1
        }
        return out
    }

    var body: some View {
        let next: [SeasonReward] = rewards
        if !next.isEmpty {
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                Text("Next rewards").mbText(.micro, color: MB.inkSoft)
                HStack(spacing: MB.Space.s) {
                    ForEach(next, id: \.id) { (r: SeasonReward) in
                        RewardThumb(item: .reward(r, r.rarity), size: 40, opensPreview: false)
                    }
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("store-next-rewards")
        }
    }
}
