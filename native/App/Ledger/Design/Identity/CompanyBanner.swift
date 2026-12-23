import SwiftUI
import GameCore
import Simulation

struct CompanyBanner: View, Equatable {
    let identity: CompanyIdentity
    var backdrop: SeasonReward? = nil
    var dimmed = false
    var nameIdentifier: String? = nil
    var standingIdentifier: String? = nil
    var onCustomise: (() -> Void)? = nil
    @Environment(\.dynamicTypeSize) private var type

    static func == (a: CompanyBanner, b: CompanyBanner) -> Bool {
        a.identity == b.identity && a.backdrop?.id == b.backdrop?.id && a.dimmed == b.dimmed
    }

    private let crestSize: CompanyCrest.Size = .s78
    private var bandHeight: CGFloat { MB.Space.xxl + MB.Space.l }
    private var crestFootprint: CGFloat { crestSize.rawValue + 4 }
    private var crestDrop: CGFloat { crestFootprint / 2 }

    @Environment(\.mbPalette) private var palette

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous)
        VStack(alignment: .leading, spacing: 0) {
            band
                .frame(height: bandHeight)
                .overlay(alignment: .trailing) {
                    if let onCustomise {
                        Button("Customise") { MBHaptics.play(.tick); onCustomise() }
                            .buttonStyle(MBSecondaryButtonStyle(size: .small))
                            .fixedSize()
                            .padding(.trailing, MB.Space.m)
                            .accessibilityHint("Name, colour, icon and banner of this business")
                            .accessibilityIdentifier("company-customise")
                    }
                }
                .overlay(alignment: .bottomLeading) {
                    CompanyCrest(art: identity.crest, mark: identity.mark, size: crestSize, label: identity.name)
                        .opacity(dimmed ? 0.7 : 1)
                        .padding(.leading, MB.Space.l)
                        .offset(y: crestDrop)
                }
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                if type.isAccessibilitySize {
                    name
                    if identity.standing.isKnown { standing }
                } else {
                    HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                        name
                        Spacer(minLength: MB.Space.xs)
                        if identity.standing.isKnown { standing }
                    }
                }
                Text(identity.bannerLine).mbText(.caption, color: MB.inkSoft).lineLimit(2)
                thisWeek
            }
            .padding(.leading, type.isAccessibilitySize ? MB.Space.l : MB.Space.l + crestFootprint + MB.Space.m)
            .padding(.trailing, MB.Space.l)
            .padding(.top, type.isAccessibilitySize ? crestDrop + MB.Space.s : MB.Space.s)
            .padding(.bottom, MB.Space.m)
            .frame(minHeight: crestDrop + MB.Space.xxl, alignment: .top)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.isPhone ? palette.surface : MB.cardFill)
        .clipShape(shape)
        .overlay(shape.strokeBorder(palette.isPhone ? palette.edge : MB.cardHair, lineWidth: MB.Stroke.hair))
        .animation(MBMotion.fade, value: identity.standing)
        .accessibilityElement(children: .contain)
    }

    private var band: some View {
        let colours: (top: UInt32, bottom: UInt32) = identity.bandColours
        return LinearGradient(colors: [Color(hex: colours.top), Color(hex: colours.bottom)], startPoint: .topLeading, endPoint: .bottomTrailing)
            .overlay {
                if let backdrop { BackdropStill(reward: backdrop, scrim: 0) }
            }
            .clipped()
            .saturation(dimmed ? 0 : 1)
            .accessibilityHidden(true)
    }

    @ViewBuilder private var name: some View {
        let text = Text(identity.name)
            .mbText(.screenTitle, color: MB.inkBright)
            .lineLimit(2)
            .minimumScaleFactor(0.8)
            .accessibilityAddTraits(.isHeader)
        if let nameIdentifier {
            text.accessibilityIdentifier(nameIdentifier)
        } else {
            text
        }
    }

    @ViewBuilder private var standing: some View {
        let pill = MBStatusPill(text: identity.standing.word, state: identity.standing.pillState).fixedSize()
        if let standingIdentifier {
            pill.accessibilityIdentifier(standingIdentifier)
        } else {
            pill
        }
    }

    @ViewBuilder private var thisWeek: some View {
        if let text = identity.weekProfitText, let profit = identity.weekProfit {
            HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                Text("This week").mbText(.caption, color: MB.inkSoft)
                Spacer(minLength: MB.Space.xs)
                Text(text).mbText(.rowFigure, color: profit < 0 ? MB.loss : MB.gain).lineLimit(1).minimumScaleFactor(0.6)
            }
        }
    }
}

struct CompanyRow<Figure: View>: View {
    let identity: CompanyIdentity
    var detail: String? = nil
    var breathes = false
    @ViewBuilder var figure: () -> Figure
    @Environment(\.dynamicTypeSize) private var type

    private var crest: some View {
        CompanyCrest(art: identity.crest, mark: identity.mark, size: .s44, label: identity.name)
            .mbBreathe(enabled: breathes)
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            HStack(spacing: MB.Space.xs) {
                Text(identity.name).mbText(.name, color: MB.ink).lineLimit(2)
                if identity.standing.isKnown {
                    Circle().fill(identity.standing.color).frame(width: 8, height: 8).accessibilityLabel(identity.standing.word)
                }
            }
            if let detail {
                Text(detail).mbText(.caption, color: MB.inkSoft).lineLimit(2)
            }
        }
    }

    @ViewBuilder private var arranged: some View {
        if type.isAccessibilitySize {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                crest
                words
                figure()
            }
        } else {
            HStack(spacing: MB.Space.m) {
                crest
                words
                Spacer(minLength: MB.Space.xs)
                figure()
            }
        }
    }

    var body: some View {
        arranged
        .padding(.vertical, MB.Space.s)
        .frame(maxWidth: .infinity, minHeight: MB.Space.row, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

struct CompanyFigure: View {
    let text: String
    var value: Double? = nil

    var body: some View {
        Text(text)
            .mbText(.rowFigure, color: color)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
    }

    private var color: Color {
        guard let value else { return MB.ink }
        if value < -0.5 { return MB.loss }
        if value > 0.5 { return MB.gain }
        return MB.ink
    }
}

extension CompanyRow where Figure == CompanyFigure {
    init(identity: CompanyIdentity, detail: String? = nil, breathes: Bool = false, figureText: String, figureValue: Double? = nil) {
        self.init(identity: identity, detail: detail, breathes: breathes) { CompanyFigure(text: figureText, value: figureValue) }
    }
}
