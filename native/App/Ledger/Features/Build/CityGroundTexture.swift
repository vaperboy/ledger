import CoreGraphics
import Property

enum CityGroundTexture: String, CaseIterable {
    case grass, forestFloor = "forest_floor", rock, water, sand, asphalt, pavement, lawnPlot = "lawn_plot", snow, farmField = "farm_field"

    static let cells: CGFloat = 4
    static let closest: CGFloat = 0.35
    static let farCells: CGFloat = 16
    static let far: Set<CityGroundTexture> = [.grass, .snow, .water]

    var file: String { "ground/" + rawValue + ".webp" }

    static func of(tone: UInt32) -> CityGroundTexture? {
        switch tone {
        case CityLandTones.water, CityLandTones.deep, CityLandTones.shallows: return .water
        case CityLandTones.beach: return .sand
        case CityLandTones.rock: return .rock
        case CityLandTones.forestFloor: return .forestFloor
        case CityLandTones.asphalt: return .asphalt
        case CityLandTones.paving, CityLandTones.square: return .pavement
        default: return CityLandTones.crops.contains(tone) ? .farmField : nil
        }
    }
}

extension CityMapPainter {
    func textured(_ texture: CityGroundTexture, alpha: CGFloat = 1, _ context: CGContext, clipping: (CGContext) -> Void) -> Bool {
        let near: Bool = zoom >= CityGroundTexture.closest
        guard near || CityGroundTexture.far.contains(texture), let image = SpriteShelf.shared.tile(texture.file) else { return false }
        context.saveGState()
        context.beginPath()
        clipping(context)
        context.clip()
        let unit: CGFloat = CGFloat(CityMapMetrics.unit)
        context.concatenate(CGAffineTransform(a: unit, b: unit / 2, c: -unit, d: unit / 2, tx: scene.origin.x, ty: scene.origin.y))
        context.setAlpha(alpha)
        context.interpolationQuality = .low
        let cells: CGFloat = near ? CityGroundTexture.cells : CityGroundTexture.farCells
        context.draw(image, in: CGRect(x: 0, y: 0, width: cells, height: cells), byTiling: true)
        if scene.light.evening {
            context.setFillColor(CityMapTones.colour(CityMapTones.glass, alpha: CityMapTones.eveningWash * alpha))
            context.fill(context.boundingBoxOfClipPath)
        }
        context.restoreGState()
        return true
    }

    func textured(_ texture: CityGroundTexture, points: [CGPoint], alpha: CGFloat = 1, _ context: CGContext) -> Bool {
        textured(texture, alpha: alpha, context) { (c: CGContext) -> Void in
            c.addLines(between: points)
            c.closePath()
        }
    }
}
