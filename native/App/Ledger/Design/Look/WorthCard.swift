import SwiftUI

struct WorthCard: View {
    let cardID: String
    let summary: MBGlossCardSummary
    let width: CGFloat
    var ready: Bool = true
    var figureFrame: (CGRect) -> Void = { (_: CGRect) in }
    @Environment(\.dynamicTypeSize) private var type

    static let ratio: CGFloat = 1.66
    static let lowest: CGFloat = 196
    static let highest: CGFloat = 236

    static func height(width: CGFloat) -> CGFloat { min(highest, max(lowest, width / ratio)) }

    static func changeLine(_ summary: MBGlossCardSummary) -> String {
        guard let change = summary.change, summary.changeDays > 0 else { return "" }
        return ChangeWords.worth(summary.currency.amount(abs(change)), amount: change, days: summary.changeDays)
    }

    private var height: CGFloat { Self.height(width: width) }
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous) }
    private var bank: String { "In the bank " + summary.currency.amount(summary.cash) }

    var body: some View {
        content
            .foregroundStyle(Color.white)
            .mbPictureText()
            .padding(MB.Space.l)
            .frame(width: width, alignment: .topLeading)
            .frame(minHeight: height, alignment: .topLeading)
            .fixedSize(horizontal: false, vertical: true)
            .background { backdrop }
            .clipShape(shape)
            .mbSheen(cornerRadius: MB.Radius.stage, period: 7)
            .overlay(shape.strokeBorder(Color.white.opacity(0.3), lineWidth: 1).allowsHitTesting(false))
            .background { shape.fill(LookTone.scrimColour.color).shadow(color: .black.opacity(0.35), radius: 10, x: 0, y: 6) }
            .accessibilityElement(children: .contain)
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 0) {
            MBCardChip().frame(width: 42, height: 32).accessibilityHidden(true)
            Spacer(minLength: MB.Space.s)
            worth
            Text(Self.changeLine(summary))
                .mbText(.caption, color: .white)
                .lineLimit(type.isAccessibilitySize ? 3 : 1)
                .minimumScaleFactor(0.7)
                .opacity(ready ? 1 : 0)
                .accessibilityHidden(true)
            HStack(alignment: .lastTextBaseline, spacing: MB.Space.s) {
                Text(bank)
                    .mbText(.bodyStrong, color: .white)
                    .lineLimit(type.isAccessibilitySize ? 3 : 1)
                    .minimumScaleFactor(0.6)
                Spacer(minLength: MB.Space.xs)
                Text("\u{2022}\u{2022}\u{2022}\u{2022} " + String(summary.digits.suffix(4)))
                    .mbText(.caption, color: .white)
                    .mbFixedUnlessLarge()
            }
            .padding(.top, MB.Space.xs)
            .opacity(ready ? 1 : 0)
            .accessibilityHidden(true)
        }
    }

    private var worth: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(summary.label).mbText(.caption, color: .white)
            Text(summary.currency.amount(summary.amount))
                .font(MBFont.custom(size: 42, weight: 500, figure: true, relativeTo: .largeTitle, type: type))
                .contentTransition(.numericText())
                .lineLimit(1)
                .minimumScaleFactor(0.4)
                .opacity(ready ? 1 : 0)
        }
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { figureFrame($0) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(summary.spoken)
        .accessibilityIdentifier("home-networth")
    }

    private var backdrop: some View {
        ZStack {
            picture
            shade
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(MBSkinCatalog.skin(cardID).title + " bank card, " + summary.currency.amount(summary.cash) + " in the bank, ending " + summary.digits)
        .accessibilityIdentifier("home-card")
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
        return LinearGradient(stops: [.init(color: ink.opacity(0.1), location: 0),
                                      .init(color: ink.opacity(0.45), location: 0.45),
                                      .init(color: ink.opacity(0.8), location: 1)],
                              startPoint: .top, endPoint: .bottom)
    }
}
