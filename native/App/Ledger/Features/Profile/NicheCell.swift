import SwiftUI
import Simulation

struct NicheCell: View {
    @Environment(\.mbPalette) private var palette
    enum Picture {
        case piece(ArtifactItem)
        case card(CardDef)
        case trophy(key: String)
        case outline(ArtifactDef?)
    }

    let picture: Picture
    let name: String
    let plate: String
    var rarity: MBRarity? = nil
    var isNew: Bool = false
    var locked: Bool = false
    var waiting: String? = nil

    @State private var measured: CGFloat = 100
    @State private var crossing: CGFloat = -1
    @State private var crossed = false
    @Environment(\.mbMotion) private var motion

    private var width: CGFloat { measured }
    private var radius: CGFloat { MB.Radius.well }
    private var edge: MBRarity? { locked ? nil : rarity.flatMap { $0 >= .rare ? $0 : nil } }
    private var spotColor: Color { edge?.color.opacity(0.22) ?? MB.brassHi.opacity(0.16) }
    private var spotBoost: Double { isNew && !locked ? 1.6 : 1 }

    var body: some View {
        VStack(spacing: MB.Space.xs) {
            recess
            Text(name).mbText(.caption, color: MB.ink).lineLimit(2).multilineTextAlignment(.center)
        }
        .onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { measured = $0 }
        .onScrollVisibilityChange(threshold: 0.2) { visible in
            guard visible, isNew, !crossed, !motion.reduceMotion else { return }
            crossed = true
            withAnimation(MBMotion.timed(.easeInOut, MBMotion.sweep).speed(MBMotion.speed)) { crossing = 1.4 }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }

    private var spoken: String {
        if locked { return "Locked: \(name). " + (waiting ?? "Not won yet.") }
        var parts: [String] = [name]
        if let rarity { parts.append(String(describing: rarity)) }
        parts.append(plate)
        if isNew { parts.append("new") }
        return parts.joined(separator: ", ")
    }

    private var recess: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return Color.clear
            .aspectRatio(1 / 1.3, contentMode: .fit)
            .mbFixedWell(radius: radius)
            .overlay {
                ZStack {
                    if !locked {
                        RadialGradient(colors: [spotColor, .clear], center: .top, startRadius: 0, endRadius: width * 1.3 * 0.7)
                            .opacity(spotBoost)
                    }
                    art
                        .saturation(locked ? 0 : 1)
                        .opacity(locked ? 0.25 : 1)
                        .frame(maxHeight: .infinity, alignment: .bottom)
                        .padding(.bottom, width * 1.3 * 0.38 - width * 0.06)
                    if isNew && !locked && !motion.reduceMotion {
                        LinearGradient(colors: [.clear, MB.sheen, .clear], startPoint: .leading, endPoint: .trailing)
                            .frame(width: width * 0.4)
                            .rotationEffect(.degrees(20))
                            .offset(x: crossing * width)
                            .allowsHitTesting(false)
                    }
                }
                .clipShape(shape)
            }
            .overlay(alignment: .topTrailing) {
                if locked {
                    MBIconView(.lock, size: 14, color: MB.inkFaint).padding(MB.Space.s)
                } else if isNew {
                    MBNewDot().padding(MB.Space.s)
                }
            }
            .overlay {
                if let edge { shape.strokeBorder(edge.color, lineWidth: 1.5) }
            }
            .mbGlow(edge?.color.opacity(edge?.glowOpacity ?? 0) ?? .clear, radius: edge?.glowRadius ?? 0)
            .modifier(LegendarySheen(on: edge == .legendary, radius: radius))
            .overlay(alignment: .bottom) { plateView.offset(y: 9) }
            .padding(.bottom, MB.Space.s)
    }

    private var plateView: some View {
        Text(locked ? (waiting ?? "Not yet") : plate)
            .mbText(.micro, color: MB.brass)
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.9)
            .padding(.horizontal, MB.Space.xs)
            .frame(height: 18)
            .background(Capsule().fill(MBInk(MB.well)))
            .background(Capsule().fill(MBInk(MB.cardBottom)))
            .overlay(Capsule().strokeBorder(MBEdge(MB.brassEdge), lineWidth: MB.Stroke.hair))
    }

    @ViewBuilder private var art: some View {
        let side: CGFloat = width * 0.62
        ZStack {
            Ellipse().fill(MB.shadowInk.opacity(0.4)).frame(width: width * 0.5, height: 8).offset(y: side * 0.5)
            switch picture {
            case .piece(let item):
                if let def = ArtifactCatalog.def(item.defID) { ItemArt(artifact: def, size: side) }
            case .card(let def):
                CardThumb(def: def, width: NicheCell.cardWidth(niche: width))
            case .trophy(let key):
                ArtLoaded(source: ArtLibrary.trophySource(key), size: CGSize(width: side, height: side)) { phase in
                    if let image = phase.image { image.resizable().scaledToFit() } else { Color.clear }
                }
                .frame(width: side, height: side)
            case .outline(let def):
                if let def { ItemArt(artifact: def, size: side) }
            }
        }
        .frame(width: isCard ? NicheCell.cardWidth(niche: width) : side, height: side)
    }

    private var isCard: Bool {
        if case .card = picture { return true }
        return false
    }

    static func cardWidth(niche: CGFloat) -> CGFloat { niche * 0.9 }
}

private struct LegendarySheen: ViewModifier {
    var on: Bool
    var radius: CGFloat

    func body(content: Content) -> some View {
        if on { content.mbSheen(cornerRadius: radius) } else { content }
    }
}
