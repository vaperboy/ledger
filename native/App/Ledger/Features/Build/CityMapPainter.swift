import CoreGraphics
import Property
import UIKit

struct CityMapPainter {
    var scene: CityMapScene
    var zoom: CGFloat
    var clip: CGRect
    var density: CGFloat = 3

    private var reach: CGRect { clip.insetBy(dx: -90, dy: -90) }
    private var detailed: Bool { zoom >= 0.9 }
    private var close: Bool { zoom >= 1.6 }

    private func colour(_ hex: UInt32, _ factor: Double = 1, alpha: Double = 1) -> CGColor {
        CityMapTones.colour(hex, factor: factor, evening: scene.light.evening, winter: scene.light.winter, alpha: alpha)
    }

    func draw(_ context: CGContext) {
        context.setFillColor(colour(CityMapTones.ground))
        context.fill(clip)
        drawGrass(context)
        drawDecor(context)
        drawWater(context)
        for one in scene.nature where one.box.intersects(clip) { _ = picture(one.art, in: one.box, alpha: 1, context) }
        drawRoads(bridges: false, context)
        drawJunctions(context)
        drawRoads(bridges: true, context)
        drawSites(context)
        for what in scene.order {
            switch what {
            case .item(let i): if scene.items[i].box.intersects(reach) { drawItem(scene.items[i], context) }
            case .prop(let i): if scene.props[i].box.intersects(clip) { drawProp(scene.props[i], context) }
            case .person(let i): if detailed { drawPerson(scene.people[i], context) }
            }
        }
        drawMarks(context)
        drawWords(context)
    }

    private func drawMarks(_ context: CGContext) {
        let radius: CGFloat = min(max(3.2 / max(zoom, 0.05), 2.2), 16)
        let wide: CGRect = clip.insetBy(dx: -radius * 4, dy: -radius * 4)
        for item in scene.items where item.lifted && item.box.intersects(wide) {
            let hex: UInt32
            if item.shade == .mine { hex = CityMapTones.mine }
            else if item.shade == .offer { hex = CityMapTones.offer }
            else if item.free { hex = item.landOnly ? CityMapTones.plotLine : CityMapTones.freeBuilding }
            else { continue }
            let x: Double = item.x + CityMapMetrics.inset, y: Double = item.y + CityMapMetrics.inset, side: Double = item.side - 2 * CityMapMetrics.inset
            let foot: CGPoint = scene.point(x + side, y + side)
            let head = CGPoint(x: foot.x, y: foot.y - radius * 1.8)
            context.setFillColor(CityMapTones.colour(hex))
            context.beginPath()
            context.addLines(between: [foot, CGPoint(x: head.x - radius * 0.6, y: head.y + radius * 0.6), CGPoint(x: head.x + radius * 0.6, y: head.y + radius * 0.6)])
            context.closePath()
            context.fillPath()
            let disc = CGRect(x: head.x - radius, y: head.y - radius, width: radius * 2, height: radius * 2)
            context.fillEllipse(in: disc)
            context.setStrokeColor(CityMapTones.colour(CityMapTones.paper))
            context.setLineWidth(radius * 0.32)
            context.strokeEllipse(in: disc)
            context.setFillColor(CityMapTones.colour(CityMapTones.paper))
            if item.shade == .mine { context.fill(disc.insetBy(dx: radius * 0.6, dy: radius * 0.6)) }
            else { context.fillEllipse(in: disc.insetBy(dx: radius * 0.6, dy: radius * 0.6)) }
        }
    }

    private func quad(_ x: Double, _ y: Double, _ width: Double, _ depth: Double, _ z: Double = 0) -> [CGPoint] {
        [scene.point(x, y, z), scene.point(x + width, y, z), scene.point(x + width, y + depth, z), scene.point(x, y + depth, z)]
    }

    private func fill(_ points: [CGPoint], _ colour: CGColor, _ context: CGContext) {
        context.beginPath()
        context.addLines(between: points)
        context.closePath()
        context.setFillColor(colour)
        context.fillPath()
    }

