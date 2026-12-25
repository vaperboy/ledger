import SwiftUI
import Businesses
import Simulation

struct ShortOfGoldCard: View {
    var needed: Int = 0
    var art: String? = nil
    var what: String = ""
    var onFree: (() -> Void)? = nil
    var onPacks: () -> Void
    @Environment(\.dismiss) private var systemDismiss
    @Environment(\.popupClose) private var popupClose
    private func close() { if let c = popupClose { c() } else { systemDismiss() } }

    var body: some View {
        let session: StoreSession = StoreSession.shared
        let have: Int = session.available
        let short: Int = max(0, needed - have)
        VStack(spacing: MB.Space.m) {
            VStack(spacing: MB.Space.xs) {
                if let art { StoreItemPicture(name: art, symbol: "shippingbox.fill", size: 96) }
                if !what.isEmpty { Text(what + " costs " + StoreText.gold(needed) + ".").mbText(.caption, color: MB.inkSoft).multilineTextAlignment(.center) }
                Text("You need \(short.whole) more gold").mbText(.bigFigure).multilineTextAlignment(.center).minimumScaleFactor(0.6)
                Text("Your first of each pack is doubled.").mbText(.caption, color: MB.inkSoft)
                MBProgressBar(fraction: needed > 0 ? Double(have) / Double(needed) : 1, tint: MB.brassHi, height: 6)
                Text("You have \(have.whole) of \(needed.whole)").mbText(.micro, color: MB.inkSoft)
            }
            .accessibilityElement(children: .combine)
            VStack(spacing: 0) {
                ForEach(deals(short: short)) { (p: GoldPack) in
                    row(p, short: short, first: session.state.isFirst(p))
                }
            }
            .mbCard(lift: .flat)
            if let onFree {
                Button { MBHaptics.play(.tick); onFree() } label: {
                    MBRow(title: "Get free gold", subtitle: "The Season Pass counts too") {
                        MBIconView(.coin, size: 24, color: MB.brass)
                    } trailing: {
                        MBIconView(.chevron, size: 14, color: MB.inkFaint)
                    }
                }
                .buttonStyle(MBRowButtonStyle())
                .mbCard(lift: .flat)
                .accessibilityIdentifier("short-free-gold")
            } else {
                Text("Gold from the Season Pass counts too.").mbText(.caption, color: MB.inkSoft).multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
        .mbSheetFooter {
            Button("See all packs") { onPacks() }
                .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                .accessibilityIdentifier("short-see-packs")
            Button("Not now") { close() }
                .buttonStyle(MBQuietButtonStyle())
        }
    }

    private func row(_ p: GoldPack, short: Int, first: Bool) -> some View {
        let total: Int = GoldStore.totalGold(p, firstPurchase: first)
        let covers: Bool = short > 0 && total >= short
        let best: Bool = p.id == StorePurchase.bestPack?.id
        return HStack(spacing: MB.Space.m) {
            GoldPackPicture(pack: p, size: 40)
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(p.name).mbText(.name)
                Text("\(total.whole) gold" + (covers ? ", covers it" : "")).mbText(.caption, color: covers ? MB.gain : MB.inkSoft)
                if first { Text("\(p.name), \(p.gold.whole) doubled").mbText(.micro, color: MB.brass) }
                if best { MBStatusPill(text: "Best value", state: .live) }
            }
            Spacer(minLength: MB.Space.s)
            StoreAppStoreButton(item: .goldPack(p.id), identifier: "short-pack-" + p.id, style: .pill)
        }
        .padding(MB.Space.m)
        .accessibilityElement(children: .contain)
    }

    private func deals(short: Int) -> [GoldPack] {
        let state: StoreState = StoreSession.shared.state
        var out: [GoldPack] = Array(GoldStore.packs.filter { GoldStore.totalGold($0, firstPurchase: state.isFirst($0)) >= short }.sorted { $0.priceCents < $1.priceCents }.prefix(2))
        if let best = StorePurchase.bestPack, !out.contains(where: { $0.id == best.id }) { out.append(best) }
        return Array(out.prefix(3))
    }
}
