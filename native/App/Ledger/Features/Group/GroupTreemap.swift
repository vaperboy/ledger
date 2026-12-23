import SwiftUI

struct GroupBlock: Equatable, Identifiable {
    var id: Int
    var entityID: String
    var name: String
    var tradeID: String
    var hue: String
    var value: Double
    var valueText: String
    var profit: Double
    var profitText: String
}

struct GroupTreemap: View {
    let blocks: [GroupBlock]
    let height: CGFloat
    let open: (GroupBlock) -> Void
    let openRest: ([Int]) -> Void
    @Environment(\.dynamicTypeSize) private var type
    @State private var width: CGFloat = 0

    var body: some View {
        Group {
            if type.isAccessibilitySize {
                VStack(spacing: TreemapLayout.gap) {
                    ForEach(blocks) { (b: GroupBlock) in tile(b, size: nil) }
                }
            } else {
                let tiles: [TreemapTile] = TreemapLayout.tiles(blocks.map { (b: GroupBlock) in (id: b.id, value: b.value) },
                                                               in: CGSize(width: width, height: height))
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
        let tall: Bool = size.map { $0.height >= 112 } ?? true
        let big: Bool = size.map { $0.height >= 150 && $0.width >= 130 } ?? false
        return Button {
            MBHaptics.play(.tick)
            open(b)
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                Text(b.name)
                    .mbText(.name, color: TradeTint.ink)
                    .lineLimit(size == nil ? nil : (tall ? 2 : 1))
                    .minimumScaleFactor(0.75)
                Text(b.valueText).mbText(.cardFigure, color: TradeTint.ink).lineLimit(1).minimumScaleFactor(0.6)
                Text(b.profitText)
                    .mbText(.caption, color: b.profit < -0.5 ? TradeTint.loss : TradeTint.gain)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                if big {
                    Spacer(minLength: MB.Space.xs)
                    MBArt(EmpireArt.trade(b.tradeID), contentMode: .fit)
                        .frame(maxWidth: .infinity, maxHeight: 90, alignment: .leading)
                        .accessibilityHidden(true)
                }
            }
            .padding(MB.Space.s)
            .frame(maxWidth: .infinity, maxHeight: size == nil ? nil : .infinity, alignment: .topLeading)
            .background(TradeTint.of(b.tradeID, hue: b.hue))
            .clipShape(RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(MBScalePressStyle(scale: 0.97))
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel("\(b.name), worth \(b.valueText), \(b.profitText) this month")
        .accessibilityIdentifier("group-entity-\(b.entityID)")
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