    private func stroke(_ points: [CGPoint], _ colour: CGColor, width: CGFloat, dash: [CGFloat] = [], _ context: CGContext) {
        context.saveGState()
        context.beginPath()
        context.addLines(between: points)
        context.closePath()
        context.setStrokeColor(colour)
        context.setLineWidth(width)
        context.setLineDash(phase: 0, lengths: dash)
        context.strokePath()
        context.restoreGState()
    }

    private func bounds(_ points: [CGPoint]) -> CGRect {
        let xs = points.map(\.x), ys = points.map(\.y)
        return CGRect(x: xs.min() ?? 0, y: ys.min() ?? 0, width: (xs.max() ?? 0) - (xs.min() ?? 0), height: (ys.max() ?? 0) - (ys.min() ?? 0))
    }

    private func drawGrass(_ context: CGContext) {
        let step: CGFloat = 46
        let area: CGRect = clip.insetBy(dx: -step, dy: -step)
        for row in Int((area.minY / step).rounded(.down))...Int((area.maxY / step).rounded(.up)) {
            for column in Int((area.minX / step).rounded(.down))...Int((area.maxX / step).rounded(.up)) {
                let mixed: Int = CityMapMetrics.hash(column, row)
                let at = CGPoint(x: CGFloat(column) * step + CGFloat(mixed % 31), y: CGFloat(row) * step + CGFloat(mixed / 31 % 29))
                context.setFillColor(colour(CityMapTones.grass[mixed % CityMapTones.grass.count]))
                context.fillEllipse(in: CGRect(x: at.x - 26, y: at.y - 11, width: CGFloat(34 + mixed % 27), height: CGFloat(15 + mixed % 11)))
                if !detailed { continue }
                context.setStrokeColor(colour(CityMapTones.tuft))
                context.setLineWidth(0.7)
                for blade in 0..<3 {
                    let foot = CGPoint(x: at.x + CGFloat((mixed >> blade) % 23) - 8, y: at.y + CGFloat((mixed >> (blade + 3)) % 17) - 4)
                    context.strokeLineSegments(between: [foot, CGPoint(x: foot.x - 1.2, y: foot.y - 2.6), foot, CGPoint(x: foot.x + 1.2, y: foot.y - 2.6)])
                }
                if mixed % 5 == 0 {
                    context.setFillColor(colour(CityMapTones.flowers[mixed % CityMapTones.flowers.count]))
                    for petal in 0..<3 { context.fillEllipse(in: CGRect(x: at.x + CGFloat(petal * 4), y: at.y + CGFloat((mixed >> petal) % 5), width: 1.8, height: 1.8)) }
                }
            }
        }
    }

    private func drawDecor(_ context: CGContext) {
        for green in scene.decor {
            let at = green.rect
            let field: [CGPoint] = quad(at.x, at.y, at.width, at.depth)
            if !bounds(field).intersects(reach) { continue }
            if green.kind == 1 {
                context.setStrokeColor(colour(CityMapTones.path))
                context.setLineWidth(3)
                context.move(to: scene.point(at.x, at.y + at.depth * 0.3))
                context.addQuadCurve(to: scene.point(at.x + at.width, at.y + at.depth * 0.75), control: scene.point(at.x + at.width * 0.65, at.y))
                context.strokePath()
            } else {
                fill(field, colour(CityMapTones.fields[green.kind % 2 == 0 ? 1 : 3], alpha: 0.4), context)
            }
        }
    }

    private func curve(_ road: CityMapRoad, shift: CGFloat, _ context: CGContext) {
        let from: CGPoint = scene.point(road.from.x, road.from.y), to: CGPoint = scene.point(road.to.x, road.to.y)
        let bend: CGPoint = scene.point(road.bend.x, road.bend.y)
        let length: CGFloat = max(hypot(to.x - from.x, to.y - from.y), 1)
        let side = CGPoint(x: -(to.y - from.y) / length * shift, y: (to.x - from.x) / length * shift)
        context.move(to: CGPoint(x: from.x + side.x, y: from.y + side.y))
        context.addQuadCurve(to: CGPoint(x: to.x + side.x, y: to.y + side.y),
                             control: CGPoint(x: 2 * bend.x - (from.x + to.x) / 2 + side.x, y: 2 * bend.y - (from.y + to.y) / 2 + side.y))
    }

