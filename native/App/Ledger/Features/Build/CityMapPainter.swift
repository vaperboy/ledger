import CoreGraphics
import UIKit

struct CityMapPainter {
    var scene: CityMapScene
    var zoom: CGFloat
    var clip: CGRect

    private var reach: CGRect { clip.insetBy(dx: -90, dy: -90) }
    private var detailed: Bool { zoom >= 0.9 }
    private var close: Bool { zoom >= 1.6 }

    private func colour(_ hex: UInt32, _ factor: Double = 1, alpha: Double = 1) -> CGColor {
        CityMapTones.colour(hex, factor: factor, evening: scene.light.evening, winter: scene.light.winter, alpha: alpha)
    }

    func draw(_ context: CGContext) {
        context.setFillColor(colour(CityMapTones.ground))
        context.fill(clip)
        drawDecor(context)
        drawStreets(context)
        drawWater(context)
        drawSites(context)
        for item in scene.items where item.box.intersects(reach) { drawItem(item, context) }
        drawWords(context)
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

    private var pitch: Double { 2 + CityMapMetrics.street }

    private func rowY(_ cell: Int) -> Double { Double(cell) * pitch + (cell >= CityMapMetrics.riverRow ? CityMapMetrics.river : 0) }

    private func drawDecor(_ context: CGContext) {
        for green in scene.decor {
            let x: Double = Double(green.cellX) * pitch, y: Double = rowY(green.cellY)
            let field: [CGPoint] = quad(x, y, 2, 2)
            if !bounds(field).intersects(reach) { continue }
            fill(field, colour(CityMapTones.fields[green.kind % CityMapTones.fields.count]), context)
            if green.kind == 3 && detailed {
                for i in 0..<4 { tree(x + 0.4 + Double(i % 2), y + 0.4 + Double(i / 2), size: 1.2, context) }
            }
        }
    }

    private func drawStreets(_ context: CGContext) {
        let half: Double = CityMapMetrics.street / 2
        for cell in scene.cells {
            let x: Double = Double(cell.x) * pitch, y: Double = rowY(cell.y)
            let lane: [CGPoint] = quad(x - half, y - half, 2 + CityMapMetrics.street, 2 + CityMapMetrics.street)
            if bounds(lane).intersects(reach) { fill(lane, colour(CityMapTones.road), context) }
        }
        for cell in scene.cells {
            let x: Double = Double(cell.x) * pitch, y: Double = rowY(cell.y)
            let pavement: [CGPoint] = quad(x, y, 2, 2)
            if bounds(pavement).intersects(reach) { fill(pavement, colour(CityMapTones.block), context) }
        }
    }

    private func drawWater(_ context: CGContext) {
        let bank: Double = CityMapMetrics.riverStart
        let far: Double = 140
        fill(quad(-far, bank, far + scene.seaFrom, CityMapMetrics.river), colour(CityMapTones.water), context)
        fill(quad(scene.seaFrom, -far, far, 2 * far), colour(CityMapTones.water), context)
        for bridge in stride(from: -30.0, to: scene.seaFrom - 2, by: pitch * 3) {
            let deck: [CGPoint] = quad(bridge - CityMapMetrics.street, bank - 0.05, CityMapMetrics.street, CityMapMetrics.river + 0.1, 0.12)
            if bounds(deck).intersects(reach) { fill(deck, colour(CityMapTones.bridge), context) }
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

    private func tree(_ x: Double, _ y: Double, size: Double, _ context: CGContext) {
        let at: CGPoint = scene.point(x, y)
        let a: CGFloat = CGFloat(CityMapMetrics.unit * size) * 0.34
        context.setFillColor(colour(CityMapTones.tree))
        context.fillEllipse(in: CGRect(x: at.x - a, y: at.y - a * 2.2, width: a * 2, height: a * 2))
        context.setFillColor(colour(CityMapTones.treeTop))
        context.fillEllipse(in: CGRect(x: at.x - a * 0.8, y: at.y - a * 2.3, width: a * 1.2, height: a * 1.2))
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
        let x: Double = item.x + inset, y: Double = item.y + inset, side: Double = 1 - 2 * inset
        if item.landOnly && item.shade != .mine && item.shade != .taken {
            plot(item, x: x, y: y, side: side, context)
            return
        }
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
        if item.shade == .offer && item.lifted { dot(at: scene.point(item.x + 0.5, item.y + 0.5, height + 0.3), CityMapTones.offer, context) }
        if item.shade == .mine { flag(at: scene.point(item.x + 0.5, item.y + 0.5, height), context) }
        if scene.filtering && item.lifted && item.free && !item.landOnly { sign(at: scene.point(item.x + 0.5, item.y + 0.5, height), context) }
    }

    private func plot(_ item: CityMapItem, x: Double, y: Double, side: Double, _ context: CGContext) {
        let ground: [CGPoint] = quad(x, y, side, side)
        fill(ground, colour(item.lifted ? (scene.filtering ? CityMapTones.freePlot : CityMapTones.plot) : CityMapTones.flat), context)
        stroke(quad(x + 0.07, y + 0.07, side - 0.14, side - 0.14), colour(item.lifted ? CityMapTones.plotLine : CityMapTones.flatLine), width: 1.4, dash: [5, 3], context)
        if item.lifted && item.free && (scene.filtering || close) { sign(at: scene.point(item.x + 0.5, item.y + 0.5), context) }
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

    private func dot(at: CGPoint, _ hex: UInt32, _ context: CGContext) {
        let box = CGRect(x: at.x - 5, y: at.y - 5, width: 10, height: 10)
        context.setFillColor(CityMapTones.colour(hex))
        context.fillEllipse(in: box)
        context.setStrokeColor(CityMapTones.colour(CityMapTones.paper))
        context.setLineWidth(2)
        context.strokeEllipse(in: box)
    }

    private func drawWords(_ context: CGContext) {
        if zoom < 1 {
            for label in scene.labels where reach.contains(label.at) { word(label.name, at: label.at, size: 13 / max(zoom, 0.35), context) }
        }
        guard zoom >= 2 else { return }
        for item in scene.items where !item.label.isEmpty && item.box.intersects(reach) {
            word(item.label, at: scene.point(item.x + 0.5, item.y + 0.5, item.height + 0.05), size: 6.5, context)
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
