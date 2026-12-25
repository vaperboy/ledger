import SwiftUI
import Countries

enum MBMoneyKind { case amount, change, cost }

struct MBMoney: View {
    typealias Kind = MBMoneyKind

    static let trailingGap: CGFloat = 0.2

    let amount: Double
    let currency: Currency
    var role: MBTextRole = .rowFigure
    var kind: Kind = .amount
    var symbolColor: Color? = nil
    var countsUp = false
    var tint: Color? = nil
    var priced = false
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.mbPalette) private var palette
    @Environment(\.mbAccent) private var accent

    private func parts(_ value: Double) -> MBMoneyParts {
        priced ? MBMoneyFormat.price(value, currency) : MBMoneyFormat.parts(value, currency: currency, signed: kind == .change, short: false)
    }

    private var figureColor: Color {
        if let tint { return tint }
        switch kind {
        case .amount: return MB.inkBright
        case .change: return MB.change(parts(amount).sign.isEmpty ? 0 : amount)
        case .cost: return MB.ink
        }
    }

    private var splitsRuns: Bool {
        switch role {
        case .displayFigure, .heroFigure, .bigFigure, .cardFigure: return true
        default: return false
        }
    }

    private var onBigRole: Bool { role == .displayFigure || role == .heroFigure }

    var body: some View {
        Group {
            if countsUp {
                MBCountUp(value: amount) { (v: Double) in face(parts(v)) }
            } else {
                face(parts(amount))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(parts(amount).spoken)
    }

    @ViewBuilder private func face(_ p: MBMoneyParts) -> some View {
        if splitsRuns { runs(p) } else { single(p) }
    }

    private func single(_ p: MBMoneyParts) -> some View {
        let text = p.symbolTrails
            ? p.sign + p.digits + p.suffix + " " + p.symbol
            : p.sign + p.symbol + p.digits + p.suffix
        return Text(text).mbText(role, color: figureColor).lineLimit(1)
    }

    private func runs(_ p: MBMoneyParts) -> some View {
        let size = MBFont.scaledSize(role, type)
        let small = MBFont.custom(size: role.size * (onBigRole ? 0.54 : 0.75), weight: 700, figure: true,
                                  relativeTo: role.uiTextStyle, type: type, family: palette.fonts.figure)
        let unitFont = MBFont.custom(size: role.size * 0.6, weight: 600, figure: true,
                                     relativeTo: role.uiTextStyle, type: type, family: palette.fonts.figure)
        let signColor = palette.ink(symbolColor ?? (onBigRole && !palette.isPhone ? MB.brassHi : figureColor), accent)
        return HStack(alignment: .firstTextBaseline, spacing: 0) {
            if p.symbolTrails {
                if !p.sign.isEmpty {
                    Text(p.sign).mbText(role, color: figureColor)
                }
                digitsText(p.digits)
                if !p.suffix.isEmpty {
                    Text(p.suffix).font(unitFont).foregroundStyle(palette.ink(MB.inkFaint, accent)).padding(.leading, 2)
                }
                Text(p.symbol).mbText(role, color: figureColor).padding(.leading, size * Self.trailingGap)
            } else {
                signText(p.sign + p.symbol, small: small, color: signColor)
                    .alignmentGuide(.firstTextBaseline) { (d: ViewDimensions) -> CGFloat in
                        d[.firstTextBaseline] + (type.isAccessibilitySize ? 0 : size * (onBigRole ? 0.33 : 0.12))
                    }
                    .padding(.trailing, size * 0.06)
                digitsText(p.digits)
                if !p.suffix.isEmpty {
                    Text(p.suffix).font(unitFont).foregroundStyle(palette.ink(MB.inkFaint, accent)).padding(.leading, 2)
                }
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(type.isAccessibilitySize ? 1 : 0.6)
    }

    @ViewBuilder
    private func signText(_ text: String, small: Font, color: Color) -> some View {
        if type.isAccessibilitySize {
            Text(text).mbText(role, color: color)
        } else {
            Text(text).font(small).foregroundStyle(color)
        }
    }

    @ViewBuilder
    private func digitsText(_ digits: String) -> some View {
        if onBigRole && digits.contains("1") {
            Text(Self.tightened(digits, em: 0.055 * role.size))
                .mbText(role, color: figureColor)
        } else {
            Text(digits).mbText(role, color: figureColor)
        }
    }

    private static func tightened(_ digits: String, em: CGFloat) -> AttributedString {
        var out = AttributedString(digits)
        var previous: AttributedString.Index?
        for index in out.characters.indices {
            let next = out.characters.index(after: index)
            if out.characters[index] == "1" {
                out[index..<next].kern = -em
                if let previous { out[previous..<index].kern = -em }
            }
            previous = index
        }
        return out
    }
}

struct MBHeroFigure: View {
    let label: String
    let amount: Double
    let currency: Currency
    var unit: String = ""
    var delta: Double? = nil
    var deltaCaption: String = ""
    @Environment(\.dynamicTypeSize) private var type

    private var stacksUnit: Bool { type >= .accessibility1 }

    private func deltaText(_ d: Double) -> String {
        let p = MBMoneyFormat.parts(d, currency: currency, signed: true, short: true)
        return p.symbolTrails ? p.sign + p.digits + p.suffix + " " + p.symbol : p.sign + p.symbol + p.digits + p.suffix
    }

    private var spokenLabel: String {
        var s = label + ", " + MBMoneyFormat.parts(amount, currency: currency, signed: false, short: false).spoken
        if let delta {
            s += ", " + MBMoneyFormat.parts(delta, currency: currency, signed: true, short: false).spoken
            if !deltaCaption.isEmpty { s += " " + deltaCaption }
        }
        return s
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).mbText(.cardTitle, color: MB.ink)
            figureRow
            if let delta {
                HStack(spacing: 8) {
                    MBPill(text: deltaText(delta), direction: delta > 0 ? .up : delta < 0 ? .down : .flat)
                    if !deltaCaption.isEmpty { Text(deltaCaption).mbText(.caption) }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenLabel)
    }

    @ViewBuilder
    private var figureRow: some View {
        if stacksUnit {
            VStack(alignment: .leading, spacing: 2) {
                MBMoney(amount: amount, currency: currency, role: .heroFigure)
                if !unit.isEmpty { unitText }
            }
        } else {
            HStack(alignment: .firstTextBaseline, spacing: 9) {
                MBMoney(amount: amount, currency: currency, role: .heroFigure)
                if !unit.isEmpty { unitText }
            }
        }
    }

    private var unitText: some View {
        Text(unit).mbText(.caption, color: MB.inkFaint).tracking(0.08 * 12)
    }
}

struct MBCoin: View {
    let size: CGFloat

    var body: some View {
        ZStack {
            Circle().fill(MB.litBrass)
            Circle().strokeBorder(MB.brassLo, lineWidth: MB.Stroke.rim)
            Circle()
                .strokeBorder(MB.brassLo.opacity(0.6), lineWidth: 1)
                .frame(width: size * 0.78, height: size * 0.78)
            MBIconView(.ledgerMark, size: size * 0.5, color: MB.brassInk.opacity(0.55))
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

struct MBDeltaLabel: View {
    var amount: Double
    var text: String
    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @State private var progress: Double = 0
    @State private var reducedShown: Bool = false

    var body: some View {
        Text(text)
            .mbText(.smallFigure, color: amount >= 0 ? MB.gain : MB.loss)
            .offset(y: reduceMotion ? 0 : -12 * progress)
            .opacity(reduceMotion ? (reducedShown ? 1 : 0) : 1 - progress)
            .onAppear {
                if reduceMotion {
                    withAnimation(MBMotion.fade) { reducedShown = true }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                        withAnimation(MBMotion.fade) { reducedShown = false }
                    }
                } else {
                    withAnimation(MBMotion.delta) { progress = 1 }
                }
            }
            .accessibilityHidden(true)
    }
}