    private func pave(_ roads: [CityMapRoad], _ colour: CGColor, width: Double, shift: CGFloat = 0, dash: [CGFloat] = [], _ context: CGContext) {
        if roads.isEmpty { return }
        context.saveGState()
        context.setStrokeColor(colour)
        context.setLineWidth(CGFloat(width))
        context.setLineCap(dash.isEmpty ? .round : .butt)
        context.setLineDash(phase: 0, lengths: dash)
        for road in roads { curve(road, shift: shift, context) }
        context.strokePath()
        context.restoreGState()
    }

    private func drawRoads(bridges: Bool, _ context: CGContext) {
        let tile: Double = CityMapMetrics.unit * 1.2
        let seen: [CityMapRoad] = scene.roads.filter { (r: CityMapRoad) -> Bool in
            r.bridge == bridges && bounds([scene.point(r.from.x, r.from.y), scene.point(r.to.x, r.to.y)]).insetBy(dx: -12, dy: -12).intersects(reach)
        }
        let main: [CityMapRoad] = seen.filter(\.main)
        let minor: [CityMapRoad] = seen.filter { !$0.main }
        pave(minor, colour(bridges ? CityMapTones.bridge : CityMapTones.pavement), width: 0.56 * tile, context)
        pave(main, colour(bridges ? CityMapTones.bridge : CityMapTones.pavement), width: 0.78 * tile, context)
        pave(minor, colour(CityMapTones.road), width: 0.38 * tile, context)
        pave(main, colour(CityMapTones.road), width: 0.58 * tile, context)
        if !detailed { return }
        let edge: CGColor = colour(scene.look.yellowEdge ? CityMapTones.lineYellow : CityMapTones.lineWhite, alpha: 0.85)
        for shift in [-0.24 * tile, 0.24 * tile] { pave(main, edge, width: 0.6, shift: CGFloat(shift), context) }
        pave(main, colour(scene.look.yellowCentre ? CityMapTones.lineYellow : CityMapTones.lineWhite), width: 1, dash: [5, 4], context)
        if scene.look.cycleTracks { pave(main, colour(CityMapTones.cycle), width: 1.6, shift: CGFloat(0.32 * tile), context) }
    }

    private func disc(_ x: Double, _ y: Double, _ radius: Double, _ colour: CGColor, _ context: CGContext) {
        let at: CGPoint = scene.point(x, y)
        let wide: CGFloat = CGFloat(radius * CityMapMetrics.unit * 1.42)
        context.setFillColor(colour)
        context.fillEllipse(in: CGRect(x: at.x - wide, y: at.y - wide / 2, width: wide * 2, height: wide))
    }

    private func drawJunctions(_ context: CGContext) {
        for junction in scene.junctions {
            let at: CGPoint = scene.point(junction.x, junction.y)
            if !reach.contains(at) { continue }
            switch junction.kind {
            case .roundabout:
                disc(junction.x, junction.y, 0.62, colour(CityMapTones.pavement), context)
                disc(junction.x, junction.y, 0.54, colour(CityMapTones.road), context)
                disc(junction.x, junction.y, 0.26, colour(CityMapTones.lineWhite), context)
                disc(junction.x, junction.y, 0.22, colour(CityMapTones.ground), context)
            case .lights:
                if !detailed { continue }
                for (dx, dy) in [(-0.45, 0.0), (0.45, 0.0), (0.0, -0.45), (0.0, 0.45)] {
                    stroke([scene.point(junction.x + dx - dy * 0.3, junction.y + dy - dx * 0.3), scene.point(junction.x + dx + dy * 0.3, junction.y + dy + dx * 0.3)],
                           colour(CityMapTones.lineWhite), width: 1.2, context)
                }
                for (slot, (dx, dy)) in [(-0.4, -0.4), (0.4, -0.4), (0.4, 0.4), (-0.4, 0.4)].enumerated() {
                    let foot: CGPoint = scene.point(junction.x + dx, junction.y + dy)
                    context.setFillColor(colour(CityMapTones.ink))
                    context.fill(CGRect(x: foot.x - 0.6, y: foot.y - 11, width: 1.2, height: 11))
                    context.fill(CGRect(x: foot.x - 2, y: foot.y - 16, width: 4, height: 7))
                    context.setFillColor(colour(slot % 2 == 0 ? CityMapTones.stop : CityMapTones.go))
                    context.fillEllipse(in: CGRect(x: foot.x - 1.2, y: foot.y - (slot % 2 == 0 ? 15.2 : 12), width: 2.4, height: 2.4))
                }
            case .priority:
                continue
            }
        }
    }

