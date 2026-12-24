import SwiftUI
import Countries
import Simulation

enum StoreOdds {
    static func shares(_ kind: BoxKind) -> [(rarity: BoxRarity, percent: Double)] {
        BoxOdds.rarityPercent(kind).filter { (share: (rarity: BoxRarity, percent: Double)) -> Bool in share.percent > 0 }
    }

    static func prizes(_ kind: BoxKind, cash: ((Int) -> String)? = nil) -> [(title: String, percent: Double)] {
        BoxOdds.disclosure(kind, cash: cash).filter { (line: (title: String, percent: Double)) -> Bool in line.percent > 0 }
    }

    static func percentText(_ percent: Double) -> String {
        let whole: Bool = abs(percent - percent.rounded()) < 0.001
        return Figures.percentPoints(percent, decimals: whole ? 0 : 2)
    }

    static func line(_ kind: BoxKind) -> String {
        shares(kind).map { (share: (rarity: BoxRarity, percent: Double)) -> String in share.rarity.title + " " + percentText(share.percent) }
            .joined(separator: ", ")
    }

    static func family(_ kind: BoxKind) -> [BoxKind] {
        let families: [[BoxKind]] = [[.eventBasic, .eventPremium, .eventElite], [.cabinet, .grand, .elite], [.cardBasic, .cardPremium, .cardElite]]
        return families.first { $0.contains(kind) } ?? [kind]
    }

    static func tierTitle(_ kind: BoxKind) -> String {
        switch kind {
        case .eventBasic, .cabinet, .cardBasic: return "Basic"
        case .eventPremium, .grand, .cardPremium: return "Premium"
        case .eventElite, .elite, .cardElite: return "Elite"
        case .free: return "Season"
        }
    }
}

enum GoldCompare {
    static func extraPercent(gold: Int, price: Decimal, baseGold: Int, basePrice: Decimal) -> Int? {
        guard gold > 0, baseGold > 0, price > 0, basePrice > 0 else { return nil }
        let mine: Decimal = Decimal(gold) * basePrice
        let base: Decimal = Decimal(baseGold) * price
        let extra: Double = NSDecimalNumber(decimal: (mine - base) * 100 / base).doubleValue
        let percent: Int = Int((extra + 0.000001).rounded(.down))
        return percent > 0 ? percent : nil
    }

    static func line(_ percent: Int) -> String {
        Figures.percentPoints(Double(percent), decimals: 0) + " more gold for your money than the smallest pack"
    }
}

@MainActor
enum BoxTap {
    static func run(_ plan: BoxPlan, pending: Binding<PendingAction?>, short: @escaping (Int) -> Void, present: @escaping (BoxStageRequest) -> Void) {
        if plan.needsGold { short(plan.cost); return }
        guard plan.possible else { return }
        let request: BoxStageRequest = .open(plan.kind, count: plan.count)
        guard plan.asksFirst else { present(request); return }
        let what: String = plan.count == 1 ? "1 " + plan.kind.title : "\(plan.count) " + plan.kind.title + "es"
        let offer: GoldOffer = GoldOffer(title: "Open \(what)?",
                                         effect: plan.stock > 0 ? "Uses your \(plan.stock) in stock and buys \(plan.toPay) more." : "Buys and opens now.",
                                         price: plan.cost, icon: "art:" + BoxPicture.name(plan.kind))
        StorePurchase.ask(offer: offer, pending: pending, priceShown: true, onShort: short) {
            StorePurchase.afterPopup { present(request) }
        }
    }

    static func present(_ request: BoxStageRequest, into stage: Binding<BoxStageRequest?>) {
        var still = Transaction()
        still.disablesAnimations = true
        withTransaction(still) { stage.wrappedValue = request }
    }
}

struct StoreCoinLabel: View {
    var lead: String = ""
    var amount: Int

    var body: some View {
        HStack(spacing: MB.Space.snug) {
            if !lead.isEmpty { Text(lead) }
            MBCoin(size: 18)
            Text(amount.formatted()).monospacedDigit()
        }
    }
}

struct StoreTierPicker: View {
    var kinds: [BoxKind]
    var selected: BoxKind
    var pick: (BoxKind) -> Void
    var identifier: String
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let layout: AnyLayout = type.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: MB.Space.s)) : AnyLayout(HStackLayout(spacing: MB.Space.s))
        layout {
            ForEach(kinds, id: \.self) { (kind: BoxKind) in tier(kind) }
        }
    }

    private func tier(_ kind: BoxKind) -> some View {
        let on: Bool = kind == selected
        return Button { MBHaptics.play(.select); pick(kind) } label: {
            VStack(spacing: MB.Space.xxs) {
                Text(StoreOdds.tierTitle(kind)).storeText(.name)
                if kind.isPaid { Text(kind.price.formatted()).storeText(.name, MBStoreTone.gold).monospacedDigit() }
            }
            .frame(maxWidth: .infinity, minHeight: 54)
            .storeTile(fill: on ? MBStoreTone.gold.opacity(0.16) : MBStoreTone.ink.opacity(0.07),
                       edge: on ? MBStoreTone.gold : MBStoreTone.ink.opacity(0.22), glow: on, radius: MBStoreTone.tileRadius)
            .background(MBStoreTone.navy, in: RoundedRectangle(cornerRadius: MBStoreTone.tileRadius, style: .continuous))
        }
        .buttonStyle(MBPressStyle())
        .accessibilityLabel(StoreOdds.tierTitle(kind) + " box, " + StoreText.gold(kind.price))
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier(identifier + kind.rawValue)
    }
}
