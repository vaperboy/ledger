import SwiftUI

struct MBShareBar: View {
    struct Part: Hashable, Identifiable {
        let id: String
        let name: String
        let percent: Double
        let color: Color
    }

    static let palette: [Color] = [MB.brassHi, MB.info, MB.gain, MB.series4, MB.series5]

    let parts: [Part]
    var height: CGFloat = 12

    private var total: Double { parts.reduce(0) { $0 + max($1.percent, 0) } }

    var body: some View {
        GeometryReader { (g: GeometryProxy) in
            let sum: Double = max(total, 0.0001)
            let gap: CGFloat = 2
            let room: CGFloat = max(0, g.size.width - gap * CGFloat(max(parts.count - 1, 0)))
            HStack(spacing: gap) {
                ForEach(parts) { (p: Part) in
                    Rectangle()
                        .fill(p.color)
                        .frame(width: room * CGFloat(max(p.percent, 0) / sum))
                }
            }
            .clipShape(Capsule())
        }
        .frame(height: height)
        .animation(MBMotion.gauge, value: parts)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(parts.map { (p: Part) -> String in "\(p.name) \(Int(p.percent.rounded())) percent" }.joined(separator: ", "))
    }
}
