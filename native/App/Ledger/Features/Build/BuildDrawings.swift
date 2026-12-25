import SwiftUI
import Property

enum BuildShape: CaseIterable, Equatable {
    case house, flats, shop, warehouse, office, farm, parking, site, plot

    init(kind: BuildingKind) {
        switch kind {
        case .house, .mansion: self = .house
        case .apartments, .hotel: self = .flats
        case .shop, .restaurant, .casino: self = .shop
        case .factory, .warehouse: self = .warehouse
        case .office, .dataCentre: self = .office
        case .farm: self = .farm
        case .parking: self = .parking
        }
    }
}

enum IsoDrawing {
    static let across: CGFloat = 0.86
    static let down: CGFloat = 0.5

    struct Block {
        var x: CGFloat
        var y: CGFloat
        var width: CGFloat
        var depth: CGFloat
        var height: CGFloat
        var solid: MBSolid
        var rows: Int
    }

    static func polygon(_ points: [CGPoint]) -> Path {
        var path = Path()
        guard let first = points.first else { return path }
        path.move(to: first)
        for point in points.dropFirst() { path.addLine(to: point) }
        path.closeSubpath()
        return path
    }

    static func draw(_ block: Block, in context: GraphicsContext) {
        let origin = CGPoint(x: block.x, y: block.y)
        let right = CGPoint(x: block.x + block.width * across, y: block.y - block.width * down)
        let left = CGPoint(x: block.x - block.depth * across, y: block.y - block.depth * down)
        let back = CGPoint(x: block.x + (block.width - block.depth) * across, y: block.y - (block.width + block.depth) * down)
        let up: (CGPoint) -> CGPoint = { (p: CGPoint) -> CGPoint in CGPoint(x: p.x, y: p.y - block.height) }
        context.fill(polygon([origin, right, up(right), up(origin)]), with: .color(block.solid.right))
        context.fill(polygon([origin, left, up(left), up(origin)]), with: .color(block.solid.left))
        context.fill(polygon([up(origin), up(right), up(back), up(left)]), with: .color(block.solid.top))
        windows(block, origin: origin, side: right, length: block.width, in: context)
        windows(block, origin: origin, side: left, length: block.depth, in: context)
    }

    private static func windows(_ block: Block, origin: CGPoint, side: CGPoint, length: CGFloat, in context: GraphicsContext) {
        guard block.rows > 0 else { return }
        let floorHeight: CGFloat = block.height / CGFloat(block.rows)
        let count: Int = max(2, Int(length / 7))
        for row in 0..<block.rows {
            let lift: CGFloat = block.height * (CGFloat(row) + 0.35) / CGFloat(block.rows)
            for column in 0..<count {
                let from: CGFloat = (CGFloat(column) + 0.28) / CGFloat(count)
                let to: CGFloat = (CGFloat(column) + 0.72) / CGFloat(count)
                let at: (CGFloat, CGFloat) -> CGPoint = { (t: CGFloat, z: CGFloat) -> CGPoint in
                    CGPoint(x: origin.x + (side.x - origin.x) * t, y: origin.y + (side.y - origin.y) * t - z)
                }
                context.fill(polygon([at(from, lift), at(to, lift), at(to, lift + floorHeight * 0.42), at(from, lift + floorHeight * 0.42)]), with: .color(block.solid.window))
            }
        }
    }

    static func draw(_ shape: BuildShape, in context: GraphicsContext) {
        switch shape {
        case .flats: draw(Block(x: 30, y: 58, width: 20, depth: 16, height: 40, solid: MBLandTone.flats, rows: 6), in: context)
        case .office: draw(Block(x: 30, y: 58, width: 20, depth: 16, height: 36, solid: MBLandTone.office, rows: 5), in: context)
        case .shop: draw(Block(x: 30, y: 50, width: 22, depth: 18, height: 16, solid: MBLandTone.shop, rows: 1), in: context)
        case .warehouse: draw(Block(x: 24, y: 50, width: 34, depth: 22, height: 15, solid: MBLandTone.store, rows: 1), in: context)
        case .parking: draw(Block(x: 30, y: 50, width: 28, depth: 22, height: 8, solid: MBLandTone.store, rows: 1), in: context)
        case .house: house(MBLandTone.house, in: context)
        case .farm: house(MBLandTone.farm, in: context)
        case .site: site(in: context)
        case .plot: plot(in: context)
        }
    }

