import SwiftUI
import GameCore
import Simulation

struct PassBuyPage: View {
    @Environment(PurchaseManager.self) private var purchases
    @ObservedObject private var season = SeasonModel.shared

    var body: some View {
        ScrollView {
            PassBuyContent()
                .padding(.horizontal, MB.Space.page)
                .padding(.vertical, MB.Space.m)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .mbScreen(title: "Get the pass",
                  subtitle: "Season \(season.pass.seasonNumber) \u{00B7} \(RealTimeWords.daysLeft(season.pass.daysLeft(today: season.today)))") { MBGoldPill(id: "passBuy") }
        .task {
            await StoreSession.shared.load()
            if !purchases.catalogLoaded { await purchases.loadProducts() }
        }
    }
}

struct PassBuyContent: View {
    @Environment(GameStore.self) private var store
    @Environment(Entitlements.self) private var ent
    @Environment(PurchaseManager.self) private var purchases
    @Environment(\.openURL) private var openURL
    @Environment(\.mbPalette) private var palette
    @Environment(\.mbAccent) private var accent
    @ObservedObject private var season = SeasonModel.shared
    @State private var withTiers = false

    private var open: Bool { season.premiumOpen(plus: ent.hasPlusPerks, founder: ent.isFounder) }
    private var claimable: Bool { season.premiumClaimable(plus: ent.hasPlusPerks, founder: ent.isFounder) }
    private var item: PurchaseItem { withTiers ? .seasonLevels : .seasonBundle }
    private var bundle: SeasonBundle { withTiers ? GoldStore.seasonLevels : GoldStore.seasonBundle }
    private var tint: Color { palette.ink(MB.brass, accent) }

    var body: some View {
        let offer: PassOffer = PassOffer.make(pass: season.pass, extraTiers: GoldStore.seasonLevels.tiers)
        VStack(spacing: MB.Space.m) {
            figures
            VStack(spacing: MB.Space.xxs) {
                Text("\(offer.rewards) extra rewards").mbText(.cardTitle).accessibilityAddTraits(.isHeader)
                Text(offer.contents).mbText(.caption, color: MB.inkSoft)
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            if open { owned(offer) } else { buying(offer) }
            footer
        }
    }

    private var figures: some View {
        let s: SeasonSummary = SeasonSummary.make(pass: season.pass, premium: claimable, today: season.today, settled: nil)
        let drawn: [PassSlot] = s.outfits(.premium)
        let top: PassSlot? = drawn.last
        let sides: [PassSlot] = Array(drawn.dropLast().suffix(2))
        let shown: [PassSlot] = [sides.last, top, sides.count > 1 ? sides.first : nil].compactMap { $0 }
        let shape = RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous)
        return HStack(alignment: .bottom, spacing: 0) {
            ForEach(shown) { (slot: PassSlot) in
                PassFigure(reward: slot.node.reward, width: slot.id == top?.id ? 120 : 84, height: slot.id == top?.id ? 166 : 118)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, MB.Space.m)
        .background(shape.fill(RadialGradient(colors: [tint.opacity(0.55), tint.opacity(0.12)], center: .center, startRadius: 10, endRadius: 220)))
        .clipShape(shape)
        .overlay(shape.strokeBorder(tint.opacity(0.6), lineWidth: MB.Stroke.rim))
    }

    @ViewBuilder private func buying(_ offer: PassOffer) -> some View {
        atOnce
        option(GoldStore.seasonBundle, .seasonBundle, chosen: !withTiers,
               line: offer.now == 1 ? "1 pass reward now" : "\(offer.now) pass rewards now") { withTiers = false }
        option(GoldStore.seasonLevels, .seasonLevels, chosen: withTiers,
               line: "Tier \(offer.tierWithTiers) at once: \(offer.nowWithTiers) rewards") { withTiers = true }
        Button("Box chances and rules") { MBHaptics.play(.tick); store.push(.boxChances(bundle.boxes.first?.kind ?? .free), hereWhenLocked: true) }
            .buttonStyle(MBQuietButtonStyle(textOnly: true))
        Text("Included in Magnate Plus. One payment, this season only.")
            .mbText(.caption, color: MB.inkSoft)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("season-premium-how")
        StoreAppStoreButton(item: item, title: purchases.price(item).map { "Buy for " + $0 } ?? "Buy",
                            identifier: "purchase-pass-buy", style: .regular, buysNow: true)
        Text(Self.termsLine(bundle))
            .mbText(.micro, color: MB.inkSoft)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private var atOnce: some View {
        let boxes: [(kind: BoxKind, count: Int)] = StoreGate.paidBoxesAllowed ? GoldStore.seasonBundle.boxes : []
        VStack(spacing: MB.Space.xs) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: MB.Space.l) { gifts(boxes) }
                VStack(spacing: MB.Space.xs) { gifts(boxes) }
            }
            Text("Both offers give these at once").mbText(.caption, color: MB.inkSoft)
        }
        .frame(maxWidth: .infinity)
        .mbCard()
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func gifts(_ boxes: [(kind: BoxKind, count: Int)]) -> some View {
        if GoldStore.seasonBundle.gold > 0 {
            HStack(spacing: MB.Space.xs) {
                RewardPicture(item: .gold(GoldStore.seasonBundle.gold), size: 36)
                Text("\(GoldStore.seasonBundle.gold) gold").mbText(.name)
            }
        }
        ForEach(Array(boxes.indices), id: \.self) { (i: Int) in
            let box: (kind: BoxKind, count: Int) = boxes[i]
            HStack(spacing: MB.Space.xs) {
                RewardPicture(item: .box(box.kind), size: 40)
                Text("\(box.count) \(box.kind.title)").mbText(.name)
            }
        }
    }

