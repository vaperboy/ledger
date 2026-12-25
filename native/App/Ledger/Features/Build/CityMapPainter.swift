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

    static let washRadius: CGFloat = 80
    static func nameReach(_ clip: CGRect) -> CGRect { clip.insetBy(dx: -200, dy: -40) }

    private func colour(_ hex: UInt32, _ factor: Double = 1, alpha: Double = 1) -> CGColor {
        CityMapTones.colour(hex, factor: factor, evening: scene.light.evening, winter: scene.light.winter, alpha: alpha)
    }

    func draw(_ context: CGContext) {
        context.setFillColor(colour(CityMapTones.ground))
        context.fill(clip)
        if !textured(scene.light.winter ? .snow : .grass, context, clipping: { (c: CGContext) -> Void in c.addRect(clip) }) { drawGrass(context) }
        let wild = scene.terrain.countryside(in: clip, zoom: Double(zoom))
        lay(wild.patches, context)
        lay(scene.ground, context)
        drawHeat(context)
        lay(scene.waterways, context)
        lay(scene.terrain.ripples(in: clip, zoom: Double(zoom)), context)
        for one in wild.props { _ = picture(one.art, in: one.box, alpha: 1, context) }
        drawRoads(bridges: false, context)
        drawJunctions(context)
        drawRoads(bridges: true, context)
        drawCars(context)
        drawSites(context)
        for what in scene.order {
            switch what {
            case .item(let i): if scene.items[i].box.intersects(reach) { drawItem(scene.items[i], context) }
            case .prop(let i): if zoom >= 0.2 && scene.props[i].box.intersects(clip) { drawProp(scene.props[i], context) }
            case .person(let i): if detailed { drawPerson(scene.people[i], context) }
            }
        }
        drawVerdicts(context)
        drawMarks(context)
        drawWords(context)
        drawPins(context)
    }

    private func drawMarks(_ context: CGContext) {
        if zoom >= 0.55 { return }
        let radius: CGFloat = min(max(1 / max(zoom, 0.02), 1.6), 22)
        let wide: CGRect = clip.insetBy(dx: -radius * 2, dy: -radius * 2)
        for item in scene.items where item.lifted && item.box.intersects(wide) {
            let hex: UInt32
            let size: CGFloat
            if item.shade == .mine { hex = CityMapTones.mine; size = radius * 2.2 }
            else if item.shade == .offer { hex = CityMapTones.offer; size = radius * 1.5 }
            else if item.free && !item.landOnly { hex = CityMapTones.freeBuilding; size = radius * 0.75 }
            else { continue }
            let at: CGPoint = scene.point(item.x + item.side / 2, item.y + item.side - CityMapMetrics.inset)
            let disc = CGRect(x: at.x - size, y: at.y - size, width: size * 2, height: size * 2)
            context.setFillColor(CityMapTones.colour(CityMapTones.paper))
            context.fillEllipse(in: disc)
            context.setFillColor(CityMapTones.colour(hex))
            context.fillEllipse(in: disc.insetBy(dx: size * 0.3, dy: size * 0.3))
        }
    }

    private func quad(_ x: Double, _ y: Double, _ width: Double, _ depth: Double, _ z: Double = 0) -> [CGPoint] {
        [scene.point(x, y, z), scene.point(x + width, y, z), scene.point(x + width, y + depth, z), scene.point(x, y + depth, z)]
    }

    private func yard(_ item: CityMapItem, _ x: Double, _ y: Double, _ width: Double, _ depth: Double) -> [CGPoint] {
        [(x, y), (x + width, y), (x + width, y + depth), (x, y + depth)].map { (at: (Double, Double)) -> CGPoint in
            let turned = CityMapScene.turn(item, at.0, at.1)
            return scene.point(turned.x, turned.y)
        }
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

    private func lay(_ patches: [CityMapPatch], _ context: CGContext) {
        for patch in patches where patch.box.intersects(clip) && patch.points.count > 1 {
            if let texture = CityGroundTexture.of(tone: patch.tone), !(scene.light.winter && texture == .farmField) {
                let drawn: Bool = textured(texture, alpha: CGFloat(patch.alpha), context) { (c: CGContext) -> Void in
                    c.addLines(between: patch.points)
                    if patch.width > 0 {
                        c.setLineWidth(CGFloat(patch.width))
                        c.setLineCap(.round)
                        c.setLineJoin(.round)
                        c.replacePathWithStrokedPath()
                    } else {
                        c.closePath()
                    }
                }
                if drawn { continue }
            }
            context.beginPath()
            context.addLines(between: patch.points)
            if patch.width > 0 {
                context.setStrokeColor(colour(patch.tone, alpha: patch.alpha))
                context.setLineWidth(CGFloat(patch.width))
                context.setLineCap(.round)
                context.setLineJoin(.round)
                context.strokePath()
            } else {
                context.closePath()
                context.setFillColor(colour(patch.tone, alpha: patch.alpha))
                context.fillPath()
            }
        }
    }

    private func drawGrass(_ context: CGContext) {
        for (step, strength, salt) in [(CGFloat(330), 0.5, 11), (CGFloat(120), 0.34, 29)] {
            let area: CGRect = clip.insetBy(dx: -step, dy: -step)
            for row in Int((area.minY / step).rounded(.down))...Int((area.maxY / step).rounded(.up)) {
                for column in Int((area.minX / step).rounded(.down))...Int((area.maxX / step).rounded(.up)) {
                    let mixed: Int = CityMapMetrics.hash(column &+ salt, row &+ salt &* 3)
                    let tone: UInt32 = CityLandTones.meadow[mixed % CityLandTones.meadow.count]
                    let at = CGPoint(x: CGFloat(column) * step + CGFloat(mixed % Int(step)), y: CGFloat(row) * step + CGFloat(mixed / 331 % Int(step)))
                    blot(at, radius: step * (0.6 + CGFloat(mixed % 7) / 12), colour(tone, alpha: strength), context)
                }
            }
        }
        if !detailed { return }
        let step: CGFloat = 38
        context.setStrokeColor(colour(CityMapTones.tuft, alpha: 0.7))
        context.setLineWidth(0.7)
        for row in Int((clip.minY / step).rounded(.down))...Int((clip.maxY / step).rounded(.up)) {
            for column in Int((clip.minX / step).rounded(.down))...Int((clip.maxX / step).rounded(.up)) {
                let mixed: Int = CityMapMetrics.hash(column, row)
                let at = CGPoint(x: CGFloat(column) * step + CGFloat(mixed % 31), y: CGFloat(row) * step + CGFloat(mixed / 31 % 29))
                for blade in 0..<3 {
                    let foot = CGPoint(x: at.x + CGFloat((mixed >> blade) % 23) - 8, y: at.y + CGFloat((mixed >> (blade + 3)) % 17) - 4)
                    context.strokeLineSegments(between: [foot, CGPoint(x: foot.x - 1.2, y: foot.y - 2.6), foot, CGPoint(x: foot.x + 1.2, y: foot.y - 2.6)])
                }
            }
        }
    }

    private func blot(_ at: CGPoint, radius: CGFloat, _ tone: CGColor, _ context: CGContext) {
        guard let clear = tone.copy(alpha: 0),
              let shade = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [tone, clear] as CFArray, locations: [0, 1]) else { return }
        context.saveGState()
        context.translateBy(x: at.x, y: at.y)
        context.scaleBy(x: 1, y: 0.5)
        context.drawRadialGradient(shade, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: radius, options: [])
        context.restoreGState()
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

    private func surface(_ roads: [CityMapRoad], _ texture: CityGroundTexture, _ tone: UInt32, width: Double, _ context: CGContext) {
        if roads.isEmpty { return }
        let drawn: Bool = textured(texture, context) { (c: CGContext) -> Void in
            for road in roads { curve(road, shift: 0, c) }
            c.setLineWidth(CGFloat(width))
            c.setLineCap(.round)
            c.replacePathWithStrokedPath()
        }
        if !drawn { pave(roads, colour(tone), width: width, context) }
    }

    private func drawRoads(bridges: Bool, _ context: CGContext) {
        let tile: Double = CityMapMetrics.unit * 1.2
        let seen: [CityMapRoad] = scene.roads.filter { (r: CityMapRoad) -> Bool in
            r.bridge == bridges && bounds([scene.point(r.from.x, r.from.y), scene.point(r.to.x, r.to.y)]).insetBy(dx: -12, dy: -12).intersects(reach)
        }
        let main: [CityMapRoad] = seen.filter(\.main)
        let minor: [CityMapRoad] = seen.filter { !$0.main }
        if bridges {
            pave(minor, colour(CityMapTones.bridge), width: 0.56 * tile, context)
            pave(main, colour(CityMapTones.bridge), width: 0.78 * tile, context)
        } else {
            surface(minor, .pavement, CityMapTones.pavement, width: 0.56 * tile, context)
            surface(main, .pavement, CityMapTones.pavement, width: 0.78 * tile, context)
        }
        surface(minor, .asphalt, CityMapTones.road, width: 0.38 * tile, context)
        surface(main, .asphalt, CityMapTones.road, width: 0.58 * tile, context)
        if !detailed { return }
        let edge: CGColor = colour(scene.look.yellowEdge ? CityMapTones.lineYellow : CityMapTones.lineWhite, alpha: 0.85)
        for shift in [-0.24 * tile, 0.24 * tile] { pave(main, edge, width: 0.6, shift: CGFloat(shift), context) }
        pave(main, colour(scene.look.yellowCentre ? CityMapTones.lineYellow : CityMapTones.lineWhite), width: 1, dash: [5, 4], context)
        if scene.look.cycleTracks { pave(main, colour(CityMapTones.cycle), width: 1.6, shift: CGFloat(0.32 * tile), context) }
    }

    private func drawCars(_ context: CGContext) {
        if !detailed { return }
        for road in scene.roads {
            let mixed: Int = CityMapMetrics.hash(Int(road.from.x * 97), Int(road.from.y * 89) &+ Int(road.to.x * 13))
            if mixed % (road.main ? 3 : 9) != 0 { continue }
            let t: Double = 0.25 + Double(mixed / 11 % 50) / 100, s: Double = 1 - t
            let bendX: Double = 2 * road.bend.x - (road.from.x + road.to.x) / 2, bendY: Double = 2 * road.bend.y - (road.from.y + road.to.y) / 2
            let x: Double = s * s * road.from.x + 2 * s * t * bendX + t * t * road.to.x
            let y: Double = s * s * road.from.y + 2 * s * t * bendY + t * t * road.to.y
            if !reach.contains(scene.point(x, y)) { continue }
            var dx: Double = road.to.x - road.from.x, dy: Double = road.to.y - road.from.y
            let length: Double = max((dx * dx + dy * dy).squareRoot(), 0.001)
            dx /= length
            dy /= length
            let lane: Double = (mixed / 7 % 2 == 0) == (scene.look.keepsLeft) ? -0.11 : 0.11
            let cx: Double = x - dy * lane, cy: Double = y + dx * lane
            func corner(_ along: Double, _ across: Double, _ z: Double) -> CGPoint {
                scene.point(cx + dx * along - dy * across, cy + dy * along + dx * across, z)
            }
            func slab(_ long: Double, _ wide: Double, _ z: Double) -> [CGPoint] {
                [corner(-long, -wide, z), corner(long, -wide, z), corner(long, wide, z), corner(-long, wide, z)]
            }
            let paint: UInt32 = CityMapTones.coats[mixed / 17 % CityMapTones.coats.count]
            fill(slab(0.22, 0.1, 0.02), colour(CityMapTones.ink, alpha: 0.25), context)
            fill(slab(0.2, 0.09, 0.09), colour(paint), context)
            fill(slab(0.09, 0.075, 0.15), colour(paint, 0.72), context)
        }
    }

    private func disc(_ x: Double, _ y: Double, _ radius: Double, _ tone: UInt32, _ texture: CityGroundTexture?, _ context: CGContext) {
        let at: CGPoint = scene.point(x, y)
        let wide: CGFloat = CGFloat(radius * CityMapMetrics.unit * 1.42)
        let box = CGRect(x: at.x - wide, y: at.y - wide / 2, width: wide * 2, height: wide)
        if let texture, textured(texture, context, clipping: { (c: CGContext) -> Void in c.addEllipse(in: box) }) { return }
        context.setFillColor(colour(tone))
        context.fillEllipse(in: box)
    }

    private func drawJunctions(_ context: CGContext) {
        for junction in scene.junctions {
            let at: CGPoint = scene.point(junction.x, junction.y)
            if !reach.contains(at) { continue }
            switch junction.kind {
            case .roundabout:
                disc(junction.x, junction.y, 0.62, CityMapTones.pavement, .pavement, context)
                disc(junction.x, junction.y, 0.54, CityMapTones.road, .asphalt, context)
                disc(junction.x, junction.y, 0.26, CityMapTones.lineWhite, nil, context)
                disc(junction.x, junction.y, 0.22, CityMapTones.ground, scene.light.winter ? .snow : .grass, context)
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

    private func drawSites(_ context: CGContext) {
        for site in scene.sites {
            let ground: [CGPoint] = quad(site.x, site.y, site.width, site.depth)
            if !bounds(ground).intersects(reach) { continue }
            fill(ground, colour(CityMapTones.block, alpha: 0.85), context)
            stroke(ground, colour(CityMapTones.site), width: 2.5, dash: [8, 5], context)
            if let art = site.art {
                let box: CGRect = CityMapScene.frame(art, anchoredAt: scene.point(site.x + site.width, site.y + site.depth))
                _ = picture(art, in: box, alpha: site.opened ? 1 : 0.7, context)
            }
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

    private func shadow(x: Double, y: Double, wide: Double, deep: Double, height: Double, _ context: CGContext) {
        let reachOut: Double = min(0.55, 0.12 + height * 0.1)
        fill([scene.point(x, y + deep), scene.point(x + wide, y + deep), scene.point(x + wide + reachOut, y + deep),
              scene.point(x + wide + reachOut, y), scene.point(x + wide, y)], colour(CityMapTones.ink, alpha: 0.2), context)
    }

    private func wall(_ item: CityMapItem) -> UInt32 {
        let walls: [UInt32] = CityMapTones.walls[min(item.area.rawValue, CityMapTones.walls.count - 1)]
        return walls[abs(item.tone) % walls.count]
    }

    private func body(_ item: CityMapItem) -> UInt32 {
        if item.shade == .mine { return CityMapTones.mine }
        if !item.lifted { return CityMapTones.flat }
        if scene.filtering && item.free { return item.landOnly ? CityMapTones.plotLine : CityMapTones.freeBuilding }
        return wall(item)
    }

    private func drawItem(_ item: CityMapItem, _ context: CGContext) {
        let inset: Double = CityMapMetrics.inset
        let x: Double = item.x + inset, y: Double = item.y + inset, side: Double = item.side - 2 * inset
        if item.landOnly && item.shade != .mine && item.shade != .taken {
            plot(item, context)
            return
        }
        if scene.bare && item.shade != .mine { return }
        if zoom >= 0.2, let art = item.art, standing(item, art: art, x: x, y: y, side: side, context) { return }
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
        let ground: [CGPoint] = scene.lot(item)
        let farm: Bool = art.name.contains("|farm")
        let spare: Double = max(side - art.width * art.scale / (2 * CityMapMetrics.unit), 0) / 2
        let front: (x: Double, y: Double) = (x + side - spare, y + side - spare)
        let wide: Double = art.anchorX * art.scale / CityMapMetrics.unit
        let deep: Double = (art.width - art.anchorX) * art.scale / CityMapMetrics.unit
        if farm {
            if !textured(scene.light.winter ? .snow : .farmField, points: ground, context) { fill(ground, colour(CityLandTones.gravel, alpha: 0.55), context) }
        } else {
            if side - max(wide, deep) > 0.25 { fill(ground, colour(CityLandTones.lawn, alpha: 0.7), context) }
            fill(quad(front.x - wide - 0.05, front.y - deep - 0.05, wide + 0.1, deep + 0.1), colour(CityMapTones.paving), context)
            if spare > 0.15 { fill(quad(front.x - wide * 0.6, front.y, wide * 0.2, spare + 0.05), colour(CityMapTones.paving), context) }
        }
        if item.shade == .mine || item.shade == .offer || item.free && scene.filtering && item.lifted {
            let hex: UInt32 = item.shade == .mine ? CityMapTones.mine : item.shade == .offer ? CityMapTones.offer : CityMapTones.freeBuilding
            glow(ground, hex, context)
        }
        if !item.faded && !farm { shadow(x: front.x - wide, y: front.y - deep, wide: wide, deep: deep, height: item.height, context) }
        let anchor: CGPoint = scene.point(front.x, front.y)
        guard picture(art, in: CityMapScene.frame(art, anchoredAt: anchor), alpha: item.faded ? 0.45 : 1, context) else { return false }
        if item.shade == .mine { flag(at: scene.point(x + side / 2, y + side / 2, item.height), context) }
        else if scene.filtering && item.free && item.lifted && detailed { tag(at: scene.point(x + side * 0.5, y + side), CityMapTones.freeBuilding, context) }
        if let sign = item.sign, detailed, !item.faded { word(String(sign.prefix(18)), at: scene.point(x + side * 0.75, y + side, 0.28), size: 7, context) }
        return true
    }

    private func glow(_ ground: [CGPoint], _ hex: UInt32, _ context: CGContext) {
        let wide: CGFloat = max(2.4, 2.4 / max(zoom, 0.05))
        for (share, alpha) in [(CGFloat(3.6), 0.22), (CGFloat(2.2), 0.35), (CGFloat(1), 1.0)] {
            stroke(ground, CityMapTones.colour(hex, alpha: alpha), width: wide * share, context)
        }
    }

    private func tag(at: CGPoint, _ hex: UInt32, _ context: CGContext) {
        context.setFillColor(CityMapTones.colour(CityMapTones.paper))
        context.fillEllipse(in: CGRect(x: at.x - 3, y: at.y - 3, width: 6, height: 6))
        context.setFillColor(CityMapTones.colour(hex))
        context.fillEllipse(in: CGRect(x: at.x - 1.9, y: at.y - 1.9, width: 3.8, height: 3.8))
    }

    private func plot(_ item: CityMapItem, _ context: CGContext) {
        let ground: [CGPoint] = scene.lot(item)
        if !item.lifted {
            stroke(ground, colour(CityMapTones.flatLine), width: 1.2, context)
            return
        }
        let meadow: Bool = item.lawn == "lawn.meadow"
        if !textured(scene.light.winter ? .snow : meadow ? .grass : .lawnPlot, points: ground, context) {
            if meadow { fill(ground, colour(CityLandTones.meadow[0]), context) } else { stripes(item, ground, context) }
        }
        if item.lawn == "lawn.flowering" && detailed { flowers(item, context) }
        if scene.filtering && item.free { glow(ground, item.shade == .offer ? CityMapTones.offer : CityMapTones.plotLine, context) }
        else {
            let edge: CGColor = colour(item.shade == .offer ? CityMapTones.offer : CityMapTones.paper)
            let wide: CGFloat = max(3, 1.5 / max(zoom, 0.03))
            if let soft = edge.copy(alpha: 0.4) { stroke(ground, soft, width: wide * 2.6, context) }
            stroke(ground, edge, width: wide, context)
        }
        if detailed { for prop in item.dressing { _ = picture(prop.art, in: prop.box, alpha: 1, context) } }
    }

    private func flowers(_ item: CityMapItem, _ context: CGContext) {
        for turn in 0..<14 {
            let mixed: Int = CityMapMetrics.hash(turn, Int(item.x * 31) &+ Int(item.y * 57))
            let at: CGPoint = scene.point(item.x + item.side * (0.2 + 0.6 * Double(mixed % 100) / 100), item.y + item.side * (0.2 + 0.6 * Double(mixed / 100 % 100) / 100))
            context.setFillColor(colour(CityLandTones.flower[turn % CityLandTones.flower.count]))
            context.fillEllipse(in: CGRect(x: at.x - 1.6, y: at.y - 0.8, width: 3.2, height: 1.6))
        }
    }

    private func stripes(_ item: CityMapItem, _ ground: [CGPoint], _ context: CGContext) {
        fill(ground, colour(CityMapTones.mown), context)
        context.saveGState()
        context.beginPath()
        context.addLines(between: ground)
        context.closePath()
        context.clip()
        let x: Double = item.x, y: Double = item.y, side: Double = item.side
        let stripes: Int = max(2, Int(side / 0.5))
        let each: Double = side / Double(stripes)
        for row in stride(from: 0, to: stripes, by: 2) {
            fill(yard(item, x, y + each * Double(row), side, each), colour(CityMapTones.mownStripe), context)
        }
        context.restoreGState()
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

    private func flag(at: CGPoint, _ context: CGContext) {
        context.setFillColor(CityMapTones.colour(CityMapTones.ink))
        context.fill(CGRect(x: at.x - 1, y: at.y - 18, width: 2, height: 18))
        fill([CGPoint(x: at.x + 1, y: at.y - 18), CGPoint(x: at.x + 13, y: at.y - 14), CGPoint(x: at.x + 1, y: at.y - 10)], CityMapTones.colour(CityMapTones.mine), context)
    }

    private func drawWords(_ context: CGContext) {
        if zoom < 1 {
            for label in scene.labels where CityMapPainter.nameReach(clip).contains(label.at) { word(label.name, at: label.at, size: 13 / max(zoom, 0.35), context) }
        }
    }

    private func drawHeat(_ context: CGContext) {
        if scene.layer == .traffic {
            for line in scene.traffic {
                let tone: UInt32 = line.level == 0 ? CityMapTones.go : line.level == 1 ? CityMapTones.lineYellow : CityMapTones.stop
                pave([line.road], CityMapTones.colour(tone), width: 0.3 * CityMapMetrics.unit * 1.2, context)
            }
            return
        }
        guard scene.layer != nil else { return }
        let radius: CGFloat = CityMapPainter.washRadius
        let wide: CGRect = clip.insetBy(dx: -radius, dy: -radius)
        for cell in scene.heat where CityMapHeat.shows(cell.value) && wide.contains(cell.at) {
            let hex: UInt32 = cell.value < 0.34 ? CityMapTones.stop : CityMapTones.go
            blot(cell.at, radius: radius, CityMapTones.colour(hex, alpha: 0.3), context)
        }
    }

    private func drawVerdicts(_ context: CGContext) {
        guard scene.layer != nil else { return }
        let wide: CGRect = clip.insetBy(dx: -30, dy: -30)
        for cell in scene.verdicts where wide.contains(cell.at) {
            mark(cell.at, good: cell.value >= 0.67, context)
        }
    }

    private func mark(_ at: CGPoint, good: Bool, _ context: CGContext) {
        let size: CGFloat = 11 / max(zoom, 0.45)
        context.setFillColor(CityMapTones.colour(good ? CityMapTones.go : CityMapTones.stop))
        context.fillEllipse(in: CGRect(x: at.x - size, y: at.y - size, width: size * 2, height: size * 2))
        context.setStrokeColor(UIColor.white.cgColor)
        context.setLineWidth(size / 4)
        context.setLineCap(.round)
        let arm: CGFloat = size * 0.45
        if good {
            context.move(to: CGPoint(x: at.x - arm, y: at.y))
            context.addLine(to: CGPoint(x: at.x - arm / 4, y: at.y + arm * 0.7))
            context.addLine(to: CGPoint(x: at.x + arm, y: at.y - arm * 0.7))
        } else {
            context.move(to: CGPoint(x: at.x - arm, y: at.y - arm))
            context.addLine(to: CGPoint(x: at.x + arm, y: at.y + arm))
            context.move(to: CGPoint(x: at.x + arm, y: at.y - arm))
            context.addLine(to: CGPoint(x: at.x - arm, y: at.y + arm))
        }
        context.strokePath()
    }

    private func drawPins(_ context: CGContext) {
        guard let most = CityMapDetail.pinRank(zoom: Double(zoom)) else { return }
        let unit: CGFloat = 1 / max(zoom, 0.45)
        let wide: CGRect = clip.insetBy(dx: -110 * unit, dy: -70 * unit)
        for pin in scene.pins where pin.rank <= most && wide.contains(pin.at) {
            if pin.kind == .home || pin.kind == .business { bubble(pin, unit: unit, context) }
            else if !pin.text.isEmpty { pill(pin, unit: unit, context) }
        }
        for tag in scene.tags where wide.contains(tag.at) { drawTag(tag, unit: unit, context) }
        if scene.layer == .traffic {
            for line in scene.traffic where line.level == 2 && wide.contains(line.road.bend) { jamPill(line.road.bend, unit: unit, context) }
        }
    }

    private func plaque(_ tag: CityMapTag, unit: CGFloat, _ context: CGContext) {
        let ink = UIColor(cgColor: CityMapTones.colour(CityMapTones.ink))
        let title = NSAttributedString(string: "STREET OF THE MONTH", attributes: [.font: CityMapType.font(size: 9 * unit, weight: 800), .foregroundColor: ink])
        let street = NSAttributedString(string: tag.text.components(separatedBy: ": ").last ?? tag.text,
                                        attributes: [.font: CityMapType.font(size: 15 * unit, weight: 800), .foregroundColor: ink])
        let wide: CGFloat = max(title.size().width, street.size().width) + 24 * unit
        let box = CGRect(x: tag.at.x - wide / 2, y: tag.at.y - 74 * unit, width: wide, height: 46 * unit)
        context.setFillColor(ink.cgColor)
        context.fill(CGRect(x: tag.at.x - 1.5 * unit, y: box.maxY, width: 3 * unit, height: tag.at.y - box.maxY))
        context.addPath(CGPath(roundedRect: box, cornerWidth: 8 * unit, cornerHeight: 8 * unit, transform: nil))
        context.setFillColor(CityMapTones.colour(CityMapTones.lineYellow))
        context.setStrokeColor(ink.cgColor)
        context.setLineWidth(1.4 * unit)
        context.drawPath(using: .fillStroke)
        UIGraphicsPushContext(context)
        title.draw(at: CGPoint(x: box.midX - title.size().width / 2, y: box.minY + 8 * unit))
        street.draw(at: CGPoint(x: box.midX - street.size().width / 2, y: box.minY + 21 * unit))
        UIGraphicsPopContext()
    }

    private func drawTag(_ tag: CityMapTag, unit: CGFloat, _ context: CGContext) {
        if tag.tone == .plaque {
            plaque(tag, unit: unit, context)
            return
        }
        let tone: UInt32
        switch tag.tone {
        case .good: tone = CityMapTones.go
        case .bad: tone = CityMapTones.stop
        case .plaque, .info: tone = CityMapTones.ink
        case .resource: tone = CityMapTones.mine
        }
        if tag.tone == .resource {
            let zone = CGRect(x: tag.at.x - 90 * unit, y: tag.at.y - 30 * unit, width: 180 * unit, height: 100 * unit)
            context.setFillColor(CityMapTones.colour(CityMapTones.go, alpha: 0.18))
            context.fillEllipse(in: zone)
            context.setStrokeColor(CityMapTones.colour(CityMapTones.paper, alpha: 0.6))
            context.setLineWidth(unit)
            context.strokeEllipse(in: zone)
        }
        let attributes: [NSAttributedString.Key: Any] = [.font: CityMapType.font(size: 13 * unit, weight: 800), .foregroundColor: UIColor(cgColor: CityMapTones.colour(tone))]
        let string = NSAttributedString(string: tag.text, attributes: attributes)
        let extent: CGSize = string.size()
        let box = CGRect(x: tag.at.x - extent.width / 2 - 10 * unit, y: tag.at.y - 58 * unit, width: extent.width + 20 * unit, height: 27 * unit)
        context.setFillColor(CityMapTones.colour(CityMapTones.paper))
        context.addPath(CGPath(roundedRect: box, cornerWidth: box.height / 2, cornerHeight: box.height / 2, transform: nil))
        context.fillPath()
        UIGraphicsPushContext(context)
        string.draw(at: CGPoint(x: box.midX - extent.width / 2, y: box.midY - extent.height / 2))
        UIGraphicsPopContext()
    }

    private func jamPill(_ at: CGPoint, unit: CGFloat, _ context: CGContext) {
        let attributes: [NSAttributedString.Key: Any] = [.font: CityMapType.font(size: 13 * unit, weight: 800), .foregroundColor: UIColor(cgColor: CityMapTones.colour(CityMapTones.stop))]
        let string = NSAttributedString(string: "\u{26A0}\u{FE0E} Jam", attributes: attributes)
        let extent: CGSize = string.size()
        let box = CGRect(x: at.x - extent.width / 2 - 10 * unit, y: at.y - 30 * unit, width: extent.width + 20 * unit, height: 27 * unit)
        context.setFillColor(CityMapTones.colour(CityMapTones.paper))
        context.addPath(CGPath(roundedRect: box, cornerWidth: box.height / 2, cornerHeight: box.height / 2, transform: nil))
        context.fillPath()
        UIGraphicsPushContext(context)
        string.draw(at: CGPoint(x: box.midX - extent.width / 2, y: box.midY - extent.height / 2))
        UIGraphicsPopContext()
    }

    private func pill(_ pin: CityMapPin, unit: CGFloat, _ context: CGContext) {
        let ink: CGColor = CityMapTones.colour(pin.kind == .plot ? CityMapTones.sign : CityMapTones.ink)
        let attributes: [NSAttributedString.Key: Any] = [.font: CityMapType.font(size: 13 * unit, weight: 800), .foregroundColor: UIColor(cgColor: ink)]
        let string = NSAttributedString(string: pin.text, attributes: attributes)
        let extent: CGSize = string.size()
        let box = CGRect(x: pin.at.x - extent.width / 2 - 17 * unit, y: pin.at.y - 30 * unit, width: extent.width + 34 * unit, height: 27 * unit)
        context.setFillColor(CityMapTones.colour(CityMapTones.paper))
        context.addPath(CGPath(roundedRect: box, cornerWidth: box.height / 2, cornerHeight: box.height / 2, transform: nil))
        context.fillPath()
        let post = CGPoint(x: box.minX + 10 * unit, y: box.midY)
        context.setStrokeColor(ink)
        context.setLineWidth(1.4 * unit)
        context.stroke(CGRect(x: post.x - 3.5 * unit, y: post.y - 5 * unit, width: 7 * unit, height: 5 * unit))
        context.strokeLineSegments(between: [CGPoint(x: post.x, y: post.y), CGPoint(x: post.x, y: post.y + 5.5 * unit)])
        UIGraphicsPushContext(context)
        string.draw(at: CGPoint(x: box.minX + 19 * unit, y: box.midY - extent.height / 2))
        UIGraphicsPopContext()
    }

    private func bubble(_ pin: CityMapPin, unit: CGFloat, _ context: CGContext) {
        let box = CGRect(x: pin.at.x - 17 * unit, y: pin.at.y - 42 * unit, width: 34 * unit, height: 34 * unit)
        let gold: CGColor = CityMapTones.colour(CityMapTones.lineYellow)
        fill([CGPoint(x: pin.at.x - 6 * unit, y: box.maxY - unit), CGPoint(x: pin.at.x + 6 * unit, y: box.maxY - unit), CGPoint(x: pin.at.x, y: pin.at.y - unit)], gold, context)
        context.addPath(CGPath(roundedRect: box, cornerWidth: 9 * unit, cornerHeight: 9 * unit, transform: nil))
        context.setFillColor(CityMapTones.colour(CityMapTones.paper))
        context.setStrokeColor(gold)
        context.setLineWidth(2.6 * unit)
        context.drawPath(using: .fillStroke)
        if let trade = pin.trade, let image = SpriteShelf.shared.image("trade." + trade, pixels: Int((box.width * max(zoom, 0.1) * density).rounded(.up))) {
            let inner: CGRect = box.insetBy(dx: 3 * unit, dy: 3 * unit)
            context.saveGState()
            context.addPath(CGPath(roundedRect: inner, cornerWidth: 7 * unit, cornerHeight: 7 * unit, transform: nil))
            context.clip()
            context.translateBy(x: inner.minX, y: inner.maxY)
            context.scaleBy(x: 1, y: -1)
            context.draw(image, in: CGRect(x: 0, y: 0, width: inner.width, height: inner.height))
            context.restoreGState()
            return
        }
        let mid = CGPoint(x: box.midX, y: box.midY)
        func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: mid.x + x * unit, y: mid.y + y * unit) }
        context.setStrokeColor(CityMapTones.colour(CityMapTones.mine))
        context.setLineWidth(2 * unit)
        context.setLineJoin(.round)
        if pin.kind == .home { context.addLines(between: [at(-9, -1), at(0, -9), at(9, -1), at(7, -1), at(7, 8), at(-7, 8), at(-7, -1)]) }
        else { context.addLines(between: [at(-9, -3), at(-7, -8), at(7, -8), at(9, -3), at(7, -3), at(7, 8), at(-7, 8), at(-7, -3)]) }
        context.closePath()
        context.strokePath()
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