    private func drawWater(_ context: CGContext) {
        let far: Double = 140
        var shore: [CGPoint] = scene.northBank.map { scene.point(min(Double($0.x), scene.seaFrom), Double($0.y)) }
        shore += scene.southBank.reversed().map { scene.point(min(Double($0.x), scene.seaFrom), Double($0.y)) }
        stroke(shore, colour(CityMapTones.path), width: 7, context)
        fill(shore, colour(CityMapTones.water), context)
        if scene.coast {
            fill(quad(scene.seaFrom - 0.4, -far, 0.4, 2 * far), colour(CityMapTones.path), context)
            fill(quad(scene.seaFrom, -far, far, 2 * far), colour(CityMapTones.water), context)
        }
    }

    private func drawSites(_ context: CGContext) {
        for site in scene.sites {
            let ground: [CGPoint] = quad(site.x, site.y, site.width, site.depth)
            if !bounds(ground).intersects(reach) { continue }
            fill(ground, colour(CityMapTones.block, alpha: 0.85), context)
            stroke(ground, colour(CityMapTones.site), width: 2.5, dash: [8, 5], context)
            if detailed {
                word(site.name, at: scene.point(site.x + site.width / 2, site.y + site.depth / 2), size: 11, context)
            }
        }
    }

    private func picture(_ art: ArtShape, in box: CGRect, alpha: CGFloat, _ context: CGContext) -> Bool {
        let pixels = Int((max(box.width, box.height) * max(zoom, 0.1) * density).rounded(.up))
        guard let image = SpriteShelf.shared.image(art, pixels: pixels) else { return false }
        context.saveGState()
        context.setAlpha(alpha)
        context.interpolationQuality = .medium
        context.translateBy(x: box.minX, y: box.maxY)
        context.scaleBy(x: 1, y: -1)
        context.draw(image, in: CGRect(x: 0, y: 0, width: box.width, height: box.height))
        context.restoreGState()
        return true
    }

    private func drawProp(_ prop: CityMapProp, _ context: CGContext) {
        if !detailed && prop.box.width < 12 { return }
        let at: CGPoint = scene.point(prop.x, prop.y)
        context.setFillColor(colour(CityMapTones.ink, alpha: 0.16))
        context.fillEllipse(in: CGRect(x: at.x - prop.box.width * 0.3, y: at.y - prop.box.width * 0.18, width: prop.box.width * 0.7, height: prop.box.width * 0.26))
        _ = picture(prop.art, in: prop.box, alpha: 1, context)
    }

    private func drawPerson(_ person: CityMapPerson, _ context: CGContext) {
        let at: CGPoint = scene.point(person.x, person.y)
        if !reach.contains(at) { return }
        context.setFillColor(colour(CityMapTones.coats[person.coat % CityMapTones.coats.count]))
        context.fill(CGRect(x: at.x - 1, y: at.y - 5, width: 2, height: 4))
        context.fillEllipse(in: CGRect(x: at.x - 1.1, y: at.y - 7.2, width: 2.2, height: 2.2))
    }

    private func shadow(x: Double, y: Double, side: Double, height: Double, _ context: CGContext) {
        let reachOut: Double = min(0.55, 0.12 + height * 0.1)
        fill([scene.point(x, y + side), scene.point(x + side, y + side), scene.point(x + side + reachOut, y + side),
              scene.point(x + side + reachOut, y), scene.point(x + side, y)], colour(CityMapTones.ink, alpha: 0.2), context)
    }

    private func wall(_ item: CityMapItem) -> UInt32 {
        let walls: [UInt32] = CityMapTones.walls[min(item.area.rawValue, CityMapTones.walls.count - 1)]
        return walls[abs(item.tone) % walls.count]
    }

