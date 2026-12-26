import SwiftUI

struct GroupBlock: Equatable, Identifiable {
    var id: Int
    var entityID: String
    var name: String
    var tradeID: String
    var hue: String = ""
    var mark: String = ""
    var logoID: String = ""
    var backdropID: String = ""
    var tint: LookRGB
    var value: Double
    var valueText: String
    var profit: Double
    var profitText: String
}

struct GroupTreemap: View {
    let blocks: [GroupBlock]
    let open: (GroupBlock) -> Void
    let openRest: ([Int]) -> Void
    @Environment(\.dynamicTypeSize) private var type
    @State private var width: CGFloat = 0
    @ScaledMetric(relativeTo: .subheadline) private var nameSize: CGFloat = 15
    @ScaledMetric(relativeTo: .subheadline) private var pictureScale: CGFloat = 1

    static func stackedPicture(scale: CGFloat) -> CGSize {
        let grown: CGFloat = min(2, max(1, scale))
        return CGSize(width: 56 * grown, height: 44 * grown)
    }

    static func profitTone(_ profit: Double) -> Int { profit < -0.5 ? -1 : (profit > 0.5 ? 1 : 0) }

    static func height(count: Int) -> CGFloat { count < 2 ? 140 : (count == 2 ? 148 : 268) }

    static func minSide(count: Int) -> CGFloat { count <= 2 ? 128 : 96 }

    private var height: CGFloat { Self.height(count: blocks.count) }

    var body: some View {
        Group {
            if type.isAccessibilitySize {
                VStack(spacing: TreemapLayout.gap) {
                    ForEach(blocks) { (b: GroupBlock) in tile(b, size: nil) }
                }
            } else {
                let tiles: [TreemapTile] = TreemapLayout.tiles(blocks.map { (b: GroupBlock) in (id: b.id, value: b.value) },
                                                               in: CGSize(width: width, height: height), minSide: Self.minSide(count: blocks.count))
                ZStack(alignment: .topLeading) {
                    ForEach(tiles, id: \.ids) { (t: TreemapTile) in
                        place(t)
                            .frame(width: t.frame.width, height: t.frame.height)
                            .offset(x: t.frame.minX, y: t.frame.minY)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: height, maxHeight: height, alignment: .topLeading)
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder private func place(_ t: TreemapTile) -> some View {
        if t.isRest {
            rest(t)
        } else if let b = blocks.first(where: { (b: GroupBlock) -> Bool in b.id == t.ids.first }) {
            tile(b, size: t.frame.size)
        }
    }

    private func tile(_ b: GroupBlock, size: CGSize?) -> some View {
        Button {
            MBHaptics.play(.tick)
            open(b)
        } label: {
            face(b, size: size)
                .padding(MB.Space.s)
                .frame(maxWidth: .infinity, maxHeight: size == nil ? nil : .infinity, alignment: .topLeading)
                .background { ground(b) }
                .clipShape(RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(MBScalePressStyle(scale: 0.97))
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel("\(b.name), worth \(b.valueText), \(b.profitText) in the last 30 days")
        .accessibilityIdentifier("group-entity-\(b.entityID)")
    }

    private func face(_ b: GroupBlock, size: CGSize?) -> some View {
        let tall: Bool = size.map { $0.height >= 132 } ?? false
        return VStack(alignment: .leading, spacing: 0) {
            name(b, size: size)
            Text(b.valueText).mbText(.smallFigure, color: TradeTint.ink).lineLimit(1).minimumScaleFactor(0.7)
            if tall {
                Color.clear
                    .overlay(alignment: .center) { picture(b) }
                    .padding(.vertical, MB.Space.xs)
                profit(b)
            } else if size != nil {
                Spacer(minLength: 0)
                HStack(alignment: .bottom, spacing: MB.Space.xs) {
                    profit(b)
                    Spacer(minLength: 0)
                    picture(b).frame(width: 36, height: 28)
                }
            } else {
                HStack(alignment: .bottom, spacing: MB.Space.s) {
                    profit(b)
                    Spacer(minLength: 0)
                    picture(b).frame(width: Self.stackedPicture(scale: pictureScale).width, height: Self.stackedPicture(scale: pictureScale).height)
                }
            }
        }
    }

    @ViewBuilder private func name(_ b: GroupBlock, size: CGSize?) -> some View {
        if let size {
            let room: CGFloat = max(1, size.width - MB.Space.s * 2)
            let fit: BlockName = BlockName.fit(b.name, width: room, base: nameSize, floor: 11, maxLines: size.height >= 110 ? 2 : 1) { (s: String, p: CGFloat) -> CGFloat in
                MBFont.width(s, size: p, weight: 700)
            }
            Text(fit.text)
                .font(MBFont.fixed(size: fit.size, weight: 700))
                .foregroundStyle(TradeTint.ink)
                .lineLimit(fit.lines)
                .minimumScaleFactor(0.9)
        } else {
            Text(b.name).mbText(.name, color: TradeTint.ink).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func picture(_ b: GroupBlock) -> some View {
        GeometryReader { (space: GeometryProxy) in
            LogoTile(logoID: b.logoID, tradeID: b.tradeID, hue: b.hue, mark: b.mark, size: min(104, min(space.size.width, space.size.height)))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .accessibilityHidden(true)
    }

    private func ground(_ b: GroupBlock) -> some View {
        b.tint.color
            .overlay {
                if !b.backdropID.isEmpty { CompanyBackdrop(backdropID: b.backdropID, tradeID: b.tradeID).opacity(0.18) }
            }
            .clipped()
            .accessibilityHidden(true)
    }

    private func profit(_ b: GroupBlock) -> some View {
        let tone: Int = Self.profitTone(b.profit)
        return VStack(alignment: .leading, spacing: 0) {
            Text(b.profitText)
                .mbText(.smallFigure, color: tone < 0 ? TradeTint.loss : (tone > 0 ? TradeTint.gain : TradeTint.ink))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text("last 30 days").mbText(.micro, color: TradeTint.soft).lineLimit(1).minimumScaleFactor(0.6)
        }
    }

    private func rest(_ t: TreemapTile) -> some View {
        Button {
            MBHaptics.play(.tick)
            openRest(t.ids)
        } label: {
            VStack(spacing: MB.Space.xxs) {
                Text("\(t.ids.count) more").mbText(.name, color: TradeTint.ink)
                Text("See all").mbText(.caption, color: TradeTint.soft)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .padding(MB.Space.xs)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(TradeTint.pale(0x8A93A0).color)
            .clipShape(RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(MBScalePressStyle(scale: 0.97))
        .accessibilityLabel("\(t.ids.count) more businesses")
        .accessibilityIdentifier("group-more")
    }
}
