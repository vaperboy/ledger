import SwiftUI

struct HomeBankCard: View {
    let cardID: String
    let summary: MBGlossCardSummary
    let width: CGFloat
    @Environment(\.dynamicTypeSize) private var type

    static let ratio: CGFloat = 1.66
    static let lowest: CGFloat = 160
    static let highest: CGFloat = 236

    static func height(width: CGFloat) -> CGFloat { min(highest, max(lowest, width / ratio)) }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous) }
    private var digits: String { String(summary.digits.suffix(4)) }

    var body: some View {
        content
            .foregroundStyle(Color.white)
            .mbPictureText()
            .padding(MB.Space.l)
            .frame(width: width, alignment: .topLeading)
            .frame(minHeight: Self.height(width: width), alignment: .topLeading)
            .background {
                ZStack {
                    picture
                    shade
                }
                .clipped()
            }
            .clipShape(shape)
            .mbSheen(cornerRadius: MB.Radius.stage, period: 7)
            .overlay(shape.strokeBorder(Color.white.opacity(0.3), lineWidth: 1).allowsHitTesting(false))
            .background { shape.fill(LookTone.scrimColour.color).shadow(color: .black.opacity(0.35), radius: 10, x: 0, y: 6) }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(MBSkinCatalog.skin(cardID).title + " bank card, " + summary.currency.amount(summary.cash) + " in the bank, ending " + summary.digits)
            .accessibilityIdentifier("home-card")
    }

    private var content: some View {
        let layout: AnyLayout = type.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: MB.Space.xxs))
            : AnyLayout(HStackLayout(alignment: .lastTextBaseline, spacing: MB.Space.s))
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            MBCardChip().frame(width: 42, height: 32).accessibilityHidden(true)
            Spacer(minLength: 0)
            layout {
                VStack(alignment: .leading, spacing: 0) {
                    Text("In the bank").mbText(.body, color: .white)
                    Text(summary.currency.amount(summary.cash))
                        .mbText(.cardFigure, color: .white)
                        .contentTransition(.numericText())
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                }
                if !type.isAccessibilitySize { Spacer(minLength: MB.Space.xs) }
                Text(digits).mbText(.caption, color: .white).mbFixedUnlessLarge()
            }
        }
    }

    @ViewBuilder private var picture: some View {
        if let art = MBSkinCatalog.skin(cardID).art {
            Color.clear
                .overlay { MBArt(art) }
                .clipped()
        } else {
            LinearGradient(colors: [MB.bankGold1, MB.bankGold3], startPoint: .topLeading, endPoint: .bottomTrailing)
        }
    }

    private var shade: some View {
        let ink: Color = LookTone.scrimColour.color
        return LinearGradient(stops: [.init(color: ink.opacity(0.04), location: 0),
                                      .init(color: ink.opacity(0.12), location: 0.5),
                                      .init(color: ink.opacity(0.72), location: 1)],
                              startPoint: .top, endPoint: .bottom)
    }
}