    private static func house(_ solid: MBSolid, in context: GraphicsContext) {
        draw(Block(x: 30, y: 50, width: 18, depth: 16, height: 12, solid: solid, rows: 1), in: context)
        context.fill(polygon([CGPoint(x: 30, y: 38), CGPoint(x: 45.5, y: 29), CGPoint(x: 32, y: 18)]), with: .color(MBLandTone.roofRight))
        context.fill(polygon([CGPoint(x: 30, y: 38), CGPoint(x: 16.2, y: 30), CGPoint(x: 32, y: 18)]), with: .color(MBLandTone.roofLeft))
    }

    private static func site(in context: GraphicsContext) {
        draw(Block(x: 32, y: 57, width: 22, depth: 18, height: 20, solid: MBLandTone.site, rows: 2), in: context)
        var crane = Path()
        crane.move(to: CGPoint(x: 9, y: 56))
        crane.addLine(to: CGPoint(x: 9, y: 4))
        crane.move(to: CGPoint(x: 4, y: 9))
        crane.addLine(to: CGPoint(x: 52, y: 9))
        crane.move(to: CGPoint(x: 9, y: 4))
        crane.addLine(to: CGPoint(x: 30, y: 9))
        crane.move(to: CGPoint(x: 44, y: 9))
        crane.addLine(to: CGPoint(x: 44, y: 21))
        context.stroke(crane, with: .color(MBLandTone.crane), lineWidth: MB.Stroke.rim)
    }

    private static func plot(in context: GraphicsContext) {
        let outline: Path = polygon([CGPoint(x: 32, y: 48), CGPoint(x: 54, y: 35), CGPoint(x: 30, y: 21), CGPoint(x: 8, y: 34)])
        context.fill(outline, with: .color(MBLandTone.emptyFill))
        context.stroke(outline, with: .color(MBLandTone.plotLine), style: StrokeStyle(lineWidth: MB.Stroke.rim, dash: [5, 3]))
    }
}

struct IsoThing: View {
    var shape: BuildShape
    var side: CGFloat = 46

    var body: some View {
        Canvas { (context: inout GraphicsContext, size: CGSize) in
            var scaled: GraphicsContext = context
            scaled.scaleBy(x: size.width / 60, y: size.height / 60)
            IsoDrawing.draw(shape, in: scaled)
        }
        .frame(width: side, height: side)
        .accessibilityHidden(true)
    }
}

enum PlotTenant: Equatable { case bare, parking, storage, grazing }

struct PlotSurvey: View {
    static let ratio: CGFloat = 390.0 / 270.0
    static let labelCentre: CGPoint = CGPoint(x: 210, y: 152)
    static let labelBand: ClosedRange<CGFloat> = 126...178
    static let frontRow: CGFloat = 94
    static let backRow: CGFloat = 188

    var tenant: PlotTenant = .bare
    var ground: GroundSize?
    var headline: String = ""
    var caption: String = ""

    var body: some View {
        Canvas { (context: inout GraphicsContext, size: CGSize) in
            var page: GraphicsContext = context
            page.scaleBy(x: size.width / 390, y: size.height / 270)
            Self.ground(in: page)
            Self.plot(tenant, in: page)
        }
        .aspectRatio(Self.ratio, contentMode: .fit)
        .overlay { sides }
        .overlay {
            GeometryReader { (box: GeometryProxy) in
                label.position(x: box.size.width * Self.labelCentre.x / 390, y: box.size.height * Self.labelCentre.y / 270)
            }
        }
        .background(MBLandTone.survey)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(["Plot drawing", headline, caption, spokenSides].filter { !$0.isEmpty }.joined(separator: ", "))
    }

    private var spokenSides: String {
        ground.map { (g: GroundSize) -> String in "\(g.width) by \(g.depth) metres" } ?? ""
    }

    @ViewBuilder private var sides: some View {
        if let ground {
            GeometryReader { (geo: GeometryProxy) in
                let sx: CGFloat = geo.size.width / 390
                let sy: CGFloat = geo.size.height / 270
                Text("\(ground.width) m").mbFace(14, 700, MBLandTone.label)
                    .position(x: 205 * sx, y: 66 * sy)
                Text("\(ground.depth) m").mbFace(14, 700, MBLandTone.label)
                    .rotationEffect(.degrees(-90))
                    .position(x: 100 * sx, y: 158 * sy)
            }
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
        }
    }

    private var label: some View {
        VStack(spacing: MB.Space.xxs) {
            if !headline.isEmpty { Text(headline).mbFace(22, 800, MBLandTone.label, .figure).lineLimit(1).minimumScaleFactor(0.7) }
            if !caption.isEmpty { Text(caption).mbFace(12, 600, MBLandTone.labelSoft).lineLimit(1).minimumScaleFactor(0.7) }
        }
        .minimumScaleFactor(0.6)
        .frame(maxWidth: 160)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }

