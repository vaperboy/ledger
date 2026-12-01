import SwiftUI

struct MarketAllocationBar: View {
    struct Segment: Equatable, Identifiable {
        var label: String
        var fraction: Double
        var id: String { label }
    }

    var segments: [Segment]
    @State private var width: CGFloat = 0
    @State private var grown = false
    @Environment(\.ledgerReduceMotion) private var reduceMotion

    private static let colors: [Color] = [MB.brassHi, MB.info, MB.gain, MB.series4, MB.series5]

    var body: some View {
        let total: Double = max(segments.reduce(0) { $0 + max(0, $1.fraction) }, 0.0001)
        let gaps: CGFloat = CGFloat(max(0, segments.count - 1)) * 2
        let usable: CGFloat = max(0, width - gaps)
        HStack(spacing: 2) {
            ForEach(Array(segments.enumerated()), id: \.element.id) { item in
                Capsule()
                    .fill(Self.colors[item.offset % Self.colors.count])
                    .frame(width: reduceMotion || grown ? usable * CGFloat(max(0, item.element.fraction) / total) : 0, height: 10)
                    .opacity(reduceMotion && !grown ? 0 : 1)
                    .animation(reduceMotion ? MBMotion.fade : MBMotion.gauge.delay(Double(item.offset) * MBMotion.stagger), value: grown)
                    .animation(reduceMotion ? MBMotion.fade : MBMotion.gauge, value: item.element.fraction)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, minHeight: 10, alignment: .leading)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .onAppear { grown = true }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Allocation: " + segments.map { "\($0.label) \(Int(($0.fraction / total * 100).rounded())) percent" }.joined(separator: ", "))
    }
}