    private func option(_ bundle: SeasonBundle, _ item: PurchaseItem, chosen: Bool, line: String, pick: @escaping () -> Void) -> some View {
        let shape = RoundedRectangle(cornerRadius: MB.Radius.card * 0.7, style: .continuous)
        return Button { MBHaptics.play(.select); pick() } label: {
            HStack(spacing: MB.Space.m) {
                ZStack {
                    Circle().strokeBorder(chosen ? tint : palette.hair, lineWidth: 2)
                    if chosen { Circle().fill(tint).padding(MB.Space.xs) }
                }
                .frame(width: 22, height: 22)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(bundle.name).mbText(.name)
                    Text(line).mbText(.caption, color: MB.inkSoft)
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: MB.Space.s)
                Text(purchases.priceText(item)).mbText(.name).monospacedDigit()
            }
            .padding(MB.Space.m)
            .background(shape.fill(chosen ? tint.opacity(0.18) : palette.surface))
            .overlay(shape.strokeBorder(chosen ? tint : palette.hair, lineWidth: chosen ? MB.Stroke.rim : MB.Stroke.hair))
            .contentShape(shape)
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(chosen ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier(item == .seasonLevels ? "plan-season-levels" : "plan-season-bundle")
    }

    @ViewBuilder private func owned(_ offer: PassOffer) -> some View {
        if claimable {
            MBStatusPill(text: "The pass is yours", state: .ok)
                .accessibilityIdentifier("store-pass-owned")
            Text(PlanPerks.premiumUnlockLine(season: season.pass.seasonNumber, ownsPro: ent.ownsPro))
                .mbText(.caption, color: MB.inkSoft)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            if offer.now > 0 {
                Text(offer.now == 1 ? "1 pass reward waits for you in the Battle Pass." : "\(offer.now) pass rewards wait for you in the Battle Pass.")
                    .mbText(.body)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } else {
            Text("Your Plus is still being added to your account. Pass rewards open as soon as it is.")
                .mbText(.caption, color: MB.inkSoft)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("store-pass-waiting")
        }
    }

    private var footer: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: MB.Space.l) { links }
            VStack(spacing: MB.Space.xs) { links }
        }
    }

    @ViewBuilder private var links: some View {
        Button("Restore purchases") { Task { await purchases.restore() } }
            .buttonStyle(MBQuietButtonStyle(textOnly: true))
            .disabled(purchases.isBusy)
            .accessibilityIdentifier("plans-restore")
        Button("Terms") { openURL(LedgerLinks.terms) }.buttonStyle(MBQuietButtonStyle(textOnly: true))
        Button("Privacy") { openURL(LedgerLinks.privacy) }.buttonStyle(MBQuietButtonStyle(textOnly: true))
    }

    static func termsLine(_ bundle: SeasonBundle) -> String {
        let gold: String = bundle.gold > 0 ? " and " + StoreText.gold(bundle.gold) : ""
        let shown: [(kind: BoxKind, count: Int)] = StoreGate.paidBoxesAllowed ? bundle.boxes : []
        let odds: String = shown.map { " " + $0.kind.title + " odds: " + StoreOdds.line($0.kind) + "." }.joined()
        return "Pass rewards, " + StorePurchase.boxText(bundle) + gold + ". One season, nothing renews." + odds
    }
}