    static func parked(row: Int, column: Int) -> CGRect {
        let top: CGFloat = row == 0 ? frontRow : backRow
        return CGRect(x: 150 + CGFloat(column) * 30, y: top - CGFloat(column) * 2, width: 16, height: 26)
    }

    static func stacked(row: Int, column: Int) -> CGRect {
        let top: CGFloat = row == 0 ? frontRow : backRow
        return CGRect(x: 142 + CGFloat(column) * 38, y: top - CGFloat(column) * 2, width: 28, height: 26)
    }

    static func grazer(_ index: Int) -> CGRect {
        let top: CGFloat = index / 4 == 0 ? frontRow + 2 : backRow
        return CGRect(x: 148 + CGFloat(index % 4) * 38, y: top + CGFloat(index % 2) * 8, width: 22, height: 14)
    }

    private static func ground(in context: GraphicsContext) {
        context.fill(Path(CGRect(x: 0, y: 0, width: 390, height: 270)), with: .color(MBLandTone.survey))
        for index in 0..<5 {
            let base: CGFloat = 90 + CGFloat(index) * 41
            var line = Path()
            line.move(to: CGPoint(x: -10, y: base))
            line.addCurve(to: CGPoint(x: 400, y: base - 30), control1: CGPoint(x: 80, y: base - 30), control2: CGPoint(x: 180, y: base + 20))
            context.stroke(line, with: .color(MBLandTone.contour), lineWidth: MB.Stroke.icon)
        }
        var road = Path()
        road.move(to: CGPoint(x: -10, y: 262))
        road.addLine(to: CGPoint(x: 400, y: 236))
        context.stroke(road, with: .color(MBLandTone.road), lineWidth: 26)
        context.stroke(road, with: .color(MBLandTone.kerb), style: StrokeStyle(lineWidth: MB.Stroke.icon, dash: [10, 8]))
        for (x, y, r) in [(66.0, 120.0, 16.0), (86.0, 140.0, 11.0), (340.0, 130.0, 15.0), (332.0, 158.0, 10.0)] {
            context.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)), with: .color(MBLandTone.tree))
        }
    }

    private static func plot(_ tenant: PlotTenant, in context: GraphicsContext) {
        let corners: [CGPoint] = [CGPoint(x: 118, y: 92), CGPoint(x: 292, y: 80), CGPoint(x: 302, y: 212), CGPoint(x: 128, y: 226)]
        let outline: Path = IsoDrawing.polygon(corners)
        context.fill(outline, with: .color(MBLandTone.plotFill))
        context.stroke(outline, with: .color(MBLandTone.plotLine), lineWidth: 3)
        contents(tenant, in: context)
        for corner in corners {
            let dot = Path(ellipseIn: CGRect(x: corner.x - 5, y: corner.y - 5, width: 10, height: 10))
            context.fill(dot, with: .color(MBLandTone.road))
            context.stroke(dot, with: .color(MBLandTone.plotLine), lineWidth: MB.Stroke.rim)
        }
    }

    private static func contents(_ tenant: PlotTenant, in context: GraphicsContext) {
        switch tenant {
        case .bare: break
        case .parking:
            for column in 0..<5 {
                var bay = Path()
                let x: CGFloat = 143 + CGFloat(column) * 30
                let lean: CGFloat = CGFloat(column) * 2
                bay.move(to: CGPoint(x: x, y: frontRow - lean))
                bay.addLine(to: CGPoint(x: x, y: labelBand.lowerBound - lean))
                bay.move(to: CGPoint(x: x, y: labelBand.upperBound))
                bay.addLine(to: CGPoint(x: x, y: backRow + 28 - lean))
                context.stroke(bay, with: .color(MBLandTone.bay), lineWidth: MB.Stroke.rim)
            }
            for row in 0..<2 {
                for column in 0..<4 {
                    context.fill(Path(roundedRect: parked(row: row, column: column), cornerRadius: MBLandShape.car), with: .color(MBLandTone.cars[(column + row * 3) % 4]))
                }
            }
        case .storage:
            for row in 0..<2 {
                for column in 0..<4 {
                    let rect = stacked(row: row, column: column)
                    context.fill(Path(rect), with: .color(MBLandTone.crate))
                    var cross = Path()
                    cross.move(to: rect.origin)
                    cross.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
                    context.stroke(cross, with: .color(MBLandTone.road), lineWidth: MB.Stroke.icon)
                }
            }
        case .grazing:
            for index in 0..<7 {
                let body: CGRect = grazer(index)
                context.fill(Path(ellipseIn: body), with: .color(MBLandTone.road))
                context.fill(Path(ellipseIn: CGRect(x: body.minX + 17, y: body.minY - 2, width: 9, height: 9)), with: .color(MBLandTone.labelSoft))
            }
        }
    }
}

