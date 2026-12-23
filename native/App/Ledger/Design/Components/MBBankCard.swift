import SwiftUI
import UIKit
import Countries

struct MBBankCardSummary: Equatable {
    var label: String
    var amount: Double
    var currency: Currency
    var changeMonth: Double?
    var changeWeek: Double?
    var numberLine: String
    var holder: String
    var holderCaption: String
    var expCaption: String
    var expText: String
    var spoken: String

    static func == (a: MBBankCardSummary, b: MBBankCardSummary) -> Bool {
        a.label == b.label && a.amount == b.amount
            && a.currency.country.currencyCode == b.currency.country.currencyCode && a.currency.rate == b.currency.rate
            && a.changeMonth == b.changeMonth && a.changeWeek == b.changeWeek
            && a.numberLine == b.numberLine && a.holder == b.holder && a.holderCaption == b.holderCaption
            && a.expCaption == b.expCaption && a.expText == b.expText && a.spoken == b.spoken
    }
}

struct MBCardChip: View {
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 4, style: .continuous)
        ZStack {
            shape.fill(LinearGradient(colors: [MB.brassPale, MB.brass], startPoint: .topLeading, endPoint: .bottomTrailing))
            Canvas { context, size in
                let line = MB.brassInk.opacity(0.55)
                let inner = CGRect(x: size.width * 0.34, y: size.height * 0.3, width: size.width * 0.32, height: size.height * 0.4)
                context.stroke(Path(roundedRect: inner, cornerRadius: 2), with: .color(line), lineWidth: 0.8)
                var lines = Path()
                for x in [size.width * 0.34, size.width * 0.66] {
                    lines.move(to: CGPoint(x: x, y: 0))
                    lines.addLine(to: CGPoint(x: x, y: size.height * 0.3))
                    lines.move(to: CGPoint(x: x, y: size.height * 0.7))
                    lines.addLine(to: CGPoint(x: x, y: size.height))
                }
                for y in [size.height * 0.36, size.height * 0.64] {
                    lines.move(to: CGPoint(x: 0, y: y))
                    lines.addLine(to: CGPoint(x: size.width * 0.34, y: y))
                    lines.move(to: CGPoint(x: size.width * 0.66, y: y))
                    lines.addLine(to: CGPoint(x: size.width, y: y))
                }
                context.stroke(lines, with: .color(line), lineWidth: 0.8)
            }
            .clipShape(shape)
            shape.strokeBorder(MB.brassInk.opacity(0.55), lineWidth: 0.8)
        }
        .accessibilityHidden(true)
    }
}

struct MBCardSheen: View {
    let radius: CGFloat

