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

struct OwnerRing: View {
    var parts: [OwnerPart]
    var accent: Color
    var highlight: String? = nil
    var centre: String
    var caption: String

    static func arcs(_ parts: [OwnerPart]) -> [ClosedRange<Double>] {
        let total: Double = max(parts.reduce(0) { $0 + max($1.percent, 0) }, 0.0001)
        var from: Double = 0
        return parts.map { (p: OwnerPart) -> ClosedRange<Double> in
            let to: Double = from + max(p.percent, 0) / total
            defer { from = to }
            return from...to
        }
    }

    var body: some View {
        let arcs: [ClosedRange<Double>] = Self.arcs(parts)
        let gap: Double = parts.count > 1 ? 0.004 : 0
        ZStack {
            ForEach(Array(parts.enumerated()), id: \.element.id) { (n: Int, p: OwnerPart) in
                let base: Color = OwnerStake.colour(n, accent: accent)
                let lit: Bool = highlight == nil || highlight == p.id
                Circle()
                    .inset(by: 11)
                    .trim(from: arcs[n].lowerBound, to: max(arcs[n].lowerBound, arcs[n].upperBound - gap))
                    .stroke(MBPageInk(lit ? base : base.opacity(0.3)), style: StrokeStyle(lineWidth: 22))
                    .rotationEffect(.degrees(-90))
            }
            VStack(spacing: 0) {
                Text(centre).mbText(.cardTitle, color: MB.ink).lineLimit(1).minimumScaleFactor(0.6)
                Text(caption).mbText(.caption, color: MB.inkSoft).lineLimit(1).minimumScaleFactor(0.6)
            }
            .padding(MB.Space.xl)
        }
        .frame(width: 140, height: 140)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(parts.map { (p: OwnerPart) -> String in "\(p.name) \(Figures.percentPoints(p.percent, decimals: 0))" }.joined(separator: ", "))
    }
}

struct OwnerFace: View {
    var name: String
    var isYou: Bool
    @ObservedObject private var local = ProfileLocal.shared

    static func isPerson(_ name: String) -> Bool { name != "Other shareholders" && EmpireBuyerGlyph.icon(forBuyer: name) == .person }

    var body: some View {
        if isYou {
            MBPortrait(look: local.avatar, mood: nil, size: .m, label: name, ring: .none)
        } else if Self.isPerson(name) {
            MBPortrait(look: AvatarLook.generated(for: name), mood: nil, size: .m, label: name, ring: .none)
        } else {
            MBIconView(name == "Other shareholders" ? .team : .bank, size: MB.Icon.m, color: MB.brass)
                .frame(width: MBPortrait.Size.m.rawValue, height: MBPortrait.Size.m.rawValue)
                .background(Circle().fill(MBPageInk(MB.well)))
                .accessibilityLabel(name)
        }
    }
}

struct OwnerPersonRow: View {
    var name: String
    var isYou: Bool
    var colour: Color
    var line: String
    var detail: String = ""

    var body: some View {
        HStack(spacing: MB.Space.m) {
            OwnerFace(name: name, isYou: isYou)
                .overlay(Circle().strokeBorder(MBPageInk(colour), lineWidth: 2))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                Text(name).mbText(.name, color: MB.ink).lineLimit(1).minimumScaleFactor(0.7)
                Text(line).mbText(.caption, color: MB.inkSoft).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                if !detail.isEmpty { Text(detail).mbText(.caption, color: MB.inkFaint).lineLimit(2) }
            }
        }
        .accessibilityElement(children: .combine)
    }
}
