import SwiftUI
import Businesses
import Simulation

struct ShortOfGoldCard: View {
    var needed: Int = 0
    var onPacks: () -> Void
    @Environment(\.dismiss) private var systemDismiss
    @Environment(\.popupClose) private var popupClose
    private func close() { if let c = popupClose { c() } else { systemDismiss() } }

    var body: some View {
        let session: StoreSession = StoreSession.shared
        let have: Int = session.available
        let short: Int = max(0, needed - have)
        let first: Bool = !session.state.firstPurchaseDone
        VStack(spacing: MB.Space.m) {
            HStack(spacing: MB.Space.l) {
                VStack(alignment: .leading, spacing: MB.Space.xs) {
                    Text("You need").mbText(.caption, color: MB.inkSoft)
                    HStack(spacing: MB.Space.s) {
                        MBIconView(.coin, size: 22, color: MB.brassHi)
                        Text(short.formatted()).mbText(.bigFigure)
                    }
                    Text("more gold").mbText(.caption, color: MB.inkSoft)
                }
                Spacer(minLength: 0)
                VStack(spacing: MB.Space.xs) {
                    MBRingGauge(value: needed > 0 ? Double(have) / Double(needed) : 1, label: "Gold you have", tone: .caution, size: .s64)
                    Text("\(have.formatted()) of \(needed.formatted())").mbText(.micro, color: MB.inkSoft)
                }
            }
            .accessibilityElement(children: .combine)
            VStack(spacing: 0) {
                ForEach(deals(short: short, first: first)) { (p: GoldPack) in
                    row(p, short: short, first: first)
                }
            }
            .mbCard(lift: .flat)
            Text("Gold from the Season Pass counts too.").mbText(.caption, color: MB.inkSoft).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .mbSheetFooter {
            Button("See all packs") { onPacks() }
                .buttonStyle(MBSecondaryButtonStyle(size: .regular))
            Button("Not now") { close() }
                .buttonStyle(MBQuietButtonStyle())
        }
    }

    private func row(_ p: GoldPack, short: Int, first: Bool) -> some View {
        let total: Int = GoldStore.totalGold(p, firstPurchase: first)
        let covers: Bool = short > 0 && total >= short
        let best: Bool = p.id == StorePurchase.bestPack?.id
        return HStack(spacing: MB.Space.m) {
            MBArt(.file("goldpack." + p.id)).frame(width: 36, height: 36)
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(p.name).mbText(.name)
                if best {
                    MBStatusPill(text: "Best value", state: .live)
                } else {
                    Text("+\(total.formatted()) gold" + (covers ? ", covers it" : "")).mbText(.caption, color: covers ? MB.gain : MB.inkSoft)
                }
            }
            Spacer(minLength: MB.Space.s)
            StoreAppStoreButton(item: .goldPack(p.id), identifier: "short-pack-" + p.id, style: .pill)
        }
        .padding(MB.Space.m)
        .accessibilityElement(children: .contain)
    }

    private func deals(short: Int, first: Bool) -> [GoldPack] {
        var out: [GoldPack] = Array(GoldStore.packs.filter { GoldStore.totalGold($0, firstPurchase: first) >= short }.sorted { $0.priceCents < $1.priceCents }.prefix(2))
        if let best = StorePurchase.bestPack, !out.contains(where: { $0.id == best.id }) { out.append(best) }
        return Array(out.prefix(3))
    }
}