enum TowerLook: Equatable {
    case design(finish: Int)
    case site(stage: BuildStageKind, floor: Int, progress: Double)
    case lit(taken: Int, total: Int)
}

struct TowerDrawing: View {
    static let mostFloors = 14

    var floors: Int
    var bays: Int = 6
    var look: TowerLook
    var height: CGFloat = 200

    static func upperFloors(_ floors: Int) -> Int { min(max(floors, 1), mostFloors) - 1 }

    private var shownFloors: Int { Self.upperFloors(floors) + 1 }

    var body: some View {
        Canvas { (context: inout GraphicsContext, size: CGSize) in
            drawGround(context, size)
            drawTower(context, size)
        }
        .frame(height: height)
        .frame(maxWidth: .infinity)
        .modifier(BuildReveal())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }

    private var spoken: String {
        switch look {
        case .design: return "\(BuildText.floors(floors)) drawing"
        case .site(let stage, _, let progress): return "Building site, \(stage.title), \(Int(saturating: (progress * 100).rounded())) per cent built"
        case .lit(let taken, let total): return "\(taken) of \(total) let"
        }
    }

    private var stage: BuildStageKind? {
        if case .site(let stage, _, _) = look { return stage }
        return nil
    }

    private var hasCrane: Bool {
        stage == .groundWorks || stage == .frame || stage == .windowsAndRoof
    }

    private var hasRoof: Bool {
        switch stage {
        case .none: return true
        case .windowsAndRoof, .insideWork, .handover: return true
        case .permit, .groundWorks, .frame: return false
        }
    }

    private func drawGround(_ context: GraphicsContext, _ size: CGSize) {
        context.fill(Path(CGRect(x: 0, y: size.height - 3, width: size.width, height: 3)), with: .color(MBPrintTone.line))
    }

    private func drawTower(_ context: GraphicsContext, _ size: CGSize) {
        let width: CGFloat = min(190, size.width * 0.52)
        let ground: CGFloat = 26
        let roof: CGFloat = 12
        let room: CGFloat = size.height - 3 - ground - roof - (self.stage == nil ? 6 : 56)
        let upper: Int = self.stage == nil ? max(0, shownFloors - 1) : shownFloors
        let storey: CGFloat = min(34, room / CGFloat(max(upper, 1)))
        let left: CGFloat = (size.width - width) / 2
        let base: CGFloat = size.height - 3 - ground
        drawBase(context, CGRect(x: left, y: base, width: width, height: ground))
        for index in 0..<upper {
            let rect = CGRect(x: left, y: base - storey * CGFloat(index + 1), width: width, height: storey)
            drawStorey(context, rect: rect, index: index)
        }
        let top: CGFloat = base - storey * CGFloat(upper)
        if hasCrane {
            drawCrane(context, size: size, towerLeft: left, towerTop: top)
        }
        if hasRoof {
            context.stroke(Path(CGRect(x: left + width / 2 - 22, y: top - roof, width: 44, height: roof)), with: .color(MBPrintTone.line), lineWidth: MB.Stroke.icon)
        }
    }

    private func drawBase(_ context: GraphicsContext, _ rect: CGRect) {
        let planned: Bool = stage == .permit || stage == .groundWorks
        if !planned { context.fill(Path(rect), with: .color(groundFill)) }
        context.stroke(Path(rect), with: .color(planned ? MBPrintTone.lineSoft : MBPrintTone.line),
                       style: StrokeStyle(lineWidth: MB.Stroke.icon, dash: planned ? [5, 4] : []))
        if stage == .groundWorks {
            var soil = Path()
            var x: CGFloat = rect.minX
            while x < rect.maxX - rect.height {
                soil.move(to: CGPoint(x: x, y: rect.maxY))
                soil.addLine(to: CGPoint(x: x + rect.height, y: rect.minY))
                x += 16
            }
            context.stroke(soil, with: .color(MBPrintTone.lamp), lineWidth: MB.Stroke.icon)
        } else if !planned {
            context.stroke(Path(CGRect(x: rect.midX - 13, y: rect.minY + 5, width: 26, height: rect.height - 5)), with: .color(MBPrintTone.line), lineWidth: MB.Stroke.icon)
        }
    }

