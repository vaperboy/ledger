import SwiftUI

struct PriceSlip: View {
    struct Line: Identifiable {
        var id: String
        var detail: String
        var value: String
        var strong: Bool = false
    }

    var title: String
    var subtitle: String
    var lines: [Line]

    private static let paper = Color(hex: 0xFDFAF3)
    private static let ink = Color(hex: 0x1F1B16)
    private static let soft = Color(hex: 0x5E574C)
    private static let kept = Color(hex: 0x17663C)
    private static let owed = Color(hex: 0x8E3B34)

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(title).mbText(.name, color: Self.ink)
                Text(subtitle).mbText(.caption, color: Self.soft)
            }
            ForEach(lines) { (line: Line) in
                Rectangle().fill(Self.soft.opacity(0.35)).frame(height: MB.Stroke.hair)
                HStack(alignment: .firstTextBaseline, spacing: MB.Space.m) {
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text(line.id).mbText(.body, color: Self.ink)
                        Text(line.detail).mbText(.caption, color: Self.soft)
                    }
                    Spacer(minLength: MB.Space.s)
                    Text(line.value)
                        .mbText(line.strong ? .cardFigure : .rowFigure, color: line.strong ? (line.value.hasPrefix("\u{2212}") ? Self.owed : Self.kept) : Self.ink)
                        .monospacedDigit()
                }
                .accessibilityElement(children: .combine)
            }
        }
        .padding(MB.Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: MB.Radius.control, style: .continuous).fill(Self.paper))
        .accessibilityIdentifier("item-price-slip")
    }
}

struct PeopleRow: View {
    var yes: Int
    var of: Int = 10
    @Environment(\.mbPalette) private var palette

    var body: some View {
        HStack(spacing: MB.Space.xs) {
            ForEach(0..<of, id: \.self) { (i: Int) in
                MBIconView(.person, size: 28, color: i < yes ? palette.look.gain : MB.inkFaint)
                    .frame(maxWidth: .infinity)
            }
        }
        .animation(MBMotion.enter, value: yes)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(yes) of \(of) who ask say yes")
    }
}
