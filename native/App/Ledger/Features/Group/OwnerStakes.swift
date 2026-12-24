import SwiftUI
import Countries

struct OwnerPart: Equatable, Identifiable {
    var id: String
    var name: String
    var percent: Double
}

enum OwnerStake {
    static func colour(_ n: Int, accent: Color) -> Color { n == 0 ? accent : OwnerPalette.others[(n - 1) % OwnerPalette.others.count] }

    static func bar(_ parts: [OwnerPart], accent: Color, highlight: String? = nil) -> MBShareBar {
        MBShareBar(parts: parts.enumerated().map { (n: Int, p: OwnerPart) -> MBShareBar.Part in
            let base: Color = colour(n, accent: accent)
            let lit: Bool = highlight == nil || highlight == p.id
            return MBShareBar.Part(id: p.id, name: p.name, percent: p.percent, color: lit ? base : base.opacity(0.3))
        }, height: 8)
    }

    static func isSole(_ parts: [OwnerPart]) -> Bool { !parts.dropFirst().contains { (p: OwnerPart) -> Bool in p.percent > 0 } }
}

struct OwnerSoleLine: View {
    var value: String

    var body: some View {
        Text("You own all of it \u{00B7} \(value)")
            .mbText(.body, color: MB.inkSoft)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityIdentifier("empty-owners")
    }
}

struct OwnerRow: View {
    var colour: Color
    var name: String
    var detail: String = ""
    var percent: Double
    var value: String
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        HStack(spacing: MB.Space.s) {
            Circle().fill(MBPageInk(colour)).frame(width: 8, height: 8)
            if type.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 0) {
                    who
                    HStack(spacing: MB.Space.s) { figures }
                }
                Spacer(minLength: 0)
            } else {
                who
                Spacer(minLength: MB.Space.s)
                figures
            }
        }
        .frame(minHeight: MB.Space.xxl)
        .accessibilityElement(children: .combine)
    }

    private var who: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(name).mbText(.name, color: MB.ink).lineLimit(type.isAccessibilitySize ? 3 : 1).minimumScaleFactor(0.7)
            if !detail.isEmpty { Text(detail).mbText(.caption, color: MB.inkSoft).lineLimit(2) }
        }
    }

    @ViewBuilder private var figures: some View {
        Text(Figures.percentPoints(percent, decimals: 0)).mbText(.rowFigure, color: MB.ink).fixedSize()
        Text(value).mbText(.rowFigure, color: MB.inkSoft).lineLimit(1).minimumScaleFactor(0.7).layoutPriority(1)
    }
}

struct OwnerStakes: View {
    var parts: [OwnerPart]
    var total: Double
    var money: (Double) -> String
    var accent: Color

    var body: some View {
        if OwnerStake.isSole(parts) {
            OwnerSoleLine(value: money(total))
        } else {
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                OwnerStake.bar(parts, accent: accent)
                ForEach(Array(parts.enumerated()), id: \.element.id) { (n: Int, p: OwnerPart) in
                    OwnerRow(colour: OwnerStake.colour(n, accent: accent), name: p.name, percent: p.percent, value: money(total * p.percent / 100))
                }
            }
        }
    }
}