    private var groundFill: Color {
        switch look {
        case .design: return Color.clear
        case .site: return MBPrintTone.built
        case .lit: return MBPrintTone.night
        }
    }

    private func isPlanned(_ index: Int) -> Bool {
        guard case .site(let stage, let floor, _) = look else { return false }
        switch stage {
        case .permit, .groundWorks: return true
        case .frame: return index >= floor - 1
        case .windowsAndRoof, .insideWork, .handover: return false
        }
    }

    private func drawStorey(_ context: GraphicsContext, rect: CGRect, index: Int) {
        let planned: Bool = isPlanned(index)
        switch look {
        case .design(let finish):
            context.fill(Path(rect), with: .color(MBPrintTone.line.opacity(finish <= 1 ? 0.04 : (finish == 2 ? 0.1 : 0.18))))
        case .site:
            if !planned { context.fill(Path(rect), with: .color(MBPrintTone.built)) }
        case .lit:
            context.fill(Path(rect), with: .color(MBPrintTone.night))
        }
        context.stroke(Path(rect), with: .color(planned ? MBPrintTone.lineSoft : MBPrintTone.line),
                       style: StrokeStyle(lineWidth: MB.Stroke.icon, dash: planned ? [5, 4] : []))
        if stage == nil || hasRoof { drawWindows(context, rect: rect, floor: index) }
    }

    private var hasDimFrames: Bool {
        if case .design = look { return false }
        return true
    }

    private func litCells(cells: Int) -> Int {
        switch look {
        case .lit(let taken, let total): return total > 0 ? Int(saturating: (Double(taken) / Double(total) * Double(cells)).rounded()) : 0
        case .site(let stage, _, _): return stage == .handover ? cells : (stage == .insideWork ? cells / 3 : 0)
        case .design: return 0
        }
    }

    private func drawWindows(_ context: GraphicsContext, rect: CGRect, floor: Int) {
        let count: Int = max(1, bays)
        let slot: CGFloat = rect.width / CGFloat(count)
        let size = CGSize(width: min(18, slot * 0.6), height: min(15, rect.height * 0.55))
        let cells: Int = max(1, shownFloors * count)
        let filled: Int = litCells(cells: cells)
        for bay in 0..<count {
            let window = CGRect(x: rect.minX + slot * CGFloat(bay) + (slot - size.width) / 2, y: rect.midY - size.height / 2, width: size.width, height: size.height)
            if (floor * count + bay) * 7 % cells < filled {
                context.fill(Path(window), with: .color(MBPrintTone.lamp))
            } else {
                context.stroke(Path(window), with: .color(hasDimFrames ? MBPrintTone.lineSoft : MBPrintTone.line), lineWidth: MB.Stroke.icon)
            }
        }
    }
    private func drawCrane(_ context: GraphicsContext, size: CGSize, towerLeft: CGFloat, towerTop: CGFloat) {
        let mast: CGFloat = max(14, towerLeft - 36)
        let jib: CGFloat = 26
        var steel = Path()
        steel.move(to: CGPoint(x: mast, y: size.height - 3))
        steel.addLine(to: CGPoint(x: mast, y: jib))
        steel.move(to: CGPoint(x: mast + 12, y: size.height - 3))
        steel.addLine(to: CGPoint(x: mast + 12, y: jib))
        var y: CGFloat = size.height - 3
        var near = true
        while y - 24 > jib {
            steel.move(to: CGPoint(x: near ? mast : mast + 12, y: y))
            steel.addLine(to: CGPoint(x: near ? mast + 12 : mast, y: y - 24))
            near.toggle()
            y -= 24
        }
        steel.move(to: CGPoint(x: mast - 16, y: jib))
        steel.addLine(to: CGPoint(x: size.width - 70, y: jib))
        steel.move(to: CGPoint(x: mast + 6, y: jib - 20))
        steel.addLine(to: CGPoint(x: mast - 16, y: jib))
        steel.move(to: CGPoint(x: mast + 6, y: jib - 20))
        steel.addLine(to: CGPoint(x: size.width - 90, y: jib))
        let hook: CGFloat = size.width / 2 + 34
        steel.move(to: CGPoint(x: hook, y: jib))
        steel.addLine(to: CGPoint(x: hook, y: max(jib + 8, towerTop - 14)))
        context.stroke(steel, with: .color(MBPrintTone.lamp), lineWidth: MB.Stroke.rim)
        context.fill(Path(CGRect(x: hook - 14, y: max(jib + 8, towerTop - 14), width: 28, height: 10)), with: .color(MBPrintTone.lamp))
    }
}
