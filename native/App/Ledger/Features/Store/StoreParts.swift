import SwiftUI
import Simulation
import Countries

extension StoreError {
}

enum StoreText {
    static func gold(_ n: Int) -> String { n == 1 ? "1 gold" : "\(n.formatted()) gold" }

    static func timeLeft(_ seconds: Double) -> String {
        let s: Int = Int(saturating: seconds.rounded(.down))
        if s <= 0 { return "Ended" }
        if s >= 3_600 { return "\(s / 3_600)h \(String(format: "%02d", (s % 3_600) / 60))m" }
        if s >= 60 { return "\(s / 60)m \(String(format: "%02d", s % 60))s" }
        return "\(s)s"
    }

    static let goldRule = "Gold buys cosmetics, boxes and in-game money. It cannot be cashed out, and money bought with gold stays in the game. Players can sell looks to each other for gold. Artifacts are traded for cash in auctions, which take a \(Figures.percentPoints(Double(AuctionRules.feePercent), decimals: 0)) fee out of the economy."
}

struct LockNote: View {
    var text: String

    var body: some View {
        HStack(spacing: MB.Space.xs) {
            MBIconView(.lock, size: 14, color: MB.inkSoft)
            Text(text).mbText(.caption).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}

struct ArtifactRow: View {
    var item: ArtifactItem
    var trailing: String = ""

    var body: some View {
        let def: ArtifactDef? = ArtifactCatalog.def(item.defID)
        MBRow(title: def?.name ?? "Artifact", subtitle: subtitle(def)) {
            if let def { ItemArt(artifact: def, size: 40) }
            else { RoundedRectangle(cornerRadius: MB.Radius.thumb, style: .continuous).fill(MB.well).frame(width: 40, height: 40) }
        } trailing: {
            if !trailing.isEmpty { Text(trailing).mbText(.rowFigure).monospacedDigit() }
        }
    }

    private func subtitle(_ def: ArtifactDef?) -> String {
        var parts: [String] = []
        if let r = def?.rarity { parts.append(r.title) }
        parts.append(ArtifactCatalog.label(item))
        if item.isFirstOwner { parts.append("First owner") }
        if item.isBound { parts.append("Bound") }
        return parts.joined(separator: " \u{00B7} ")
    }
}

struct BoxOddsTable: View {
    var kind: BoxKind
    var showRows = true

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            let rarities: [(rarity: BoxRarity, percent: Double)] = StoreOdds.shares(kind)
            VStack(spacing: MB.Space.xs) {
                ForEach(0..<rarities.count, id: \.self) { (i: Int) in
                    let tone: MBRarity = MBRarity(rarities[i].rarity)
                    HStack(spacing: MB.Space.s) {
                        Circle().fill(tone.vivid).frame(width: 10, height: 10)
                            .mbGlow(tone.vivid.opacity(tone.glowOpacity), radius: tone.glowRadius)
                        Text(rarities[i].rarity.title).mbText(.name)
                        Spacer(minLength: MB.Space.s)
                        Text(Figures.percentPoints(rarities[i].percent, decimals: 2)).mbText(.rowFigure).monospacedDigit().mbFixedUnlessLarge()
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .frame(maxWidth: .infinity)
            .mbCard(lift: .flat)
            if showRows {
                let lines: [(title: String, percent: Double)] = StoreOdds.prizes(kind, cash: StoreSession.shared.cashText)
                VStack(alignment: .leading, spacing: MB.Space.s) {
                    Text("Every prize").mbText(.cardTitle)
                    ForEach(0..<lines.count, id: \.self) { (i: Int) in
                        HStack {
                            Text(lines[i].title).mbText(.caption).fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: MB.Space.s)
                            Text(Figures.percentPoints(lines[i].percent, decimals: 2)).mbText(.caption).monospacedDigit().mbFixedUnlessLarge()
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .mbCard(lift: .flat)
            }
        }
    }
}

struct BoxWorthText: View {
    var kind: BoxKind

    var body: some View {
        Text(valueNote).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
    }

    private var valueNote: String {
        if kind.isCardPack {
            return "A card pack holds one card and no gold or cash. About \(Figures.percent(BoxOdds.animatedPercent(kind) / 100, decimals: 1)) of these packs hold an animated card. The pack costs \(StoreText.gold(kind.price)); the cards are numbered and can be sold at auction for cash."
        }
        let avg: Double = BoxOdds.expectedGold(kind)
        let avgText: String = NumberStyle.home.number(avg, decimals: 1)
        let money: String = BoxOdds.moneyPercent(kind) > 0
            ? " About \(Figures.percent(BoxOdds.moneyPercent(kind) / 100, decimals: 2)) of boxes hold a cash prize for your game account, never more than \(StoreSession.shared.cashText?(BoxOdds.largestMoney(kind)) ?? "\(BoxOdds.largestMoney(kind)) in the reference economy, scaled to your country's money"). Gold can also buy game money in the Store, but a prize is never turned into gold."
            : ""
        if kind.isPaid {
            return "Gold prizes are small: the most a gold prize holds is \(StoreText.gold(BoxOdds.largestGold(kind))), and on average a box returns \(avgText) gold for a price of \(StoreText.gold(kind.price)). The value is in the cosmetics, the artifacts you can sell at auction for cash, and now and then a cash prize." + money
        }
        return "A free box holds a cosmetic, an artifact, a little gold or, rarely, cash. On average it holds \(avgText) gold, and about 1 in \(BoxOdds.totalWeight / BoxOdds.doubleGoldChance) gold prizes is doubled." + money
    }
}
