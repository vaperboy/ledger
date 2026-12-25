import SwiftUI
import Simulation

struct MarketMarkButton: View {
    var atMarket: Bool
    var share: CGFloat
    var identifier: String
    var pick: () -> Void

    var body: some View {
        let chip: CGFloat = 170
        return GeometryReader { (geo: GeometryProxy) in
            let x: CGFloat = 14 + max(geo.size.width - 28, 1) * share
            ZStack(alignment: .topLeading) {
                Rectangle().fill(MB.gain).frame(width: 2, height: MB.Space.m)
                    .offset(x: x - 1, y: MB.Space.touch)
                MBChip(title: atMarket ? "At market price" : "Use market price", isSelected: atMarket) { pick() }
                    .accessibilityIdentifier(identifier)
                    .frame(width: chip, height: MB.Space.touch)
                    .offset(x: min(max(x - chip / 2, 0), max(geo.size.width - chip, 0)))
            }
        }
        .frame(height: MB.Space.touch + MB.Space.m)
    }
}

struct PriceRangeEnds: View {
    var low: String
    var high: String

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(low).mbText(.micro, color: MB.inkSoft)
            Spacer(minLength: MB.Space.s)
            Text(high).mbText(.micro, color: MB.inkSoft)
                .multilineTextAlignment(.trailing)
        }
    }
}

struct GuestOutlookLine: View {
    var outlook: GuestOutlook
    var chance: Int? = nil

    private var tint: Color {
        switch outlook {
        case .soon: return MB.gain
        case .fewWeeks: return MB.inkSoft
        case .slow: return MB.caution
        case .never: return MB.loss
        }
    }

    private var chanceWord: String {
        let found: Int = chance ?? 0
        return found >= 7 ? "Good chance" : found >= 4 ? "Fair chance" : "Small chance"
    }

    @ViewBuilder var body: some View {
        if let chance, outlook != .never {
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text("\(chanceWord): \(chance) of 10").mbText(.name, color: tint)
                Text("that someone rents it within 2 weeks").mbText(.caption, color: tint)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbWell()
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("rent-outlook")
        } else {
            Text(outlook.words)
                .mbFace(13, 700, tint)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier("rent-outlook")
        }
    }
}

struct RentOfferControls: View {
    var current: Double
    var lowest: Double
    var rule: GuestRentRule
    var change: (Double) -> Void
    @Environment(GameStore.self) private var store
    @State private var draft: Double?

    private var top: Double { rule.highestRent.rounded(.down) }
    private var bottom: Double { lowest.rounded(.up) }
    private var step: Double { max(1, (rule.fairRent / 20).rounded()) }

    var body: some View {
        let shown: Double = draft ?? current
        let target: Double = min(shown, top)
        VStack(spacing: MB.Space.m) {
            HStack(spacing: MB.Space.m) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Rent you ask a month").mbFace(12, 500, MB.inkSoft)
                    Text(store.buildMoney(shown)).mbFace(24, 800, MB.ink, .figure).lineLimit(1).minimumScaleFactor(0.5)
                }
                .accessibilityElement(children: .combine)
                Spacer(minLength: MB.Space.s)
                if bottom <= top {
                    BuildSquareButton(icon: .minus, label: "Lower rent", identifier: "offer-less") { draft = max(bottom, target - step) }
                    BuildSquareButton(icon: .plus, label: "Higher rent", identifier: "offer-more") { draft = min(top, shown + step) }
                }
            }
            GuestOutlookLine(outlook: rule.outlook(shown))
            if bottom <= top, target != current {
                Button("Change the rent to \(store.buildMoney(target))") {
                    change(target)
                    draft = nil
                }
                .buttonStyle(BuildButtonStyle())
                .accessibilityIdentifier("offer-change")
            }
        }
    }
}