    private func body(_ item: CityMapItem) -> UInt32 {
        if item.shade == .mine { return CityMapTones.mine }
        if !item.lifted { return CityMapTones.flat }
        if scene.filtering && item.free { return item.landOnly ? CityMapTones.freePlot : CityMapTones.freeBuilding }
        return wall(item)
    }

    private func drawItem(_ item: CityMapItem, _ context: CGContext) {
        let inset: Double = CityMapMetrics.inset
        let x: Double = item.x + inset, y: Double = item.y + inset, side: Double = item.side - 2 * inset
        if item.art == nil && item.landOnly && item.shade != .mine && item.shade != .taken {
            plot(item, x: x, y: y, side: side, context)
            return
        }
        if let art = item.art, standing(item, art: art, x: x, y: y, side: side, context) { return }
        let base: UInt32 = body(item)
        let height: Double = item.height
        let left: [CGPoint] = [scene.point(x, y + side, 0), scene.point(x + side, y + side, 0), scene.point(x + side, y + side, height), scene.point(x, y + side, height)]
        let right: [CGPoint] = [scene.point(x + side, y + side, 0), scene.point(x + side, y, 0), scene.point(x + side, y, height), scene.point(x + side, y + side, height)]
        fill(left, colour(base, 0.86), context)
        fill(right, colour(base, 0.7), context)
        if detailed && item.lifted && !item.landOnly { windows(item, x: x, y: y, side: side, context) }
        let roof: [CGPoint] = quad(x, y, side, side, height)
        if scene.light.winter { fill(roof, CityMapTones.colour(CityMapTones.paper, evening: scene.light.evening), context) }
        else if item.shade == .house && item.lifted { fill(roof, colour(CityMapTones.roofs[abs(item.tone) % CityMapTones.roofs.count]), context) }
        else { fill(roof, colour(base, 1.06), context) }
        if item.shade == .mine { flag(at: scene.point(x + side / 2, y + side / 2, height), context) }
    }

    private func standing(_ item: CityMapItem, art: ArtShape, x: Double, y: Double, side: Double, _ context: CGContext) -> Bool {
        let ground: [CGPoint] = quad(x, y, side, side)
        fill(ground, colour(art.name.contains("|farm") ? CityMapTones.fields[0] : CityMapTones.paving), context)
        if item.shade == .mine || item.shade == .offer || item.free {
            let hex: UInt32 = item.shade == .mine ? CityMapTones.mine : item.shade == .offer ? CityMapTones.offer : CityMapTones.freeBuilding
            stroke(ground, CityMapTones.colour(hex), width: max(1.2, 1.4 / max(zoom, 0.05)), context)
        }
        shadow(x: x, y: y, side: side, height: item.height, context)
        let spare: Double = max(side - art.width * art.scale / (2 * CityMapMetrics.unit), 0) / 2
        let anchor: CGPoint = scene.point(x + side - spare, y + side - spare)
        guard picture(art, in: CityMapScene.frame(art, anchoredAt: anchor), alpha: item.faded ? 0.45 : 1, context) else { return false }
        if item.shade == .mine { flag(at: scene.point(x + side / 2, y + side / 2, item.height), context) }
        if let sign = item.sign, detailed, !item.faded { word(String(sign.prefix(18)), at: scene.point(x + side * 0.75, y + side, 0.28), size: 7, context) }
        return true
    }

    private func post(at: CGPoint, _ context: CGContext) {
        let index = BuildingArtIndex.bundled
        guard let sprite = index.sprite("prop.sale") else {
            sign(at: at, context)
            return
        }
        let art: ArtShape = index.shape(sprite)
        if !picture(art, in: CityMapScene.frame(art, anchoredAt: at), alpha: 1, context) { sign(at: at, context) }
    }

