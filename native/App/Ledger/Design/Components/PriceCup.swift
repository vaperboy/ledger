import SwiftUI

struct PriceCup: View {
    enum Fill {
        case keep, shortfall, materials, staff, rent, running, tax

        var color: Color {
            switch self {
            case .keep: return Color(hex: 0x1F5C3D)
            case .shortfall: return Color(hex: 0x8E3B34)
            case .materials: return Color(hex: 0x5C3A23)
            case .staff: return Color(hex: 0xA8592C)
            case .rent: return Color(hex: 0x5F4C86)
            case .running: return Color(hex: 0x46657A)
            case .tax: return Color(hex: 0x5A5F6B)
            }
        }
    }

    struct Part: Identifiable {
        var id: String
        var value: Double
        var fill: Fill
    }

    var parts: [Part]
    var words: (Double) -> String
    var handle: Bool
    @ScaledMetric(relativeTo: .caption) private var height: CGFloat = 220
    @ScaledMetric(relativeTo: .caption) private var least: CGFloat = 22

    var body: some View {
        let total: Double = max(parts.reduce(0) { $0 + abs($1.value) }, 0.000001)
        let spare: CGFloat = max(0, height - least * CGFloat(parts.count))
        let shape = UnevenRoundedRectangle(topLeadingRadius: 6, bottomLeadingRadius: 34, bottomTrailingRadius: 34, topTrailingRadius: 6, style: .continuous)
        HStack(alignment: .center, spacing: 0) {
            VStack(spacing: 0) {
                ForEach(parts) { (part: Part) in
                    HStack(spacing: MB.Space.xs) {
                        Text(part.id).mbText(.caption, color: .white).lineLimit(1).minimumScaleFactor(0.6)
                        Spacer(minLength: MB.Space.xs)
                        Text((part.value < 0 ? "\u{2212}" : "") + words(abs(part.value)))
                            .mbText(.caption, color: .white).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
                    }
                    .padding(.horizontal, MB.Space.m)
                    .frame(maxWidth: .infinity)
                    .frame(height: least + spare * CGFloat(abs(part.value) / total))
                    .background(part.fill.color)
                    .accessibilityElement(children: .combine)
                }
            }
            .clipShape(shape)
            .padding(MB.Space.xs)
            .overlay(UnevenRoundedRectangle(topLeadingRadius: 10, bottomLeadingRadius: 38, bottomTrailingRadius: 38, topTrailingRadius: 10, style: .continuous)
                .strokeBorder(MB.inkSoft, lineWidth: 3))
            .frame(width: 210)
            Circle()
                .trim(from: 0, to: 0.5)
                .rotation(.degrees(-90))
                .stroke(MB.inkSoft, lineWidth: 8)
                .frame(width: 56, height: 56)
                .offset(x: -28)
                .frame(width: 32, alignment: .leading)
                .opacity(handle ? 1 : 0)
                .accessibilityHidden(true)
        }
        .padding(.leading, MB.Space.xxl)
        .frame(maxWidth: .infinity)
        .accessibilityIdentifier("item-price-cup")
    }
}
