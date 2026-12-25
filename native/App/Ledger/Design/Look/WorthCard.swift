import SwiftUI

struct WorthCard: View {
    let cardID: String
    let summary: MBGlossCardSummary
    let width: CGFloat
    let openRecords: () -> Void
    let openBank: () -> Void
    var recordsFrame: (CGRect) -> Void = { (_: CGRect) in }
    @Environment(\.dynamicTypeSize) private var type

    static let ratio: CGFloat = 2.75
    static let lowest: CGFloat = 124
    static let highest: CGFloat = 138

    static func height(width: CGFloat) -> CGFloat { min(highest, max(lowest, width / ratio)) }

    static func changeLine(_ summary: MBGlossCardSummary) -> String {
        guard let change = summary.change, summary.changeDays > 0 else { return "" }
        return ChangeWords.line(summary.currency.amount(abs(change)), amount: change, days: summary.changeDays)
    }

    private var height: CGFloat { Self.height(width: width) }
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous) }
    private var bank: String { "In the bank " + summary.currency.amount(summary.cash) }

    var body: some View {
        content
            .foregroundStyle(Color.white)
            .mbPictureText()
            .padding(.horizontal, MB.Space.page)
            .padding(.vertical, MB.Space.s)
            .frame(width: width, alignment: .topLeading)
            .frame(minHeight: height, alignment: .topLeading)
            .background { backdrop }
            .overlay(alignment: .topTrailing) { chip }
            .clipShape(shape)
            .mbSheen(cornerRadius: MB.Radius.stage, period: 7)
            .overlay(shape.strokeBorder(Color.white.opacity(0.3), lineWidth: 1).allowsHitTesting(false))
            .background { shape.fill(LookTone.scrimColour.color).shadow(color: .black.opacity(0.35), radius: 10, x: 0, y: 6) }
            .accessibilityElement(children: .contain)
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 0) {
            records
            Text(bank)
                .mbText(.bodyStrong, color: .white)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            HStack(alignment: .lastTextBaseline, spacing: MB.Space.s) {
                Text(Self.changeLine(summary))
                    .mbText(.caption, color: .white)
                    .lineLimit(type.isAccessibilitySize ? 3 : 1)
                    .minimumScaleFactor(0.7)
                Spacer(minLength: MB.Space.xs)
                Text("\u{2022}\u{2022}\u{2022}\u{2022} " + String(summary.digits.suffix(4)))
                    .mbText(.caption, color: .white)
                    .mbFixedUnlessLarge()
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    private var chip: some View {
        MBCardChip()
            .frame(width: 30, height: 22)
            .padding(MB.Space.m)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private var records: some View {
        Button(action: openRecords) {
            VStack(alignment: .leading, spacing: 0) {
                Text(summary.label).mbText(.caption, color: .white)
                Text(summary.currency.amount(summary.amount))
                    .font(MBFont.custom(size: 32, weight: 600, figure: true, relativeTo: .largeTitle, type: type))
                    .contentTransition(.numericText())
                    .lineLimit(1)
                    .minimumScaleFactor(0.4)
            }
            .padding(.trailing, MB.Space.touch)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { recordsFrame($0) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(summary.spoken)
        .accessibilityHint("Opens your records")
        .accessibilityIdentifier("home-networth")
    }

    private var backdrop: some View {
        Button(action: openBank) {
            ZStack {
                picture
                shade
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityLabel(MBSkinCatalog.skin(cardID).title + " bank card, " + summary.currency.amount(summary.cash) + " in the bank, ending " + summary.digits)
        .accessibilityHint("Opens the bank")
        .accessibilityIdentifier("home-card")
    }

    @ViewBuilder private var picture: some View {
        if let art = MBSkinCatalog.skin(cardID).art {
            Color.clear
                .overlay { MBArt(art).blur(radius: 10).drawingGroup() }
                .overlay(alignment: .trailing) { MBArt(art, contentMode: .fit) }
                .clipped()
        } else {
            LinearGradient(colors: [MB.bankGold1, MB.bankGold3], startPoint: .topLeading, endPoint: .bottomTrailing)
        }
    }

    private var shade: some View {
        let ink: Color = LookTone.scrimColour.color
        return ZStack {
            LinearGradient(stops: [.init(color: ink.opacity(0.84), location: 0),
                                   .init(color: ink.opacity(0.66), location: 0.5),
                                   .init(color: ink.opacity(0.16), location: 0.82),
                                   .init(color: ink.opacity(0.04), location: 1)],
                           startPoint: .leading, endPoint: .trailing)
            LinearGradient(stops: [.init(color: ink.opacity(0), location: 0.55),
                                   .init(color: ink.opacity(0.6), location: 1)],
                           startPoint: .top, endPoint: .bottom)
        }
    }
}
