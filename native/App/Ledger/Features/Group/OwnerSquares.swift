import SwiftUI
import Countries

struct OwnerPart: Equatable, Identifiable {
    var id: String
    var name: String
    var percent: Double
}

struct OwnerSquares: View {
    let parts: [OwnerPart]
    let accent: Color
    var highlight: String? = nil

    static func counts(_ percents: [Double]) -> [Int] {
        var out: [Int] = []
        var running: Double = 0
        var used: Int = 0
        for p in percents {
            running += max(0, p)
            let upTo: Int = min(100, Int(running.rounded()))
            out.append(upTo - used)
            used = upTo
        }
        return out
    }

    private func colour(_ n: Int) -> Color { n == 0 ? accent : OwnerPalette.others[(n - 1) % OwnerPalette.others.count] }

    private var cells: [Color] {
        var out: [Color] = []
        for (n, count) in Self.counts(parts.map { $0.percent }).enumerated() {
            let lit: Bool = highlight == nil || (parts.indices.contains(n) && parts[n].id == highlight)
            out += Array(repeating: lit ? colour(n) : colour(n).opacity(0.3), count: count)
        }
        if out.count < 100 { out += Array(repeating: MB.hair, count: 100 - out.count) }
        return out
    }

    var body: some View {
        let squares: [Color] = cells
        HStack(alignment: .top, spacing: MB.Space.m) {
            VStack(spacing: MB.Space.xxs) {
                ForEach(0..<10, id: \.self) { (row: Int) in
                    HStack(spacing: MB.Space.xxs) {
                        ForEach(0..<10, id: \.self) { (column: Int) in
                            RoundedRectangle(cornerRadius: MB.Radius.tick, style: .continuous)
                                .fill(squares[row * 10 + column])
                                .aspectRatio(1, contentMode: .fit)
                        }
                    }
                }
            }
            .frame(maxWidth: 164)
            .animation(MBMotion.gauge, value: highlight)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: MB.Space.m) {
                ForEach(Array(parts.enumerated()), id: \.element.id) { (n: Int, p: OwnerPart) in
                    HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                        RoundedRectangle(cornerRadius: MB.Radius.tick).fill(colour(n)).frame(width: 12, height: 12)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(Figures.percentPoints(p.percent, decimals: 0)).mbText(.rowFigure, color: MB.ink)
                            Text(p.name).mbText(.caption, color: MB.inkSoft).lineLimit(2)
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .frame(minWidth: 80, maxWidth: .infinity, alignment: .leading)
        }
    }
}