    var body: some View {
        GeometryReader { geo in
            let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
            ZStack {
                LinearGradient(stops: [
                    .init(color: .clear, location: 0),
                    .init(color: MB.bankSpecular, location: 0.2),
                    .init(color: .clear, location: 0.36)
                ], startPoint: UnitPoint(x: 0.15, y: 0), endPoint: UnitPoint(x: 0.85, y: 1))
                LinearGradient(stops: [
                    .init(color: .clear, location: 0.43),
                    .init(color: MB.bankSpecular.opacity(0.24 / 0.38), location: 0.46),
                    .init(color: .clear, location: 0.49)
                ], startPoint: UnitPoint(x: 0.15, y: 0), endPoint: UnitPoint(x: 0.85, y: 1))
                RadialGradient(colors: [MB.brassSpark.opacity(0.04), .clear], center: .topLeading, startRadius: 0, endRadius: geo.size.width * 0.6)
            }
            .blendMode(.plusLighter)
            .clipShape(shape)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct MBBankCard: View {
    enum Style {
        case net, group, bank, company(accent: MBAccent)
    }

    enum Size {
        case home, group, bank

        var width: CGFloat { self == .bank ? 340 : 300 }
        var height: CGFloat { self == .bank ? 214 : 189 }
    }

    let summary: MBBankCardSummary
    let style: Style
    var skin: MBBankCardSkin = .standard
    var size: Size = .home
    var onTap: (() -> Void)? = nil
    @Environment(\.dynamicTypeSize) private var type
    @State private var pressed = false

    init(summary: MBBankCardSummary, style: Style, skin: MBBankCardSkin = .standard, size: Size = .home, onTap: (() -> Void)? = nil) {
        self.summary = summary
        self.style = style
        self.skin = skin
        self.size = size
        self.onTap = onTap
    }

    var body: some View {
        let card = face
            .frame(width: size.width, height: size.height)
            .scaleEffect(pressed ? 0.98 : 1)
            .animation(pressed ? MBMotion.pressDown : MBMotion.release, value: pressed)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(summary.spoken)
            .accessibilityAddTraits(onTap == nil ? [] : .isButton)
        Group {
            if let onTap {
                card
                    .contentShape(Rectangle())
                    .onTapGesture {
                        MBHaptics.play(.tick)
                        onTap()
                    }
                    .simultaneousGesture(DragGesture(minimumDistance: 0)
                        .onChanged { (drag: DragGesture.Value) in pressed = max(abs(drag.translation.width), abs(drag.translation.height)) < 8 }
                        .onEnded { _ in pressed = false })
            } else {
                card
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var gradient: LinearGradient {
        if let tint = skin.tint {
            return LinearGradient(colors: [shade(tint, 0.15), shade(tint, 0.55)], startPoint: .topLeading, endPoint: .bottomTrailing)
        }
        switch style {
        case .company(let accent) where accent != .brass:
            let stops = [0.62, 0.46, 0.26].map { shade(accent.color, $0) }
            return LinearGradient(colors: stops, startPoint: .topLeading, endPoint: .bottomTrailing)
        default:
            return MB.bankGold
        }
    }

    private func shade(_ color: Color, _ brightness: Double) -> Color {
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(color).getHue(&h, saturation: &s, brightness: &b, alpha: &a)
        return Color(hue: Double(h), saturation: Double(s), brightness: brightness)
    }

    private var scale: CGFloat { size.width / 300 }

    private var face: some View {
        let radius = 14 * scale
        let k = scale
        let hidesDetails = type.isAccessibilitySize
        return ZStack(alignment: .topLeading) {
            Color.clear
            MBCardSheen(radius: radius)
            MBCardChip()
                .frame(width: 30 * k, height: 23 * k)
                .offset(x: 18 * k, y: 14 * k)
            MBIconView(.contactless, size: 18 * k, color: MB.inkBright.opacity(0.7))
                .frame(maxWidth: .infinity, alignment: .topTrailing)
                .padding(.trailing, 18 * k)
                .padding(.top, 16 * k)
            Text(summary.label)
                .mbText(.caption, color: MB.inkBright)
                .offset(x: 18 * k, y: 46 * k)
            MBMoney(amount: summary.amount, currency: summary.currency, role: .heroFigure, symbolColor: MB.inkBright, countsUp: true)
                .minimumScaleFactor(hidesDetails ? 0.6 : 0.8)
                .frame(width: size.width - 36 * k, alignment: .leading)
                .offset(x: 18 * k, y: 58 * k)
            HStack(spacing: 6 * k) {
                if let m = summary.changeMonth { change(m, suffix: "in 30 days") }
                if let w = summary.changeWeek { change(w, suffix: "this week") }
            }
            .offset(x: 18 * k, y: 92 * k)
            if !hidesDetails {
                Text(summary.numberLine)
                    .mbText(.smallFigure, color: MB.inkBright)
                    .tracking(12 * 0.14)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(width: size.width - 36 * k, alignment: .leading)
                    .offset(x: 18 * k, y: 116 * k)
                caption(summary.holderCaption, value: summary.holder.uppercased())
                    .offset(x: 18 * k, y: 142 * k)
                caption(summary.expCaption, value: summary.expText)
                    .offset(x: size.width * 0.58, y: 142 * k)
            }
            MBIconView(.ledgerMark, size: 24 * k, color: MB.inkBright.opacity(0.85))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                .padding(.trailing, 18 * k)
                .padding(.bottom, 17 * k)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .mbBankSurface(radius: radius, gradient: gradient, picture: skin.art)
        .mbOverPicture()
    }

    private func caption(_ title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).mbText(.micro, color: MB.inkBright)
            Text(value).mbText(.name, color: MB.inkBright).lineLimit(1)
        }
    }

    private func change(_ value: Double, suffix: String) -> some View {
        let parts = MBMoneyFormat.parts(value, currency: summary.currency, signed: true, short: true)
        let text = parts.symbolTrails
            ? parts.sign + parts.digits + parts.suffix + " " + parts.symbol
            : parts.sign + parts.symbol + parts.digits + parts.suffix
        let color = MB.change(value)
        return HStack(spacing: 3) {
            MBSymbolView(value < 0 ? "arrowtriangle.down.fill" : "arrowtriangle.up.fill", size: 7)
            Text(text + " " + suffix).mbText(.pill, color: color).fontWeight(.bold).lineLimit(1)
        }
        .foregroundStyle(color)
        .padding(.horizontal, 8)
        .frame(height: 16)
        .background(Capsule().fill(MB.groundDeep))
    }
}