    private func plot(_ item: CityMapItem, x: Double, y: Double, side: Double, _ context: CGContext) {
        let ground: [CGPoint] = quad(x, y, side, side)
        fill(ground, colour(item.lifted ? CityMapTones.plot : CityMapTones.flat), context)
        stroke(quad(x + 0.05, y + 0.05, side - 0.1, side - 0.1), colour(item.lifted ? CityMapTones.plotLine : CityMapTones.flatLine), width: item.lifted ? 2 : 1.4, context)
        if item.lifted && item.free && close { post(at: scene.point(x + side / 2, y + side * 0.6), context) }
    }

    private func windows(_ item: CityMapItem, x: Double, y: Double, side: Double, _ context: CGContext) {
        let rows: Int = min(item.floors, 12)
        let each: Double = item.height / Double(rows)
        let lit: Bool = scene.light.evening && (item.tone % 3 != 0)
        context.setFillColor(lit ? CityMapTones.colour(CityMapTones.lit) : colour(scene.light.evening ? CityMapTones.dark : CityMapTones.window))
        context.beginPath()
        for floor in 0..<rows {
            let low: Double = each * (Double(floor) + 0.3), high: Double = each * (Double(floor) + 0.72)
            for bay in 0..<2 {
                let from: Double = side * (Double(bay) + 0.25) / 2, to: Double = side * (Double(bay) + 0.75) / 2
                context.addLines(between: [scene.point(x + from, y + side, low), scene.point(x + to, y + side, low), scene.point(x + to, y + side, high), scene.point(x + from, y + side, high)])
                context.closePath()
                context.addLines(between: [scene.point(x + side, y + from, low), scene.point(x + side, y + to, low), scene.point(x + side, y + to, high), scene.point(x + side, y + from, high)])
                context.closePath()
            }
        }
        context.fillPath()
    }

    private func sign(at: CGPoint, _ context: CGContext) {
        context.setFillColor(CityMapTones.colour(CityMapTones.ink))
        context.fill(CGRect(x: at.x - 1, y: at.y - 16, width: 2, height: 16))
        let board = CGRect(x: at.x - 8, y: at.y - 24, width: 16, height: 10)
        context.setFillColor(CityMapTones.colour(CityMapTones.paper))
        context.fill(board)
        context.setStrokeColor(CityMapTones.colour(CityMapTones.sign))
        context.setLineWidth(2)
        context.stroke(board)
    }

    private func flag(at: CGPoint, _ context: CGContext) {
        context.setFillColor(CityMapTones.colour(CityMapTones.ink))
        context.fill(CGRect(x: at.x - 1, y: at.y - 18, width: 2, height: 18))
        fill([CGPoint(x: at.x + 1, y: at.y - 18), CGPoint(x: at.x + 13, y: at.y - 14), CGPoint(x: at.x + 1, y: at.y - 10)], CityMapTones.colour(CityMapTones.mine), context)
    }

    private func drawWords(_ context: CGContext) {
        if zoom < 1 {
            for label in scene.labels where reach.contains(label.at) { word(label.name, at: label.at, size: 13 / max(zoom, 0.35), context) }
        }
        guard zoom >= 2 else { return }
        for item in scene.items where !item.label.isEmpty && item.box.intersects(reach) {
            word(item.label, at: scene.point(item.x + item.side / 2, item.y + item.side / 2, item.height + 0.05), size: 6.5, context)
        }
    }

    private func word(_ text: String, at: CGPoint, size: CGFloat, _ context: CGContext) {
        let attributes: [NSAttributedString.Key: Any] = [.font: CityMapType.font(size: size, weight: 800),
                                                         .foregroundColor: UIColor(cgColor: CityMapTones.colour(CityMapTones.ink))]
        let string = NSAttributedString(string: text, attributes: attributes)
        let extent: CGSize = string.size()
        let box = CGRect(x: at.x - extent.width / 2 - size * 0.35, y: at.y - extent.height / 2, width: extent.width + size * 0.7, height: extent.height)
        context.setFillColor(CityMapTones.colour(CityMapTones.paper, alpha: 0.92))
        context.addPath(CGPath(roundedRect: box, cornerWidth: size * 0.3, cornerHeight: size * 0.3, transform: nil))
        context.fillPath()
        UIGraphicsPushContext(context)
        string.draw(at: CGPoint(x: at.x - extent.width / 2, y: at.y - extent.height / 2))
        UIGraphicsPopContext()
    }
}
