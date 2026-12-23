import SwiftUI
import UIKit
import Countries

struct MBGlossCardSummary: Equatable, Sendable {
    var label: String
    var amount: Double
    var currency: Currency
    var change: Double?
    var changeShare: Double?
    var changeCaption: String
    var cash: Double
    var digits: String
    var spoken: String

    static func == (a: MBGlossCardSummary, b: MBGlossCardSummary) -> Bool {
        a.label == b.label && a.amount == b.amount && a.cash == b.cash
            && a.currency.country.currencyCode == b.currency.country.currencyCode && a.currency.rate == b.currency.rate
            && a.change == b.change && a.changeShare == b.changeShare && a.changeCaption == b.changeCaption
            && a.digits == b.digits && a.spoken == b.spoken
    }
}

struct MBGlossCard: View {
    let summary: MBGlossCardSummary
    var skin: MBBankCardSkin = .standard
    var onTap: (() -> Void)? = nil

    @Environment(\.dynamicTypeSize) private var type

    private let radius: CGFloat = 22

    var body: some View {
        let card = face
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(summary.spoken)
        if let onTap {
            Button {
                MBHaptics.play(.tick)
                onTap()
            } label: {
                card
            }
            .buttonStyle(MBScalePressStyle(scale: 0.985))
        } else {
            card
        }
    }

    private var face: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center) {
                MBCardChip().frame(width: 36, height: 27)
                Spacer(minLength: 8)
                MBIconView(.contactless, size: 20, color: MB.inkBright)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(summary.label).mbText(.overline, color: MB.inkBright)
                MBMoney(amount: summary.amount, currency: summary.currency, role: .displayFigure, symbolColor: MB.inkBright)
                    .minimumScaleFactor(0.5)
                    .frame(maxWidth: .infinity, alignment: .leading)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("Cash").mbText(.caption, color: MB.inkBright)
                    MBMoney(amount: summary.cash, currency: summary.currency, role: .smallFigure, symbolColor: MB.inkBright)
                        .minimumScaleFactor(0.7)
                }
                .lineLimit(1)
                .accessibilityIdentifier("home-card-cash")
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    changePill
                    Spacer(minLength: 8)
                    digits
                }
                VStack(alignment: .leading, spacing: 8) {
                    changePill
                    digits
                }
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, minHeight: 200, alignment: .topLeading)
        .background { surface(shape) }
        .overlay { sheen(shape) }
        .overlay {
            shape.strokeBorder(MB.metalRim, lineWidth: 1.2).allowsHitTesting(false)
        }
        .overlay {
            shape.inset(by: 2.5).strokeBorder(MB.metalInnerRim, lineWidth: 0.6).allowsHitTesting(false)
        }
        .contentShape(shape)
    }

    @ViewBuilder private var changePill: some View {
        if let change = summary.change {
            let flat: Bool = summary.changeShare.map { (share: Double) -> Bool in abs(share) < 0.0005 } ?? (change == 0)
            let color: Color = flat ? MB.inkBright : MB.change(change)
            HStack(spacing: 5) {
                if !flat {
                    MBSymbolView(change > 0 ? "arrowtriangle.up.fill" : "arrowtriangle.down.fill", size: 9)
                        .foregroundStyle(color)
                }
                Text(changeText(change)).mbText(.pill, color: color).lineLimit(1)
                Text(summary.changeCaption).mbText(.pill, color: MB.inkBright).lineLimit(1)
            }
            .padding(.horizontal, 10)
            .frame(minHeight: 26)
            .background(Capsule().fill(MB.metalPill))
            .overlay(Capsule().strokeBorder(MB.metalInnerRim, lineWidth: 0.6))
        }
    }

    private var digits: some View {
        Text("\u{2022}\u{2022}\u{2022}\u{2022} " + summary.digits)
            .mbText(.smallFigure, color: MB.inkBright)
            .tracking(1.6)
            .lineLimit(1)
    }

    private func changeText(_ change: Double) -> String {
        if let share = summary.changeShare {
            return NumberStyle.home.number(abs(share) * 100, decimals: 1) + "%"
        }
        let parts = MBMoneyFormat.parts(abs(change), currency: summary.currency, signed: false, short: true)
        return parts.symbolTrails ? parts.digits + parts.suffix + " " + parts.symbol : parts.symbol + parts.digits + parts.suffix
    }

    @ViewBuilder private func surface(_ shape: RoundedRectangle) -> some View {
        ZStack {
            if let art = skin.art {
                Color.clear
                    .overlay { MBArt(art) }
                    .clipShape(shape)
                shape.fill(MB.metalShade)
            } else if let tint = skin.tint {
                shape.fill(LinearGradient(colors: [shade(tint, 0.42), shade(tint, 0.24), shade(tint, 0.12)],
                                          startPoint: .topLeading, endPoint: .bottomTrailing))
            } else {
                shape.fill(MB.metalFace)
            }
            shape.fill(LinearGradient(colors: [.clear, MB.metalFoot], startPoint: UnitPoint(x: 0.5, y: 0.45), endPoint: .bottom))
        }
        .mbLift(.stage)
    }

    private func sheen(_ shape: RoundedRectangle) -> some View {
        ZStack {
            LinearGradient(stops: [
                .init(color: .clear, location: 0.08),
                .init(color: MB.metalStreak, location: 0.22),
                .init(color: .clear, location: 0.34),
                .init(color: .clear, location: 0.52),
                .init(color: MB.metalGlint, location: 0.58),
                .init(color: .clear, location: 0.64),
            ], startPoint: .topLeading, endPoint: .bottomTrailing)
            LinearGradient(colors: [MB.metalGlint, .clear], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.18))
        }
        .clipShape(shape)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func shade(_ color: Color, _ brightness: Double) -> Color {
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(color).getHue(&h, saturation: &s, brightness: &b, alpha: &a)
        return Color(hue: Double(h), saturation: Double(s), brightness: brightness)
    }
}
