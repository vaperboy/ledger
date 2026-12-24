import SwiftUI

struct BuildMapTint: Equatable {
    var fills: [String: Color] = [:]
    var selected: String? = nil
}

struct BuildCityMap: View {
    var city: String
    var tint = BuildMapTint()

    var body: some View {
        Canvas { (context: inout GraphicsContext, size: CGSize) in
            var page: GraphicsContext = context
            let scale: CGFloat = size.width / BuildMapLayout.size.width
            page.scaleBy(x: scale, y: scale)
            draw(page, height: size.height / max(scale, 0.01))
        }
        .background(tint.fills["Outskirts"] ?? MBLandTone.outskirts)
        .accessibilityHidden(true)
    }

    private func draw(_ context: GraphicsContext, height: CGFloat) {
        let districts: [BuildMapDistrict] = BuildMapLayout.districts(city: city)
        for district in districts where district.name != "Outskirts" {
            let outline: Path = IsoDrawing.polygon(district.points)
            context.fill(outline, with: .color(tint.fills[district.name] ?? MBLandTone.district))
            context.stroke(outline, with: .color(MBLandTone.border), lineWidth: 3)
        }
        drawBlocks(context)
        drawWater(context, height: height)
        if let chosen = districts.first(where: { $0.name == tint.selected }) {
            context.stroke(IsoDrawing.polygon(chosen.points), with: .color(MBLandTone.selectedBorder), style: StrokeStyle(lineWidth: 4, lineJoin: .round))
        }
    }

    private func drawBlocks(_ context: GraphicsContext) {
        var all = Path()
        for block in BuildMapLayout.blocks(city: city) {
            let turn = CGAffineTransform(translationX: block.x, y: block.y).rotated(by: -9 * .pi / 180).translatedBy(x: -block.x, y: -block.y)
            all.addPath(Path(CGRect(x: block.x, y: block.y, width: 22, height: 16)), transform: turn)
        }
        context.fill(all, with: .color(MBLandTone.block))
    }

    private func drawWater(_ context: GraphicsContext, height: CGFloat) {
        let bend: CGFloat = BuildMapLayout.bend(city: city)
        var river = Path()
        river.move(to: CGPoint(x: -10, y: 330))
        river.addCurve(to: CGPoint(x: 190, y: 310), control1: CGPoint(x: 60, y: 318 + bend), control2: CGPoint(x: 90, y: 296 - bend))
        river.addCurve(to: CGPoint(x: 400, y: 288), control1: CGPoint(x: 290, y: 324 + bend), control2: CGPoint(x: 330, y: 268 - bend))
        context.stroke(river, with: .color(MBLandTone.river), lineWidth: 26)
        var roads = Path()
        roads.move(to: CGPoint(x: -10, y: 60 + bend))
        roads.addCurve(to: CGPoint(x: 400, y: 30), control1: CGPoint(x: 120, y: 40 + bend), control2: CGPoint(x: 240, y: 70))
        roads.move(to: CGPoint(x: 60 + bend, y: -10))
        roads.addCurve(to: CGPoint(x: 130 + bend, y: height), control1: CGPoint(x: 80 + bend, y: 120), control2: CGPoint(x: 60, y: 260))
        roads.move(to: CGPoint(x: 300 - bend, y: -10))
        roads.addCurve(to: CGPoint(x: 300 - bend, y: height), control1: CGPoint(x: 280, y: 120), control2: CGPoint(x: 330 - bend, y: 240))
        roads.move(to: CGPoint(x: -10, y: 200 - bend))
        roads.addCurve(to: CGPoint(x: 400, y: 130 + bend), control1: CGPoint(x: 120, y: 180), control2: CGPoint(x: 260, y: 170))
        context.stroke(roads, with: .color(MBLandTone.road), lineWidth: 7)
        for park in [CGRect(x: 14, y: 36, width: 46, height: 32), CGRect(x: 318, y: 92, width: 48, height: 34)] {
            context.fill(Path(ellipseIn: park), with: .color(MBLandTone.park))
        }
    }
}

struct BuildMapLabel: View {
    var title: String
    var detail: String = ""

    var body: some View {
        VStack(spacing: 0) {
            Text(title).mbFace(11, 700, MBLandTone.label)
            if !detail.isEmpty { Text(detail).mbFace(11, 600, MBLandTone.labelSoft) }
        }
        .lineLimit(1)
        .padding(.horizontal, MB.Space.xs)
        .background(RoundedRectangle(cornerRadius: MB.Radius.tick, style: .continuous).fill(MBLandTone.halo.opacity(0.88)))
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }
}
