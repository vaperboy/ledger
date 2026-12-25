import CoreGraphics
import Property
import UIKit

struct CityMapPainter {
    var scene: CityMapScene
    var zoom: CGFloat
    var clip: CGRect
    var density: CGFloat = 3

    private var reach: CGRect { clip.insetBy(dx: -90, dy: -90) }
    private var calm: CityMapCalm { .bundled }
    private var detailed: Bool { Double(zoom) >= calm.detailFrom }
    private var close: Bool { CityMapDetail.of(zoom: Double(zoom)) == .street }
    private var far: Bool { CityMapDetail.of(zoom: Double(zoom)) == .city }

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
        if zoom >= 0.3 { lay(scene.streetGround, context) }
        drawGroundColour(context)
        lay(scene.waterways, context)
        lay(scene.terrain.ripples(in: clip, zoom: Double(zoom)), context)
        for one in wild.props { _ = picture(one.art, in: one.box, alpha: 1, context) }
        drawRoads(bridges: false, context)
        drawJunctions(context)
        drawRoads(bridges: true, context)
        drawStreetColour(context)
        drawTraffic(context)
        drawPlannedRoad(context)
        drawPlanned(context)
        drawCars(context)
        drawSites(context)
        for what in scene.order {
            switch what {
            case .item(let i): if onScreen(scene.items[i]) { drawItem(scene.items[i], context) }
            case .prop(let i): if zoom >= CityMapScene.picturedFrom && scene.props[i].box.intersects(clip) { drawProp(scene.props[i], context) }
            case .person(let i): if close { drawPerson(scene.people[i], context) }
            }
        }
    }

    func onScreen(_ item: CityMapItem) -> Bool { item.box.intersects(reach) }

    private var tones: [UInt32] { [CityMapTones.go, CityMapTones.lineYellow, CityMapTones.stop] }

    private func drawGroundColour(_ context: CGContext) {
        if scene.layer == nil || scene.layer == .traffic || scene.layer == .prices { return }
        let radius: CGFloat = CGFloat(calm.washRadius)
        let wide: CGRect = clip.insetBy(dx: -radius, dy: -radius)
        for cell in scene.zones where wide.contains(cell.at) {
            blot(cell.at, radius: radius, CityMapTones.colour(tones[CityMapHeat.tone(cell.value)], alpha: calm.washAlpha), context)
        }
    }

    private func drawStreetColour(_ context: CGContext) {
        if scene.layer == nil || scene.layer == .traffic || scene.layer == .prices || scene.roadTones.count != scene.roads.count { return }
        let seen: [(road: CityMapRoad, tone: Int)] = zip(scene.roads, scene.roadTones).compactMap { (road: CityMapRoad, tone: Int) -> (road: CityMapRoad, tone: Int)? in
            tone >= 0 && (!far || road.main) && near(road) ? (road: road, tone: tone) : nil
        }
        for (tone, hex) in tones.enumerated() {
            pave(seen.filter { $0.tone == tone }.map(\.road), CityMapTones.colour(hex, alpha: calm.streetWashAlpha), width: 0.46 * CityMapMetrics.unit * 1.2, context)
        }
    }

    private func near(_ road: CityMapRoad) -> Bool {
        bounds([scene.point(road.from.x, road.from.y), scene.point(road.to.x, road.to.y)]).insetBy(dx: -12, dy: -12).intersects(reach)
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

    static let quietFar: Set<UInt32> = Set([CityLandTones.paving, CityLandTones.square, CityLandTones.asphalt, CityLandTones.stripe, CityLandTones.hedge,
                                            CityLandTones.gravel, CityLandTones.soil] + CityLandTones.flower)

    private func lay(_ patches: [CityMapPatch], _ context: CGContext) {
        for patch in patches where patch.box.intersects(clip) && patch.points.count > 1 {
            if far && CityMapPainter.quietFar.contains(patch.tone) { continue }
            let alpha: Double = far && patch.tone == CityLandTones.forestFloor ? patch.alpha * calm.forestFar : patch.alpha
            if let texture = CityGroundTexture.of(tone: patch.tone), !(scene.light.winter && texture == .farmField) {
                let drawn: Bool = textured(texture, alpha: CGFloat(alpha), context) { (c: CGContext) -> Void in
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
                context.setStrokeColor(colour(patch.tone, alpha: alpha))
                context.setLineWidth(CGFloat(patch.width))
                context.setLineCap(.round)
                context.setLineJoin(.round)
                context.strokePath()
            } else {
                context.closePath()
                context.setFillColor(colour(patch.tone, alpha: alpha))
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
        let seen: [CityMapRoad] = scene.roads.filter { (r: CityMapRoad) -> Bool in r.bridge == bridges && near(r) }
        let main: [CityMapRoad] = seen.filter(\.main)
        let minor: [CityMapRoad] = far ? [] : seen.filter { !$0.main }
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
        if far { return }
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
            if site.opened || !scene.floats(site) {
                fill(ground, colour(CityMapTones.block, alpha: 0.85), context)
                stroke(ground, colour(CityMapTones.site), width: 2.5, dash: [8, 5], context)
            }
            if let art = site.art {
                let box: CGRect = CityMapScene.frame(art, anchoredAt: scene.point(site.x + site.width, site.y + site.depth))
                _ = picture(art, in: box, alpha: site.opened ? 1 : 0.7, context)
            }
            if detailed {
                word(site.name, at: scene.point(site.x + site.width / 2, site.y + site.depth / 2), size: 11, context)
            }
        }
    }

    private func picture(_ art: ArtShape, in box: CGRect, alpha: CGFloat, grey: Bool = false, _ context: CGContext) -> Bool {
        let pixels = Int((max(box.width, box.height) * max(zoom, 0.1) * density).rounded(.up))
        guard let image = SpriteShelf.shared.image(art, pixels: pixels) else { return false }
        context.saveGState()
        context.setAlpha(alpha)
        context.interpolationQuality = .medium
        context.translateBy(x: box.minX, y: box.maxY)
        context.scaleBy(x: 1, y: -1)
        let frame = CGRect(x: 0, y: 0, width: box.width, height: box.height)
        context.draw(image, in: frame)
        if grey {
            context.clip(to: frame, mask: image)
            context.setBlendMode(.saturation)
            context.setFillColor(CityMapTones.colour(CityMapTones.quiet))
            context.fill(frame)
        }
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

    private func drawItem(_ item: CityMapItem, _ context: CGContext) {
        guard let built = item.built else {
            plot(item, context)
            return
        }
        if scene.bare && item.shade != .mine { return }
        if zoom >= CityMapScene.picturedFrom, let art = item.art, standing(item, art: art, built: built, context) { return }
        block(item, built.base, context)
    }

    private func block(_ item: CityMapItem, _ base: CityLotBox, _ context: CGContext) {
        let height: Double = CityMapMetrics.height(floors: item.floors, landOnly: false, house: item.shade == .house) * CityLots.drawingScale
        let near: Double = base.farX, far: Double = base.farY
        let tone: UInt32 = wall(item)
        fill([scene.point(base.x, far, 0), scene.point(near, far, 0), scene.point(near, far, height), scene.point(base.x, far, height)], colour(tone, 0.72), context)
        fill([scene.point(near, far, 0), scene.point(near, base.y, 0), scene.point(near, base.y, height), scene.point(near, far, height)], colour(tone, 0.56), context)
        if detailed { windows(item, base, height: height, context) }
        let roof: [CGPoint] = quad(base.x, base.y, base.width, base.depth, height)
        fill(roof, colour(CityMapTones.roofs[abs(item.tone) % CityMapTones.roofs.count]), context)
        rim(item, scene.lot(item), context)
    }

    private func standing(_ item: CityMapItem, art: ArtShape, built: CityBuiltLot, _ context: CGContext) -> Bool {
        let ground: [CGPoint] = scene.lot(item), base: CityLotBox = built.base
        let x: Double = base.x, side: Double = base.width, y: Double = base.farY - base.width
        fill(ground, glow(item).map { CityMapTones.colour($0, alpha: 0.75) } ?? colour(CityLandTones.lawn, alpha: 0.7), context)
        if art.name.hasPrefix("b|") {
            let kerb: CityLotBox = base.grown(CityLots.leastYard)
            fill(quad(kerb.x, kerb.y, kerb.width, kerb.depth), colour(CityMapTones.paving), context)
        }
        rim(item, ground, context)
        if !item.faded { shadow(x: base.x, y: base.y, wide: base.width, deep: base.depth, height: item.height, context) }
        let front: CityLotPoint = CityMapScene.front(item, art)
        guard picture(art, in: CityMapScene.frame(art, anchoredAt: scene.point(front.x, front.y)), alpha: 1, grey: greyed(item), context) else { return false }
        if let sign = item.sign, close, !item.faded { word(String(sign.prefix(18)), at: scene.point(x + side * 0.75, y + side, 0.28), size: 7, context) }
        return true
    }

    private func matched(_ item: CityMapItem) -> Bool { item.shade != .mine && scene.filtering && item.lifted && (item.free || item.shade == .offer) }

    static func ground(mine: Bool, matched: Bool, coloured: Bool) -> UInt32? {
        if mine { return CityMapTones.glassLit }
        return matched && !coloured ? CityMapTones.go : nil
    }

    private func greyed(_ item: CityMapItem) -> Bool { scene.layer == .prices && !item.free && item.shade != .mine }

    private func glow(_ item: CityMapItem) -> UInt32? {
        if let tone = scene.priceTones[item.id] { return tones[tone] }
        return CityMapPainter.ground(mine: item.shade == .mine, matched: matched(item), coloured: scene.layer != nil)
    }

    private func rim(_ item: CityMapItem, _ ground: [CGPoint], _ context: CGContext) {
        let width: CGFloat = min(max(1.6, 1.4 / max(zoom, 0.05)), 6)
        if let hex = glow(item) { stroke(ground, CityMapTones.colour(hex), width: width, context) }
        else if matched(item) { stroke(ground, CityMapTones.colour(CityMapTones.paper), width: width, context) }
        else if item.free && !far { stroke(ground, colour(CityMapTones.paper, alpha: 0.6), width: 1.2, context) }
    }

    private func plot(_ item: CityMapItem, _ context: CGContext) {
        let ground: [CGPoint] = scene.lot(item)
        let meadow: Bool = item.lawn == "lawn.meadow"
        if far { fill(ground, colour(CityLandTones.lawn, alpha: 0.6), context) }
        else if !textured(scene.light.winter ? .snow : meadow ? .grass : .lawnPlot, points: ground, context) {
            if meadow { fill(ground, colour(CityLandTones.meadow[0]), context) } else { stripes(item, ground, context) }
        }
        if item.lawn == "lawn.flowering" && detailed { flowers(item, ground, context) }
        if let hex = glow(item) { fill(ground, CityMapTones.colour(hex, alpha: 0.6), context) }
        rim(item, ground, context)
        if detailed && !item.works { for prop in item.dressing { _ = picture(prop.art, in: prop.box, alpha: 1, context) } }
        if item.works, let art = item.art {
            let front: CityLotPoint = CityMapScene.front(item, art)
            _ = picture(art, in: CityMapScene.frame(art, anchoredAt: scene.point(front.x, front.y)), alpha: 1, context)
        }
    }

    private func flowers(_ item: CityMapItem, _ ground: [CGPoint], _ context: CGContext) {
        for turn in 0..<14 {
            let mixed: Int = CityMapMetrics.hash(turn, Int(item.x * 31) &+ Int(item.y * 57))
            let at: CGPoint = scene.point(item.x + item.side * (0.2 + 0.6 * Double(mixed % 100) / 100), item.y + item.side * (0.2 + 0.6 * Double(mixed / 100 % 100) / 100))
            if !CityMapScene.contains(ground, at) { continue }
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

    private func windows(_ item: CityMapItem, _ base: CityLotBox, height: Double, _ context: CGContext) {
        let rows: Int = min(item.floors, 12)
        let each: Double = height / Double(rows)
        let lit: Bool = scene.light.evening && (item.tone % 3 != 0)
        context.setFillColor(lit ? CityMapTones.colour(CityMapTones.lit) : colour(scene.light.evening ? CityMapTones.dark : CityMapTones.window))
        context.beginPath()
        for floor in 0..<rows {
            let low: Double = each * (Double(floor) + 0.3), high: Double = each * (Double(floor) + 0.72)
            for bay in 0..<2 {
                let from: Double = (Double(bay) + 0.25) / 2, to: Double = (Double(bay) + 0.75) / 2
                let left: Double = base.x + base.width * from, right: Double = base.x + base.width * to
                let back: Double = base.y + base.depth * from, front: Double = base.y + base.depth * to
                context.addLines(between: [scene.point(left, base.farY, low), scene.point(right, base.farY, low), scene.point(right, base.farY, high), scene.point(left, base.farY, high)])
                context.closePath()
                context.addLines(between: [scene.point(base.farX, back, low), scene.point(base.farX, front, low), scene.point(base.farX, front, high), scene.point(base.farX, back, high)])
                context.closePath()
            }
        }
        context.fillPath()
    }

    private func drawPlanned(_ context: CGContext) {
        for line in scene.planned where near(line.road) {
            pave([line.road], CityMapTones.colour(CityMapTones.lineYellow), width: 0.5 * CityMapMetrics.unit * 1.2, context)
        }
    }

    private func drawTraffic(_ context: CGContext) {
        guard scene.layer == .traffic else { return }
        for line in scene.traffic where near(line.road) {
            let tone: UInt32 = line.level == 0 ? CityMapTones.go : line.level == 1 ? CityMapTones.lineYellow : CityMapTones.stop
            pave([line.road], CityMapTones.colour(tone), width: 0.3 * CityMapMetrics.unit * 1.2, context)
        }
    }

    private func drawPlannedRoad(_ context: CGContext) {
        let planned: [CityMapRoad] = scene.takenRoads.filter { near($0) }
        let wide: Double = 0.22 * CityMapMetrics.unit
        pave(planned, CityMapTones.colour(CityMapTones.paper), width: wide, context)
        pave(planned, CityMapTones.colour(CityMapTones.plotLine), width: wide, dash: [9, 7], context)
    }

    private func word(_ text: String, at: CGPoint, size: CGFloat, _ context: CGContext) { CityMapInk.word(text, at: at, size: size, context) }
}
