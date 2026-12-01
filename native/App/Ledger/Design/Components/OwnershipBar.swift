import SwiftUI

struct OwnershipBar: View, Equatable {
    struct Segment: Equatable, Identifiable {
        let id: String
        var label: String
        var percent: Double
        var isYou: Bool
        var color: Color? = nil
    }

    var segments: [Segment]
    var highlight: String? = nil
    var showsLegend = true

    private func color(_ s: Segment) -> Color {
        if let c = s.color { return c }
        if s.isYou { return MB.brassHi }
        let others: [Color] = [MB.info, MB.series4, MB.series5]
        let n: Int = segments.prefix { (x: Segment) -> Bool in x.id != s.id }.filter { (x: Segment) -> Bool in !x.isYou }.count
        return n < others.count ? others[n] : MB.inkSoft
    }

    private var spoken: String {
        segments.map { (s: Segment) -> String in "\(s.isYou ? "You" : s.label) \(Int(s.percent.rounded())) percent" }.joined(separator: ", ")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            GeometryReader { (g: GeometryProxy) in
                let gaps: CGFloat = CGFloat(max(0, segments.count - 1)) * 2
                let usable: CGFloat = max(0, g.size.width - gaps)
                HStack(spacing: 2) {
                    ForEach(segments) { (s: Segment) in
                        Capsule().fill(color(s))
                            .shadow(color: s.isYou ? MB.glowHot : .clear, radius: 4)
                            .overlay { if highlight == s.id { Capsule().strokeBorder(MB.brassHi, lineWidth: 1.5) } }
                            .frame(width: usable * CGFloat(max(0, s.percent) / 100))
                    }
                    Spacer(minLength: 0)
                }
                .frame(maxHeight: .infinity)
                .animation(MBMotion.gauge, value: segments)
            }
            .frame(height: 12)
            .background(Capsule().fill(MB.well))
            .overlay(Capsule().strokeBorder(MB.hair, lineWidth: MB.Stroke.hair))
            if showsLegend {
                WrapRow(spacing: MB.Space.m) {
                    ForEach(segments.prefix(4)) { (s: Segment) in
                        HStack(spacing: 6) {
                            Circle().fill(color(s)).frame(width: 6, height: 6)
                            Text(s.isYou ? "You" : s.label).mbText(.caption, color: MB.inkSoft).lineLimit(1)
                            Text("\(Int(s.percent.rounded()))%").mbText(.smallFigure, color: MB.ink)
                        }
                    }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Ownership")
        .accessibilityValue(spoken)
    }
}
