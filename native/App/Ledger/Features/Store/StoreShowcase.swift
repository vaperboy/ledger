import SwiftUI
import Simulation

struct StoreGoldChip: View {
    var amount: Int
    private let session = StoreSession.shared

    var body: some View {
        HStack(spacing: Theme.Space.xs) {
            StoreCoin(size: 20)
            Text(session.isAdmin ? "Unlimited" : amount.formatted()).textStyle(.headline, tint: Theme.ink, numeric: true)
        }
        .padding(.horizontal, Theme.Space.m).frame(minHeight: 36)
        .background(Capsule().fill(Theme.surfaceRaised))
        .overlay(Capsule().strokeBorder(StoreColors.yellow.opacity(0.6), lineWidth: 1))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(session.isAdmin ? "Unlimited gold" : StoreText.gold(amount))
        .accessibilityIdentifier("store-gold")
    }
}

/// The pass once premium is open: its picture, the level and days left, progress and a way in.
struct StoreSeasonCard: View {
    @ObservedObject private var model = SeasonModel.shared
    @Environment(Entitlements.self) private var ent

    var body: some View {
        let pass: SeasonPass = model.pass
        let left: Int = pass.daysLeft(today: model.today)
        let ready: Int = pass.claimableCount(isPlus: model.premiumOpen(plus: ent.isPlus, founder: ent.isFounder))
        let fill: Double = pass.isComplete ? 1 : (Double(pass.tier) + pass.tierProgress) / Double(SeasonPass.tierCount)
        let level: String = pass.isComplete ? "All \(SeasonPass.tierCount) tiers" : "Level \(pass.tier)/\(SeasonPass.tierCount)"
        let days: String = left == 1 ? "ends tomorrow" : "\(left) days left"
        let tag: String? = ready == 0 ? nil : (ready == 1 ? "1 reward ready" : "\(ready) rewards ready")
        StoreHero(title: "Season \(pass.seasonNumber) pass", fact: level + " \u{00B7} " + days, tint: StoreColors.pink, tag: tag, art: "offer.seasonlevels") {
            GeometryReader { (g: GeometryProxy) in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.25))
                    Capsule().fill(StoreColors.yellow).frame(width: max(8, g.size.width * fill))
                }
            }
            .frame(height: 10)
            .accessibilityHidden(true)
            NavigationLink {
                SeasonView().appScreen(title: "Season Pass", subtitle: "Tiers and rewards")
            } label: {
                StorePriceLabel(text: "Open pass", minHeight: 44)
            }
            .buttonStyle(PressableStyle())
            .accessibilityIdentifier("store-open-pass")
        }
    }
}

struct BoxTile: View {
    var kind: BoxKind

    var body: some View {
        let tint: Color = kind == .elite ? StoreColors.red : (kind == .grand || kind == .cardElite ? StoreColors.purple : (kind.isCardPack ? StoreColors.blue : StoreColors.orange))
        StoreTile(title: kind.title, tint: tint) {
            BoxPicture(kind: kind, size: 96).padding(.top, 6)
        } price: {
            StorePriceBar(gold: kind.price, minHeight: 36)
        }
        .accessibilityElement(children: .combine)
    }
}

/// A box waiting in the player's stock: its picture, how many, and Open.
struct StockBoxTile: View {
    var kind: BoxKind
    var count: Int

    var body: some View {
        StoreTile(title: kind.title, tag: "x\(count)", tint: StoreColors.cyan, height: 150) {
            BoxPicture(kind: kind, size: 84).padding(.top, 4)
        } price: {
            StorePriceLabel(text: "OPEN", minHeight: 36)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(kind.title), \(count) in stock. Open it")
    }
}

struct PackTile: View {
    var pack: GoldPack
    var first: Bool
    var best: Bool
    var popular: Bool = false
    var wide: Bool = false

    var body: some View {
        let gold: Int = GoldStore.totalGold(pack, firstPurchase: first)
        let tagTint: Color = best ? StoreColors.red : (popular ? StoreColors.pink : StoreColors.green)
        StoreTile(title: pack.name, fact: "+" + gold.formatted(), tag: tag, tagTint: tagTint, tint: StoreColors.orange, height: wide ? 210 : 176, ring: best || popular,
                  wide: wide, barHeight: 44) {
            packArt
        } price: {
            StoreAppStoreButton(item: .goldPack(pack.id), identifier: "pack-" + pack.id, minHeight: 44)
        }
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder private var packArt: some View {
        let side: CGFloat = wide ? 150 : 96
        ArtLoaded(source: StoreArt.source(pack.art), size: CGSize(width: side, height: side)) { phase in
            switch phase {
            case .image(let picture): picture.resizable().scaledToFit().frame(width: side, height: side).padding(.top, 10).accessibilityHidden(true)
            case .loading: ArtPlaceholder(shape: .rounded(0.22)).frame(width: side, height: side).padding(.top, 10)
            case .missing: StoreCoin(size: 64).padding(.top, 22)
            }
        }
    }

    private var tag: String? {
        if best { return "BEST VALUE" }
        if popular { return "POPULAR" }
        return first ? "+BONUS" : nil
    }
}
